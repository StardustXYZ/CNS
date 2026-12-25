"""The scheduled check, every 3 hours on GitHub Actions (.github/workflows/controllo.yml).

1. Reads the artists of every user from Firestore and groups them by Deezer artist: an
   artist followed by three people is asked to Deezer only once.
2. For each one, compares Deezer's discography with the releases already seen
   (``visti/<Deezer id>``). The first time an artist is checked nothing is announced: its
   whole discography just becomes "seen".
3. A release is new only if it is not a version of one already seen (same key as in the
   app: a new remix or deluxe edition is not news) and it is recent (Deezer sometimes
   adds old albums to its catalogue).
4. Each user who has the artist in Controllare, with that kind turned on, gets it in
   ``utenti/<code>/novita`` (the Novità page) and as an ntfy notification on their own
   topic (Impostazioni). Up to 3 releases, one notification each; more, one together.
5. For the artists in Controllare, the pre-orders on iTunes (app/anteprime.py): "In arrivo"
   once, "Esce oggi" on the day, and no second notification when Deezer then has it.

The run's log is public (the repository is public): it shows only numbers, never the
names of the artists, the users' codes or their ntfy topics.

Usage:
    python -m app.controllo
Exit code 1 if Firestore could not be read or written.
"""

from __future__ import annotations

import asyncio
from collections import Counter
import contextlib
from dataclasses import dataclass, field, replace
from datetime import date, datetime, timedelta
import os
import re
import sys
import time
from time import monotonic
from typing import Awaitable, Callable, NamedTuple
from zoneinfo import ZoneInfo

from app.config import settings
from app.prova_firebase import STATUS_PATH, run_url
from app.services.accounts import AUTH_SCOPES, AccountDirectory, AccountsError, AuthClient
from app.services.deezer import DeezerClient, DeezerError, DeezerRelease, DiscographySource
from app.services.discografia import KINDS, group_key, kind_of, normalize
from app.services.fcm import FCM_SCOPES, FcmClient, PushSender
from app.services.firestore import (
    DocumentStore, FirestoreClient, FirestoreError, service_account_info, service_account_token,
)
from app.anteprime import (
    announced_titles_around, announcement_document, is_due_today, is_expired, itunes_fields, itunes_id_for, announcement_key,
)
from app.riepilogo import WEEKLY_COLLECTION, summary_friday, weekly_notification
from app.services.itunes import ItunesClient, ItunesError, ReleaseSource, upcoming
from app.services.ntfy import (
    NotificationSender, NtfyClient, announce_notification, list_notification, release_notification,
    reminder_notification, song_notification, spotify_search_url, summary_notification,
)

# Seconds from the start of the job (including setup). Leave time for delivery and saving.
DEEZER_UNTIL = 390
ITUNES_UNTIL = 570
QUEUE_UNTIL = 600
DELIVERY_UNTIL = 720
SAVE_UNTIL = 810
ROTATION_PATH = "config/turno_controllo"
ACCOUNTS_UNREAD = "❌ Elenco degli account di Firebase non letto o vuoto. Avvisi e pulizia rimandati."

NEW_SONGS = "compare_nuove"  # songs on other people's records still to tell (app/giro_compare_in.py)
LISTS_TO_CHECK = ("controllare", "recuperando")  # new releases matter in both; "archivio" is left alone
NOTIFY_LIST = "controllare"  # only these get a notification; in Recuperando they go to the end of the queue
RECENT_DAYS = 30  # an older release appearing now is Deezer filling in its catalogue, not news
MAX_SINGLE_NOTIFICATIONS = 3  # more new releases for one person become one notification
CHANNEL_NTFY, CHANNEL_PHONES = "ntfy", "telefoni"  # where a release is told; a retry skips the ones that worked
MAX_ATTEMPTS = 3  # a notification that fails is tried again in the next runs, up to this many in all
TOPIC_PATTERN = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
SWEEP_PATH = "config/pulizia"  # when the leftovers of deleted accounts were last looked for
SWEEP_AFTER = timedelta(hours=20)  # once a day, whenever GitHub starts the run (often hours late)


@dataclass
class FollowedArtist:
    """One Deezer artist and who follows it: user code -> that user's document for the artist."""

    id: str
    name: str
    followers: dict[str, dict] = field(default_factory=dict)

    @property
    def to_check(self) -> bool:
        return any(data.get("lista") in LISTS_TO_CHECK for data in self.followers.values())


@dataclass
class NewRelease:
    artist: FollowedArtist
    release: DeezerRelease
    kind: str
    others: str = ""  # a song on somebody else's record: whose, and which


def group_artists(documents: list[tuple[str, dict]]) -> dict[str, FollowedArtist]:
    """Artists from the documents ``utenti/<code>/artisti/<Deezer id>``, one entry per Deezer artist."""
    artists: dict[str, FollowedArtist] = {}
    for path, data in documents:
        parts = path.split("/")
        if len(parts) != 4 or parts[0] != "utenti" or parts[2] != "artisti" or not parts[3].isdigit():
            continue  # a collection called "artisti" somewhere else: not ours
        uid, artist_id = parts[1], parts[3]
        artist = artists.setdefault(artist_id, FollowedArtist(artist_id, ""))
        artist.followers[uid] = data
    return artists


def wanted_kinds(data: dict) -> list[str]:
    """The kinds this person wants to be told about for this artist (all, unless changed in the app)."""
    kinds = data.get("tipi_avviso")
    return [k for k in kinds if k in KINDS] if isinstance(kinds, list) and kinds else list(KINDS)


def find_new(artist: FollowedArtist, releases: list[DeezerRelease], seen: dict, today: date) -> list[NewRelease]:
    """The releases worth announcing: not seen, not a version of one seen, recent; one per release."""
    seen_ids = {str(i) for i in seen.get("ids", [])}
    seen_keys = set(seen.get("chiavi", []))
    for key in list(seen_keys):
        family, sep, title = key.partition("|")
        if sep and not title.isascii():
            seen_keys.add(f"{family}|{normalize(title)}")
    news: dict[str, NewRelease] = {}
    for release in sorted(releases, key=lambda r: (r.release_date or date.max, r.id)):
        if str(release.id) in seen_ids:
            continue
        key = group_key(release.title, release.record_type, artist.name)
        if key in seen_keys or key in news:
            continue  # a new version of a known release, or two versions out together
        if release.release_date and release.release_date < today - timedelta(days=RECENT_DAYS):
            continue
        news[key] = NewRelease(artist, release, kind_of(release.title, release.record_type, artist.name))
    return list(news.values())


def seen_state(artist: FollowedArtist, releases: list[DeezerRelease], now: datetime,
               previous: dict | None = None) -> dict:
    """What is saved in ``visti/<Deezer id>``: the releases seen so far plus the ones in
    ``releases``. It only grows: a release Deezer leaves out of its catalogue for a moment
    would otherwise look new when it comes back."""
    before = previous or {}
    return {
        "nome": artist.name,
        "ids": sorted({str(i) for i in before.get("ids", [])} | {str(r.id) for r in releases}),
        "chiavi": sorted(set(before.get("chiavi", [])) | {group_key(r.title, r.record_type, artist.name) for r in releases}),
        "aggiornato": now,
    }


def novita_document(item: NewRelease, now: datetime) -> dict:
    r = item.release
    return {
        "artista": item.artist.name,
        "artista_id": item.artist.id,
        "titolo": r.title,
        "tipo": item.kind,
        "data": r.release_date.isoformat() if r.release_date else "",
        "copertina": r.cover or "",
        "link": r.link or "",
        "spotify": spotify_search_url(item.artist.name, r.title),
        "notificata": now,
    }


@dataclass
class Report:
    checked: int = 0
    postponed: int = 0
    previews_postponed: int = 0
    alerts_postponed: int = 0
    cursor: str = ""
    unfinished: int = 0
    first_time: int = 0
    deezer_errors: int = 0
    new_releases: int = 0
    users_told: int = 0
    notifications: int = 0
    notification_errors: int = 0
    to_retry: int = 0  # artists left "unseen" because a notification failed: checked again next run
    user_errors: int = 0  # people an unexpected error stopped for: told again next run, the others go on
    no_topic: int = 0
    itunes_matched: int = 0
    itunes_errors: int = 0
    announced: int = 0
    reminders: int = 0
    not_admitted: int = 0  # accounts with the e-mail not confirmed (the rules keep them out anyway)
    accounts_removed: int = 0  # accounts that no longer exist: their data deleted
    phones: int = 0  # phones registered in the Android app
    push_sent: int = 0
    push_errors: int = 0
    songs_told: int = 0  # songs on other people's records queued for somebody
    summaries: int = 0  # Friday summaries sent
    phones_removed: int = 0  # the app was removed from the phone: its document goes away


@dataclass
class UserNews:
    """What one person is told in this run."""

    releases: list[NewRelease] = field(default_factory=list)
    announced: list[dict] = field(default_factory=list)  # announcements not told yet (documents)
    announced_keys: list[str] = field(default_factory=list)  # their iTunes ids, in the same order
    reminders: list[dict] = field(default_factory=list)  # announcements coming out today
    reminder_keys: list[str] = field(default_factory=list)  # their iTunes ids, in the same order
    skip_titles: set[tuple[str, str, str]] = field(default_factory=set)  # announced titles: no second notification from Deezer

    def __bool__(self) -> bool:
        return bool(self.releases or self.announced or self.reminders)


def release_notifications(news: UserNews, now: datetime) -> list:
    """The notifications of the new releases: one each up to 3, else one together."""
    novita = settings.APP_URL.rstrip("/") + "/#/novita"  # "Apri l'app" opens Novità
    # One Deezer id can appear under both the lead artist and a guest. An announcement
    # for either covers the whole release, even if the guest was visited first.
    covered = {n.release.id for n in news.releases
               if announcement_key(n.artist.id, n.release.title, n.release.record_type) in news.skip_titles}
    releases = []
    for item in news.releases:
        if item.release.id not in covered:
            releases.append(item)
            covered.add(item.release.id)
    if len(releases) <= MAX_SINGLE_NOTIFICATIONS:
        return [song_notification(n.artist.name, n.others, n.release, now, app_url=novita) if n.others
                else release_notification(n.artist.name, n.release, now, app_url=novita) for n in releases]
    return [summary_notification([(n.artist.name, n.release) for n in releases], now)]


def announcement_notifications(news: UserNews, now: datetime) -> list:
    """The announcements (one each up to 3, else one together) and the release-day reminders."""
    out = []
    if len(news.announced) <= MAX_SINGLE_NOTIFICATIONS:
        out += [announce_notification(a["artista"], a["titolo"], a["tipo"], date.fromisoformat(a["data"]),
                                      a.get("copertina") or None, a.get("link") or None, now) for a in news.announced]
    else:
        lines = [f"{a['artista']}: {a['titolo']} ({a['data'][8:10]}/{a['data'][5:7]})" for a in news.announced]
        out.append(list_notification(f"{len(news.announced)} uscite in arrivo", lines, now))
    out += [reminder_notification(a["artista"], a["titolo"], a["tipo"], a.get("copertina") or None, now)
            for a in news.reminders]
    return out


def is_admitted(uid: str, accounts: dict[str, bool] | None) -> bool:
    """Only accounts known to exist with a confirmed e-mail can be told."""
    return accounts is not None and accounts.get(uid, False)


class Delivery(NamedTuple):
    """How the notifications of one person went: the new releases, and the announcements and
    reminders. ``False`` means one failed (the caller decides whether to try again)."""

    releases_ok: bool = True
    others_ok: bool = True
    admitted: bool = True  # False: the account is gone or not confirmed, and was told nothing


async def send_notifications(db: DocumentStore, release_part: list, other_part: list, done_before: set[str],
                             sender: NotificationSender | None, phones: list[tuple[str, str]],
                             push: PushSender | None, report: Report) -> tuple[set[str], bool]:
    """Send to the person's ntfy topic (``sender``, None without one) and to their phones.
    The releases skip the channels in ``done_before``. Returns the channels where a release
    notification failed, and whether an announcement or a reminder failed."""
    failed: set[str] = set()
    other_failed = False
    is_release = lambda notification: any(notification is n for n in release_part)  # noqa: E731
    if sender is not None:
        for notification in ([] if CHANNEL_NTFY in done_before else release_part) + other_part:
            try:
                await sender.send(notification)
                report.notifications += 1
            except Exception:  # noqa: BLE001 - one failed notification must not stop the others
                report.notification_errors += 1
                if is_release(notification):
                    failed.add(CHANNEL_NTFY)
                else:
                    other_failed = True
    if phones and push is None:
        # No service token this run. Only registered phones need a retry.
        if release_part and CHANNEL_PHONES not in done_before:
            failed.add(CHANNEL_PHONES)
        report.push_errors += len(phones) * (len(other_part) + (len(release_part) if CHANNEL_PHONES in failed else 0))
        return failed, other_failed or bool(other_part)
    for path, token in phones:
        for notification in ([] if CHANNEL_PHONES in done_before else release_part) + other_part:
            try:
                delivered = await push.send(token, notification)
            except Exception:  # noqa: BLE001 - one phone must not stop the others
                report.push_errors += 1
                if is_release(notification):
                    failed.add(CHANNEL_PHONES)
                else:
                    other_failed = True
                continue
            if not delivered:
                await db.delete(path)  # the app is not on that phone any more
                report.phones_removed += 1
                break
            report.push_sent += 1
    return failed, other_failed


async def tell_user(db: DocumentStore, uid: str, news: UserNews, now: datetime,
                    sender_for: Callable[[str], NotificationSender], report: Report,
                    accounts: dict[str, bool] | None = None, phones: list[tuple[str, str]] | None = None,
                    push: PushSender | None = None) -> Delivery:
    """Save the user's news in Novità and send the notifications to their ntfy topic and to
    the phones registered in the Android app (``phones``: document path and token).

    ``releases_ok`` is False when a notification of the new releases failed and there are
    tries left: the caller then keeps the artists "unseen", so the next run comes back here.
    A release already in Novità and not marked ``da_riprovare`` was told in an earlier run
    (the run may have stopped before it could write "seen"): it is skipped, never told twice.
    ``others_ok`` is False when an announcement or a reminder failed: ``settle_announcements``
    decides what to do with those documents.
    """
    if not is_admitted(uid, accounts):
        report.not_admitted += 1  # nothing for them
        return Delivery(admitted=False)
    settings_doc = await db.get(f"utenti/{uid}") or {}
    pending: list[NewRelease] = []
    tries: dict[str, int] = {}  # release id -> tries so far, this one included
    first_told: dict[str, datetime] = {}  # release id -> when it first reached Novità
    channels_done: dict[str, set[str]] = {}  # release id -> channels it already reached (a retry)
    for item in news.releases:
        old = await db.get(f"utenti/{uid}/novita/{item.release.id}")
        if old is not None and not old.get("da_riprovare"):
            continue
        pending.append(item)
        tries[str(item.release.id)] = int((old or {}).get("tentativi") or 0) + 1
        first_told[str(item.release.id)] = (old or {}).get("notificata") or now
        channels_done[str(item.release.id)] = set((old or {}).get("canali_ok") or [])
    news = replace(news, releases=pending)
    if not news:
        return Delivery()
    report.users_told += 1
    # In Novità at once, marked "to try again" until the notifications have gone out
    for item in pending:
        key = str(item.release.id)
        await db.set(f"utenti/{uid}/novita/{key}",
                     {**novita_document(item, first_told[key]), "da_riprovare": True, "tentativi": tries[key],
                      "canali_ok": sorted(channels_done[key])})
    release_part = release_notifications(news, now)
    other_part = announcement_notifications(news, now)
    # Channels (ntfy, phones) that already got the releases in an earlier run: not told twice
    done_before = set.intersection(*(channels_done.get(str(i.release.id), set()) for i in pending)) if pending else set()
    topic = str(settings_doc.get("ntfy") or "").strip()
    phones = phones or []
    failed, other_failed = await send_notifications(
        db, release_part, other_part, done_before, sender_for(topic) if TOPIC_PATTERN.match(topic) else None,
        phones, push, report)
    if not TOPIC_PATTERN.match(topic) and not phones:
        report.no_topic += 1  # still in the app: the notification waits for a topic or a phone
    reached = set(done_before)  # channels the releases are sure to have reached
    if TOPIC_PATTERN.match(topic) and CHANNEL_NTFY not in failed:
        reached.add(CHANNEL_NTFY)
    if phones and CHANNEL_PHONES not in failed:
        reached.add(CHANNEL_PHONES)
    retry = False
    for item in pending:
        key = str(item.release.id)
        if failed and tries[key] < MAX_ATTEMPTS:
            retry = True  # left marked: the next run tries again, only on the channels that failed
            await db.set(f"utenti/{uid}/novita/{key}", {**novita_document(item, first_told[key]),
                                                       "da_riprovare": True, "tentativi": tries[key],
                                                       "canali_ok": sorted(reached)})
        else:
            await db.set(f"utenti/{uid}/novita/{key}", novita_document(item, first_told[key]))
    return Delivery(releases_ok=not retry, others_ok=not other_failed)


async def settle_announcements(db: DocumentStore, uid: str, news: UserNews, delivery: Delivery, now: datetime,
                               saved: dict[str, dict[str, dict]], report: Report) -> None:
    """After telling a person: an announcement or reminder that went out is closed; one that
    failed stays open for the next run, until ``MAX_ATTEMPTS`` tries in all. For someone who is
    not to be told they are closed too, so they do not come back every run, but the
    reminder is not counted as sent.

    An announcement stays marked ``da_riprovare`` until it is told; a reminder stays
    ``promemoria: None``, so it is due again the same day.
    """
    mine = saved.setdefault(uid, {})
    delivered = delivery.others_ok
    for key in news.announced_keys:
        doc = mine[key]
        tries = int(doc.get("tentativi") or 0) + 1
        if delivered or tries >= MAX_ATTEMPTS:
            mine[key] = {k: v for k, v in doc.items() if k not in ("da_riprovare", "tentativi")}
        else:
            mine[key] = {**doc, "da_riprovare": True, "tentativi": tries}
        await db.set(f"utenti/{uid}/anteprime/{key}", mine[key])
    for key in news.reminder_keys:
        doc = mine[key]
        tries = int(doc.get("tentativi_promemoria") or 0) + 1
        if delivered or tries >= MAX_ATTEMPTS:
            mine[key] = {**{k: v for k, v in doc.items() if k != "tentativi_promemoria"}, "promemoria": now}
            report.reminders += delivered and delivery.admitted
        else:
            mine[key] = {**doc, "tentativi_promemoria": tries}
        await db.set(f"utenti/{uid}/anteprime/{key}", mine[key])


def phones_by_user(documents: list[tuple[str, dict]]) -> dict[str, list[tuple[str, str]]]:
    """The phones of each person: "utenti/<code>/telefoni/<id>" -> {code: [(path, token)]}."""
    found: dict[str, list[tuple[str, str]]] = {}
    for path, data in documents:
        parts = path.split("/")
        token = data.get("token")
        if len(parts) == 4 and parts[0] == "utenti" and parts[2] == "telefoni" and isinstance(token, str) and token:
            found.setdefault(parts[1], []).append((path, token))
    return found


def announcements_by_user(documents: list[tuple[str, dict]]) -> dict[str, dict[str, dict]]:
    """Saved announcements ``utenti/<code>/anteprime/<iTunes id>``: user code -> id -> document."""
    result: dict[str, dict[str, dict]] = {}
    for path, data in documents:
        parts = path.split("/")
        if len(parts) == 4 and parts[0] == "utenti" and parts[2] == "anteprime":
            result.setdefault(parts[1], {})[parts[3]] = data
    return result


async def check_announcements(db: DocumentStore, itunes: ReleaseSource, artist: FollowedArtist,
                              releases: list[DeezerRelease], seen: dict | None, now: datetime,
                              saved: dict[str, dict[str, dict]], report: Report,
                              admitted: Callable[[str], Awaitable[bool]]) -> dict:
    """The artist's pre-orders on iTunes, saved for the people who have it in Controllare
    (and are to be told: for the others nothing is created).
    A new one is saved marked ``da_riprovare``: ``run_check`` tells it and ``settle_announcements``
    closes it, so an announcement is never lost between saving and telling. Returns the iTunes
    fields to keep with the releases already seen."""
    try:
        itunes_id, fields, catalog = await itunes_id_for(itunes, artist.name, releases, seen, now)
        coming = upcoming(catalog, now.date())
    except ItunesError:
        report.itunes_errors += 1
        return itunes_fields(seen)
    if itunes_id:
        report.itunes_matched += 1
    for uid, data in artist.followers.items():
        if data.get("lista") != NOTIFY_LIST or not await admitted(uid):
            continue
        kinds = wanted_kinds(data)
        mine = saved.setdefault(uid, {})
        for release in coming:
            if release.kind not in kinds:
                continue
            key, path = str(release.id), f"utenti/{uid}/anteprime/{release.id}"
            old = mine.get(key)
            if old is None:
                doc = {**announcement_document(artist.name, artist.id, release, now), "da_riprovare": True, "tentativi": 0}
                await db.set(path, doc)
                mine[key] = doc
                report.announced += 1
            elif old.get("data") != release.release_date.isoformat():
                # The date moved: same announcement, new date, and a new reminder on the new day
                mine[key] = {k: v for k, v in old.items() if k != "tentativi_promemoria"}
                mine[key].update(data=release.release_date.isoformat(), promemoria=None)
                await db.set(path, mine[key])
    return fields


async def read_artist(db: DocumentStore, deezer: DiscographySource, artist: FollowedArtist, now: datetime,
                      ) -> tuple[dict | None, datetime, list[DeezerRelease]]:
    """What was already seen of the artist, when its name was checked and its discography. Gives
    ``artist`` its official name."""
    seen = await db.get(f"visti/{artist.id}")
    # Only trust the backend's dated copy, never a name from a user's backup.
    verified = (seen or {}).get("nome_verificato")
    if isinstance(verified, datetime) and now - verified < timedelta(days=30) and seen.get("nome"):
        artist.name = seen["nome"]
    else:
        official = await deezer.get_artist(int(artist.id))
        if official.id != int(artist.id) or not official.name.strip():
            raise DeezerError("Artista non riconosciuto")
        artist.name = official.name.strip()
        verified = now
    return seen, verified, await deezer.artist_releases(int(artist.id))


async def check_previews(db: DocumentStore, itunes: ReleaseSource, previews: list, now: datetime, report: Report,
                         saved: dict[str, dict[str, dict]], admitted: Callable[[str], Awaitable[bool]],
                         pending_seen: dict[str, dict], start: float) -> None:
    """The pre-orders on iTunes of the artists just read (``previews``: artist, releases, what was
    seen); the iTunes fields to keep go into ``pending_seen``."""
    # Oldest attempt first, including artists checked only on alternate Deezer runs.
    previews.sort(key=lambda item: (item[2] or {}).get("itunes_turno", now - timedelta(days=36500)))
    for index, (artist, releases, seen) in enumerate(previews):
        left = start + ITUNES_UNTIL - monotonic()
        if left <= 0:
            report.previews_postponed = len(previews) - index
            break
        state = pending_seen[artist.id]
        try:
            async with asyncio.timeout(min(left, 100)):
                fields = await check_announcements(db, itunes, artist, releases, seen, now, saved, report, admitted)
        except TimeoutError:
            report.previews_postponed += 1
            if left < 100 and index:
                # The last artist got only the tail of the budget. Start with it next time.
                continue
        else:
            for key in itunes_fields(state):
                del state[key]
            state.update(fields)
        state["itunes_turno"] = now


async def check_artists(db: DocumentStore, deezer: DiscographySource, itunes: ReleaseSource | None,
                        artists: dict[str, FollowedArtist], now: datetime, report: Report,
                        saved_announcements: dict[str, dict[str, dict]],
                        admitted: Callable[[str], Awaitable[bool]], start: float,
                        ) -> tuple[dict[str, UserNews], dict[str, dict], dict[str, set[str]]]:
    """Ask Deezer (and iTunes) about each artist and work out what each person is to be told.
    Nothing is told or marked "seen" here. Returns what is to tell per person, the ``visti``
    document to write for each Deezer artist, and the people due to be told about each artist."""
    today = now.date()
    per_user: dict[str, UserNews] = {}
    # "Seen" is written only after the people are told: if the run stops halfway, or a
    # notification fails, the next run finds the same releases again instead of losing them.
    pending_seen: dict[str, dict] = {}  # Deezer id -> its ``visti`` document
    recipients: dict[str, set[str]] = {}  # Deezer id -> the people due to be told about its news
    previews = []
    active = sorted((a for a in artists.values() if a.to_check), key=lambda a: a.id)
    previous = (await db.get(ROTATION_PATH) or {}).get("dopo", "") if active else ""
    active.sort(key=lambda a: a.id <= previous)
    for index, artist in enumerate(active):
        left = start + DEEZER_UNTIL - monotonic()
        if left <= 0:
            report.postponed = len(active) - index
            break
        try:
            async with asyncio.timeout(min(left, 90)):
                seen, verified, releases = await read_artist(db, deezer, artist, now)
        except TimeoutError:
            if left < 90 and index:
                report.postponed = len(active) - index
                break
            report.deezer_errors += 1
            continue
        except DeezerError:
            report.deezer_errors += 1
            continue
        report.checked += 1
        if seen is None:
            report.first_time += 1  # first time: everything becomes "seen", nothing is announced
            news = []
        else:
            news = find_new(artist, releases, seen, today)
        report.new_releases += len(news)
        for uid, data in artist.followers.items():
            if data.get("lista") == NOTIFY_LIST:
                kinds = wanted_kinds(data)
                mine = [n for n in news if n.kind in kinds]
                per_user.setdefault(uid, UserNews()).releases.extend(mine)
                if mine:
                    recipients.setdefault(artist.id, set()).add(uid)
        pending_seen[artist.id] = {**seen_state(artist, releases, now, seen), "nome_verificato": verified,
                                   **itunes_fields(seen)}
        if itunes and any(d.get("lista") == NOTIFY_LIST for d in artist.followers.values()):
            previews.append((artist, releases, seen))
    if 0 < report.postponed < len(active):
        report.cursor = active[-report.postponed - 1].id
    if itunes:
        await check_previews(db, itunes, previews, now, report, saved_announcements, admitted, pending_seen, start)
    return per_user, pending_seen, recipients


def song_release(song: dict, artist: FollowedArtist) -> NewRelease | None:
    """A song of the queue as a release to tell. Its id says it is a track: Deezer numbers albums apart."""
    try:
        day = date.fromisoformat(song.get("data") or "")
    except ValueError:
        day = None
    if not song.get("id") or not song.get("titolo"):
        return None
    release = DeezerRelease(id=f"brano-{song['id']}", title=song["titolo"], record_type="featuring", release_date=day,
                            cover=song.get("copertina") or None, link=song.get("link") or None)
    names = [n for n in song.get("artisti") or [] if normalize(n) != normalize(artist.name)]
    others = " · ".join(x for x in (", ".join(names[:3]), song.get("disco") or "") if x)
    return NewRelease(artist, release, "featuring", others or "Disco di altri")


async def queue_songs(db: DocumentStore, artists: dict[str, FollowedArtist], per_user: dict[str, UserNews],
                      admitted: Callable[[str], Awaitable[bool]], start: float, report: Report) -> dict[str, set[str]]:
    """Add the new songs on other people's records for who asked for them (``utenti/<code>``:
    ``dischi_altri``) and has the artist in Controllare with the featurings on. Returns, for each
    artist of the queue, the people due to be told: its document goes away once they have been."""
    recipients: dict[str, set[str]] = {}
    wants: dict[str, bool] = {}
    for path, doc in await db.collection_group(NEW_SONGS):
        if start + QUEUE_UNTIL - monotonic() <= 0:
            break  # the others wait in the queue
        artist_id = path.split("/")[-1]
        due = recipients.setdefault(artist_id, set())
        artist = artists.get(artist_id)
        if artist is None:
            continue
        for uid, data in artist.followers.items():
            if data.get("lista") != NOTIFY_LIST or "featuring" not in wanted_kinds(data) or not await admitted(uid):
                continue
            if uid not in wants:
                wants[uid] = (await db.get(f"utenti/{uid}") or {}).get("dischi_altri") is True
            if not wants[uid]:
                continue
            chosen = data.get("compare") if isinstance(data.get("compare"), dict) else {}  # already seen in the app
            mine = [n for s in doc.get("canzoni") or [] if s.get("chiave") not in chosen and (n := song_release(s, artist))]
            if mine:
                per_user.setdefault(uid, UserNews()).releases.extend(mine)
                due.add(uid)
                report.songs_told += len(mine)
    return recipients


async def queue_announcements(db: DocumentStore, saved: dict[str, dict[str, dict]],
                             per_user: dict[str, UserNews], today: date, artists: dict[str, FollowedArtist],
                             start: float, report: Report) -> None:
    """Add to each person what is still to tell about the announced releases: the new ones and
    the ones whose notification failed before (``da_riprovare``), and the reminders of the
    release day (not sent yet: ``promemoria`` stays empty until it is). Old announcements go away."""
    for uid, mine in saved.items():
        eligible = {}
        current = {}
        for key, doc in list(mine.items()):
            left = start + QUEUE_UNTIL - monotonic()
            if is_expired(doc, today):
                if left > 0:
                    with contextlib.suppress(TimeoutError):
                        async with asyncio.timeout(left):
                            await db.delete(f"utenti/{uid}/anteprime/{key}")
                            del mine[key]
                continue
            artist_id = str(doc.get("artista_id", ""))
            artist = artists.get(artist_id)
            if artist is None or uid not in artist.followers:
                continue
            # A run can take minutes. Refresh just the pairs due for delivery, once each.
            if (doc.get("da_riprovare") or is_due_today(doc, today)) and artist_id not in current:
                # Never consume the time reserved for sending Deezer releases.
                try:
                    if left <= 0:
                        raise TimeoutError
                    async with asyncio.timeout(left):
                        current[artist_id] = await db.get(f"utenti/{uid}/artisti/{artist_id}") or {}
                except TimeoutError:
                    report.alerts_postponed += 1
                    eligible[key] = doc
                    continue
            prefs = current.get(artist_id, artist.followers[uid])
            if prefs.get("lista") != NOTIFY_LIST or doc.get("tipo") not in wanted_kinds(prefs):
                continue
            eligible[key] = doc
            if doc.get("da_riprovare"):
                user = per_user.setdefault(uid, UserNews())
                user.announced.append(doc)
                user.announced_keys.append(key)
            if is_due_today(doc, today):
                user = per_user.setdefault(uid, UserNews())
                user.reminders.append(doc)
                user.reminder_keys.append(key)
        if uid in per_user:
            per_user[uid].skip_titles = announced_titles_around(eligible, today)


async def tell_everyone(db: DocumentStore, per_user: dict[str, UserNews], now: datetime,
                        sender_for: Callable[[str], NotificationSender], report: Report,
                        accounts: dict[str, bool] | None,
                        phones: dict[str, list[tuple[str, str]]], push: PushSender | None,
                        saved_announcements: dict[str, dict[str, dict]], start: float) -> set[str]:
    """Tell each person and close what went out. Returns the people to try again next run."""
    to_retry: set[str] = set()  # people a notification failed for: their artists are checked again
    for uid, user_news in per_user.items():
        if not user_news:
            continue
        left = start + DELIVERY_UNTIL - monotonic()
        if left <= 0:
            report.unfinished += 1
            to_retry.add(uid)
            continue
        try:
            async with asyncio.timeout(left):
                delivery = await tell_user(db, uid, user_news, now, sender_for, report, accounts, phones.get(uid, []), push)
                if not delivery.releases_ok:
                    to_retry.add(uid)
                await settle_announcements(db, uid, user_news, delivery, now, saved_announcements, report)
        except TimeoutError:
            report.unfinished += 1
            to_retry.add(uid)
        except FirestoreError:
            raise  # the database is not answering: stop here, nothing is marked "seen"
        except Exception:  # noqa: BLE001 - one person's unexpected error must not block everybody, every run
            report.user_errors += 1  # only the number goes in the public log
            to_retry.add(uid)
    return to_retry


async def send_summaries(db: DocumentStore, users: set[str], accounts: dict[str, bool] | None, now: datetime,
                         sender_for: Callable[[str], NotificationSender], phones: dict[str, list[tuple[str, str]]],
                         push: PushSender | None, announcements: dict[str, dict[str, dict]],
                         artists: dict[str, FollowedArtist], start: float, report: Report) -> None:
    """The Friday summary (app/riepilogo.py). Who could not be reached is tried again next run."""
    friday = summary_friday(now)
    if friday is None:
        return
    novita: dict[str, list[dict]] | None = None  # read only if somebody wants the summary
    for uid in sorted(users):
        if start + DELIVERY_UNTIL - monotonic() <= 0:
            return
        if not is_admitted(uid, accounts):
            continue
        settings_doc = await db.get(f"utenti/{uid}") or {}
        topic = str(settings_doc.get("ntfy") or "").strip()
        if settings_doc.get("riepilogo") is not True or not (TOPIC_PATTERN.match(topic) or phones.get(uid)):
            continue
        path = f"utenti/{uid}/{WEEKLY_COLLECTION}/ultimo"
        if (await db.get(path) or {}).get("venerdi") == friday.isoformat():
            continue
        if novita is None:
            novita = {}
            for doc_path, doc in await db.collection_group("novita"):
                novita.setdefault(owner_of(doc_path), []).append(doc)
        coming = [a for a in announcements.get(uid, {}).values()
                  if (artist := artists.get(str(a.get("artista_id", "")))) is not None
                  and (prefs := artist.followers.get(uid)) is not None
                  and prefs.get("lista") == NOTIFY_LIST and a.get("tipo") in wanted_kinds(prefs)]
        before = report.notifications + report.push_sent
        nothing = False
        try:
            notification = weekly_notification(novita.get(uid, []), coming, now)
            if notification is not None:
                sender = sender_for(topic) if TOPIC_PATTERN.match(topic) else None
                async with asyncio.timeout(max(0, start + DELIVERY_UNTIL - monotonic())):
                    await send_notifications(db, [], [notification], set(), sender, phones.get(uid, []), push, report)
        except FirestoreError:
            raise
        except Exception:  # noqa: BLE001 - one person's error must not block the others
            report.user_errors += 1
        else:
            nothing = notification is None
        if report.notifications + report.push_sent > before:
            report.summaries += 1
        elif not nothing:
            continue  # it reached nothing: next run
        await db.set(path, {"venerdi": friday.isoformat()})


def owner_of(path: str) -> str | None:
    """The user code of a document under ``utenti/<code>``."""
    parts = path.split("/")
    return parts[1] if len(parts) >= 2 and parts[0] == "utenti" else None


async def remove_deleted_accounts(db: DocumentStore, directory: AccountDirectory, documents: list[tuple[str, dict]],
                                  report: Report) -> dict[str, bool] | None:
    """Ask Firebase which of the people with data still have an account, and delete every
    document of those who do not (``documents``: all the paths under ``utenti``). Returns user
    code -> e-mail confirmed, or None when the list could not be read (nothing is deleted)."""
    owners = sorted({uid for path, _ in documents if (uid := owner_of(path))})
    if not owners:
        return {}
    try:
        accounts = await directory.lookup(owners)
    except AccountsError:
        return None
    if not accounts:
        # Nobody at all: more likely a wrong project or key than everyone gone. Delete nothing
        return None
    gone = set(owners) - set(accounts)
    # The folders' own documents last: what is left after an error is found again next run
    for path, _ in sorted(documents, key=lambda d: d[0].count("/"), reverse=True):
        if owner_of(path) in gone:
            await db.delete(path)
    report.accounts_removed = len(gone)
    return accounts


async def sweep_due(db: DocumentStore, now: datetime) -> bool:
    """Whether this run also looks for the leftovers of deleted accounts."""
    last = (await db.get(SWEEP_PATH) or {}).get("fatta")
    return not isinstance(last, datetime) or now - last >= SWEEP_AFTER


async def run_check(db: DocumentStore, deezer: DiscographySource, now: datetime,
                    sender_for: Callable[[str], NotificationSender], itunes: ReleaseSource | None = None,
                    push: PushSender | None = None, directory: AccountDirectory | None = None,
                    sweep: bool | None = False, *, started: float | None = None) -> list[str]:
    """One run: read, compare, tell; returns the lines of the report (numbers only).
    With ``directory`` (the accounts of Firebase) the people whose account no longer exists
    are skipped and the documents already read of theirs deleted first. With ``sweep`` (None: once a
    day: it reads every Novità, and the free plan of Firestore has 50,000 reads a day) also
    their Novità, settings and anything else left under ``utenti``."""
    start = monotonic() if started is None else started
    paused = [ACCOUNTS_UNREAD, "",
              "| Account eliminati: dati cancellati | 0 |"]
    if directory is None:
        return paused
    report = Report()
    artist_docs = await db.collection_group("artisti")
    announcement_docs = await db.collection_group("anteprime") if itunes else []
    phone_docs = await db.collection_group("telefoni")
    others = []
    if sweep is None:
        sweep = await sweep_due(db, now)
    if sweep:
        others = [d for name in ("novita", WEEKLY_COLLECTION, "utenti") for d in await db.collection_group(name)]
        if not itunes:
            others += await db.collection_group("anteprime")
    everything = [*artist_docs, *announcement_docs, *phone_docs, *others]
    accounts = await remove_deleted_accounts(db, directory, everything, report)
    if accounts is None:
        return paused
    if sweep:
        await db.set(SWEEP_PATH, {"fatta": now})
    keep = lambda docs: [d for d in docs if owner_of(d[0]) in accounts]  # noqa: E731
    artist_docs, announcement_docs, phone_docs = keep(artist_docs), keep(announcement_docs), keep(phone_docs)
    artists = group_artists(artist_docs)
    users = {uid for a in artists.values() for uid in a.followers}
    lists = Counter(data.get("lista") for a in artists.values() for data in a.followers.values())
    saved_announcements = announcements_by_user(announcement_docs) if itunes else {}

    async def admitted(uid: str) -> bool:
        return is_admitted(uid, accounts)

    phones = phones_by_user(phone_docs)
    report.phones = sum(len(p) for p in phones.values())
    today = now.date()
    per_user, pending_seen, recipients = await check_artists(
        db, deezer, itunes, artists, now, report, saved_announcements, admitted, start)
    await queue_announcements(db, saved_announcements, per_user, today, artists, start, report)
    songs_for = await queue_songs(db, artists, per_user, admitted, start, report)
    to_retry = await tell_everyone(db, per_user, now, sender_for, report, accounts, phones, push, saved_announcements, start)
    for artist_id, people in songs_for.items():
        if not people & to_retry:
            await db.delete(f"{NEW_SONGS}/{artist_id}")
    summary_error = None
    try:
        await send_summaries(db, users, accounts, now, sender_for, phones, push, saved_announcements, artists, start, report)
    except FirestoreError as err:
        summary_error = err  # what was told is saved as "seen" first, then the run fails
    last = ""
    for index, (artist_id, state) in enumerate(pending_seen.items()):
        if monotonic() >= start + SAVE_UNTIL:
            report.cursor = last or report.cursor
            report.to_retry += len(pending_seen) - index
            break
        last = artist_id
        if recipients.get(artist_id, set()) & to_retry:
            report.to_retry += 1
            continue
        await db.set(f"visti/{artist_id}", state)
    if summary_error is not None:
        raise summary_error
    if report.cursor:
        await db.set(ROTATION_PATH, {"dopo": report.cursor})
    await db.set(STATUS_PATH, {
        "ultimo_contatto": now,
        "origine": "controllo",
        "giro": run_url(),
        "utenti": len(users),
        "artisti": report.checked,
        "uscite_nuove": report.new_releases,
        "in_arrivo": report.announced,
    })
    return [
        f"✅ Giro del {now:%d/%m/%Y alle %H:%M}.",
        "",
        "| | Numero |",
        "|---|---|",
        f"| Utenti con almeno un artista | {len(users)} |",
        f"| Artisti in Controllare (per utente) | {lists['controllare']} |",
        f"| Artisti in Recuperando (per utente) | {lists['recuperando']} |",
        f"| Artisti rimandati su Deezer | {report.postponed} |",
        f"| Controlli iTunes rimandati | {report.previews_postponed} |",
        f"| Annunci e promemoria rimandati | {report.alerts_postponed} |",
        f"| Persone rimandate per tempo esaurito | {report.unfinished} |",
        f"| Artisti controllati su Deezer | {report.checked} |",
        f"| …controllati per la prima volta (senza avvisi) | {report.first_time} |",
        f"| Artisti non letti (errore di Deezer) | {report.deezer_errors} |",
        f"| Uscite nuove | {report.new_releases} |",
        f"| Artisti abbinati su iTunes | {report.itunes_matched} |",
        f"| Errori di iTunes | {report.itunes_errors} |",
        f"| Uscite in arrivo annunciate ora | {report.announced} |",
        f"| Promemoria «esce oggi» | {report.reminders} |",
        f"| Canzoni su dischi di altri da avvisare | {report.songs_told} |",
        f"| Riepiloghi del venerdì | {report.summaries} |",
        f"| Persone avvisate | {report.users_told} |",
        f"| Notifiche inviate | {report.notifications} |",
        f"| Notifiche non riuscite | {report.notification_errors} |",
        f"| Artisti da ricontrollare (notifica non riuscita) | {report.to_retry} |",
        f"| Persone con un errore imprevisto (riprovate) | {report.user_errors} |",
        f"| Telefoni con l'app Android | {report.phones} |",
        f"| Notifiche inviate all'app | {report.push_sent} |",
        f"| Notifiche all'app non riuscite | {report.push_errors} |",
        f"| Telefoni tolti (app disinstallata) | {report.phones_removed} |",
        f"| Persone senza notifiche (solo in Novità) | {report.no_topic} |",
        f"| Account con l'email non confermata (saltati) | {report.not_admitted} |",
        f"| Account eliminati: dati cancellati | {report.accounts_removed} |",
    ]


def ntfy_sender(topic: str) -> NotificationSender:
    """A sender that opens and closes its connection for each notification (a few per run)."""

    class _Sender:
        async def send(self, notification) -> None:
            async with NtfyClient(topic) as ntfy:
                await ntfy.send(notification)

    return _Sender()


async def run() -> tuple[str, bool]:
    now = datetime.now(ZoneInfo(settings.TIMEZONE)).replace(microsecond=0)
    start = time.perf_counter()
    setup = max(0, time.time() - float(os.environ.get("CNS_STARTED_AT", time.time())))
    started = monotonic() - setup
    try:
        info = service_account_info()
        project = info.get("project_id") or settings.FIREBASE_PROJECT_ID
        try:  # without FCM the check goes on: ntfy and Novità do not need it
            push_token = await asyncio.to_thread(service_account_token, info, FCM_SCOPES)
        except Exception:  # noqa: BLE001 - google-auth raises its own errors
            push_token = None
        try:  # no deliveries or cleanup without confirmed accounts
            auth_token = await asyncio.to_thread(service_account_token, info, AUTH_SCOPES)
        except Exception:  # noqa: BLE001
            auth_token = None
        fcm_client = FcmClient(project, push_token) if push_token else contextlib.nullcontext()
        auth_client = AuthClient(project, auth_token) if auth_token else contextlib.nullcontext()
        async with (FirestoreClient.from_settings() as db, DeezerClient() as deezer, ItunesClient() as itunes,
                    fcm_client as fcm, auth_client as directory):
            async with asyncio.timeout(max(0, started + 840 - monotonic())):
                lines = await run_check(db, deezer, now, ntfy_sender, itunes, fcm, directory, None, started=started)
                ok = lines[0] != ACCOUNTS_UNREAD  # nobody was told: the run must show as failed
        lines.append(f"Durata: {time.perf_counter() - start:.1f} secondi.")
    except TimeoutError:
        lines, ok = ["Controllo incompleto. Gli avvisi rimasti in sospeso saranno ripresi al prossimo giro."], False
    except FirestoreError as err:  # the reason without paths: they hold user codes, and the log is public
        lines, ok = [f"❌ {re.sub(r'[^ ]*/[^ ]*', '…', str(err))}"], False
    return "\n".join(["## Controllo delle uscite", "", *lines, ""]), ok


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    report, ok = asyncio.run(run())
    print(report)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:  # shown on the run page on GitHub
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(report)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
