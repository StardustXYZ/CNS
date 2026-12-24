"""Announced releases in the scheduled check, with fake Firestore, Deezer, iTunes and ntfy:
"In arrivo" once, the date moving, "Esce oggi" on the day, no second notification from
Deezer, old announcements removed, the iTunes match saved."""

from __future__ import annotations

from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import pytest

from app.controllo import MAX_ATTEMPTS, FollowedArtist, run_check, seen_state, sweep_due
from app.services.accounts import AccountsError
from tests.conftest import VerifiedAccounts
from app.services.deezer import DeezerArtist, DeezerRelease
from app.services.firestore import FirestoreError
from app.services.itunes import ItunesArtist, ItunesError, ItunesRelease

ROME = ZoneInfo("Europe/Rome")
NOW = datetime(2026, 11, 13, 9, 17, tzinfo=ROME)
AVA = "12948083"
ITUNES_AVA = 1265164818


def deezer_rel(id_, title, day, kind="single"):
    return DeezerRelease(id=id_, title=title, record_type=kind, release_date=date.fromisoformat(day),
                         cover=f"https://cdn/{id_}.jpg", link=f"https://www.deezer.com/album/{id_}")


def itunes_rel(id_, title, day, kind="single"):
    return ItunesRelease(id=id_, title=title, kind=kind, release_date=date.fromisoformat(day),
                         cover=f"https://is1/{id_}.jpg", link=f"https://music.apple.com/it/album/{id_}")


AVA_DEEZER = [deezer_rel(1, "Sweet but Psycho", "2018-08-17"), deezer_rel(2, "Heaven & Hell", "2020-09-18", "album")]
AVA_ITUNES_OLD = [itunes_rel(901, "Sweet but Psycho", "2018-08-17"), itunes_rel(902, "Heaven & Hell", "2020-09-18", "album")]


class FakeStore:
    def __init__(self, docs):
        self.docs = dict(docs)

    async def collection_group(self, collection_id):
        return [(p, d) for p, d in self.docs.items() if p.split("/")[-2] == collection_id]

    async def get(self, path):
        return self.docs.get(path)

    async def set(self, path, data):
        self.docs[path] = data

    async def delete(self, path):
        self.docs.pop(path, None)


class FakeDeezer:
    def __init__(self, releases):
        self.releases = releases

    async def get_artist(self, artist_id):
        return DeezerArtist(artist_id, ("Ava Max" if str(artist_id) == AVA else "Altro"))

    async def artist_releases(self, artist_id):
        return self.releases


class FakeItunes:
    def __init__(self, releases, broken=False):
        self.releases, self.broken, self.searches = releases, broken, 0

    async def search_artists(self, name):
        self.searches += 1
        if self.broken:
            raise ItunesError("HTTP 403")
        return [ItunesArtist(ITUNES_AVA, "Ava Max", "Pop")]

    async def artist_releases(self, artist_id):
        if self.broken:
            raise ItunesError("HTTP 403")
        return self.releases


class FakeNtfy:
    def __init__(self):
        self.sent = []

    def __call__(self, topic):
        outer = self

        class Sender:
            async def send(self, n):
                outer.sent.append(n)

        return Sender()


def store(lista="controllare", extra=None, **artist_fields):
    seen = seen_state(FollowedArtist(AVA, "Ava Max"), AVA_DEEZER, NOW)
    return FakeStore({
        f"utenti/vincenzo/artisti/{AVA}": {"nome": "Ava Max", "lista": lista, **artist_fields},
        "utenti/vincenzo": {"ntfy": "argomento"},
        f"visti/{AVA}": seen,
        **(extra or {}),
    })


class FakeDirectory:
    """The accounts of Firebase: user code -> e-mail confirmed (missing: the account is gone)."""

    def __init__(self, accounts, broken=False):
        self.accounts, self.broken, self.asked = accounts, broken, []

    async def lookup(self, uids):
        self.asked.append(list(uids))
        if self.broken:
            raise AccountsError("HTTP 403")
        return {u: v for u, v in self.accounts.items() if u in uids}


async def run(s, itunes, deezer=AVA_DEEZER, now=NOW, directory=None, sweep=True):
    ntfy = FakeNtfy()
    lines = await run_check(s, FakeDeezer(deezer), now, ntfy, itunes, None, directory or VerifiedAccounts(), sweep)
    return ntfy, lines


async def test_announced_release_is_saved_and_notified_once():
    s = store()
    itunes = FakeItunes(AVA_ITUNES_OLD + [itunes_rel(950, "Nuovo Album", "2026-12-04", "album")])
    ntfy, lines = await run(s, itunes)
    assert [n.title for n in ntfy.sent] == ["In arrivo: Ava Max"]
    assert "Esce il 04/12/2026" in ntfy.sent[0].message and "(Album)" in ntfy.sent[0].message
    doc = s.docs["utenti/vincenzo/anteprime/950"]
    assert (doc["titolo"], doc["data"], doc["tipo"], doc["promemoria"]) == ("Nuovo Album", "2026-12-04", "album", None)
    assert "| Uscite in arrivo annunciate ora | 1 |" in lines
    # The iTunes match is saved: next time no search
    assert s.docs[f"visti/{AVA}"]["itunes_id"] == ITUNES_AVA
    ntfy, _ = await run(s, itunes)
    assert ntfy.sent == [] and itunes.searches == 1


async def test_a_moved_date_updates_the_announcement_without_a_new_notification():
    s = store()
    await run(s, FakeItunes(AVA_ITUNES_OLD + [itunes_rel(950, "Nuovo Album", "2026-12-04", "album")]))
    ntfy, _ = await run(s, FakeItunes(AVA_ITUNES_OLD + [itunes_rel(950, "Nuovo Album", "2026-12-11", "album")]))
    assert ntfy.sent == []
    assert s.docs["utenti/vincenzo/anteprime/950"]["data"] == "2026-12-11"


async def test_release_day_reminder_once_and_no_second_notification_from_deezer():
    s = store(extra={"utenti/vincenzo/anteprime/950": {
        "artista": "Ava Max", "artista_id": AVA, "titolo": "Nuovo Album", "tipo": "album", "data": "2026-12-04",
        "copertina": "", "link": "", "spotify": "", "avvisata": NOW, "promemoria": None}})
    day = datetime(2026, 12, 4, 9, 17, tzinfo=ROME)
    itunes = FakeItunes(AVA_ITUNES_OLD + [itunes_rel(950, "Nuovo Album", "2026-12-04", "album")])  # not "upcoming" any more
    # The same morning it arrives on Deezer too
    deezer = AVA_DEEZER + [deezer_rel(3, "Nuovo Album (Deluxe)", "2026-12-04", "album")]
    ntfy, lines = await run(s, itunes, deezer, now=day)
    assert [n.title for n in ntfy.sent] == ["Esce oggi: Ava Max"]  # not also "Nuovo album: Ava Max"
    assert "utenti/vincenzo/novita/3" in s.docs  # still in the history
    assert s.docs["utenti/vincenzo/anteprime/950"]["promemoria"] == day
    ntfy, _ = await run(s, itunes, deezer, now=day + timedelta(hours=3))
    assert ntfy.sent == []  # one reminder only


async def test_old_announcements_are_removed():
    s = store(extra={"utenti/vincenzo/anteprime/940": {"artista": "Ava Max", "titolo": "Vecchio", "data": "2026-10-01", "promemoria": NOW}})
    await run(s, FakeItunes(AVA_ITUNES_OLD))
    assert "utenti/vincenzo/anteprime/940" not in s.docs


async def test_only_controllare_and_wanted_kinds():
    coming = AVA_ITUNES_OLD + [itunes_rel(951, "Nuovo Singolo", "2026-11-20")]
    s = store(tipi_avviso=["album"])  # no singles
    ntfy, _ = await run(s, FakeItunes(coming))
    assert ntfy.sent == [] and "utenti/vincenzo/anteprime/951" not in s.docs
    s = store(lista="recuperando")
    itunes = FakeItunes(coming)
    ntfy, _ = await run(s, itunes)
    assert ntfy.sent == [] and itunes.searches == 0  # nobody has it in Controllare: iTunes is not even asked


async def test_no_match_is_retried_after_a_week():
    s = store()
    itunes = FakeItunes([itunes_rel(990, "Nessun titolo in comune", "2019-01-01")])
    await run(s, itunes)
    assert "itunes_id" not in s.docs[f"visti/{AVA}"] and s.docs[f"visti/{AVA}"]["itunes_cercato"] == NOW
    await run(s, itunes, now=NOW + timedelta(days=2))
    assert itunes.searches == 1
    await run(s, itunes, now=NOW + timedelta(days=8))
    assert itunes.searches == 2


async def test_itunes_errors_do_not_stop_the_check():
    s = store()
    ntfy, lines = await run(s, FakeItunes([], broken=True), AVA_DEEZER + [deezer_rel(3, "Singolo Nuovo", "2026-11-12")])
    assert "| Errori di iTunes | 1 |" in lines
    assert [n.title for n in ntfy.sent] == ["Nuovo singolo: Ava Max"]  # Deezer's news still arrives


async def test_more_than_three_announcements_become_one():
    coming = AVA_ITUNES_OLD + [itunes_rel(960 + i, f"Singolo {i}", f"2026-12-0{i + 1}") for i in range(4)]
    ntfy, _ = await run(store(), FakeItunes(coming))
    assert [n.title for n in ntfy.sent] == ["4 uscite in arrivo"]
    assert "Ava Max: Singolo 0 (01/12)" in ntfy.sent[0].message


async def test_report_has_no_titles():
    _, lines = await run(store(), FakeItunes(AVA_ITUNES_OLD + [itunes_rel(950, "Titolo Segreto", "2026-12-04", "album")]))
    assert "Titolo Segreto" not in "\n".join(lines) and "Ava Max" not in "\n".join(lines)


# ---- A failure must not lose an announcement or a reminder ----

class FlakyStore(FakeStore):
    """Firestore has a bad moment the first time a given document is read."""

    def __init__(self, docs, fail_get=()):
        super().__init__(docs)
        self.fail_get = set(fail_get)

    async def get(self, path):
        if path in self.fail_get:
            self.fail_get.discard(path)
            raise FirestoreError("Firestore ha risposto con HTTP 503: giù")
        return await super().get(path)


class PickyNtfy:
    """A sender that fails for the notifications whose title starts with one of ``broken``."""

    def __init__(self, broken=()):
        self.sent, self.broken = [], tuple(broken)

    def __call__(self, topic):
        outer = self

        class Sender:
            async def send(self, n):
                if outer.broken and n.title.startswith(outer.broken):
                    raise RuntimeError("ntfy giù")
                outer.sent.append(n)

        return Sender()


NEW_ALBUM = AVA_ITUNES_OLD + [itunes_rel(950, "Nuovo Album", "2026-12-04", "album")]
ANNOUNCED = {"artista": "Ava Max", "artista_id": AVA, "titolo": "Nuovo Album", "tipo": "album", "data": "2026-12-04",
             "copertina": "", "link": "", "spotify": "", "avvisata": NOW, "promemoria": None}
DAY = datetime(2026, 12, 4, 9, 17, tzinfo=ROME)


async def check(s, itunes, ntfy, deezer=AVA_DEEZER, now=NOW):
    return await run_check(s, FakeDeezer(deezer), now, ntfy, itunes, directory=VerifiedAccounts())


async def test_an_announcement_is_not_lost_if_the_run_stops_before_telling():
    s = store()
    s = FlakyStore(s.docs, fail_get=["utenti/vincenzo"])  # the person's settings are read when telling them
    itunes = FakeItunes(NEW_ALBUM)
    with pytest.raises(FirestoreError):
        await check(s, itunes, PickyNtfy())
    ntfy = PickyNtfy()
    await check(s, itunes, ntfy)
    assert [n.title for n in ntfy.sent] == ["In arrivo: Ava Max"]
    assert "da_riprovare" not in s.docs["utenti/vincenzo/anteprime/950"]
    again = PickyNtfy()
    await check(s, itunes, again)
    assert again.sent == []


async def test_a_failed_announcement_is_tried_again_and_then_left_alone():
    s = store()
    itunes = FakeItunes(NEW_ALBUM)
    await check(s, itunes, PickyNtfy(broken=["In arrivo"]))
    assert s.docs["utenti/vincenzo/anteprime/950"]["da_riprovare"] is True  # it is in the app meanwhile
    ntfy = PickyNtfy()
    lines = await check(s, itunes, ntfy)
    assert [n.title for n in ntfy.sent] == ["In arrivo: Ava Max"]
    assert "da_riprovare" not in s.docs["utenti/vincenzo/anteprime/950"]
    assert "| Uscite in arrivo annunciate ora | 0 |" in lines  # the second time it is not new
    again = PickyNtfy()
    await check(s, itunes, again)
    assert again.sent == []


async def test_an_announcement_gives_up_after_a_few_runs():
    s = store()
    itunes = FakeItunes(NEW_ALBUM)
    for run_number in range(MAX_ATTEMPTS):
        assert s.docs.get("utenti/vincenzo/anteprime/950", {}).get("da_riprovare", True), f"run {run_number}"
        await check(s, itunes, PickyNtfy(broken=["In arrivo"]))
    assert "da_riprovare" not in s.docs["utenti/vincenzo/anteprime/950"]
    again = PickyNtfy()
    await check(s, itunes, again)
    assert again.sent == []


async def test_a_failed_reminder_is_tried_again_the_same_day():
    s = store(extra={"utenti/vincenzo/anteprime/950": dict(ANNOUNCED)})
    itunes = FakeItunes(NEW_ALBUM)
    await check(s, itunes, PickyNtfy(broken=["Esce oggi"]), now=DAY)
    assert not s.docs["utenti/vincenzo/anteprime/950"]["promemoria"]  # not told yet
    ntfy = PickyNtfy()
    await check(s, itunes, ntfy, now=DAY + timedelta(hours=3))
    assert [n.title for n in ntfy.sent] == ["Esce oggi: Ava Max"]
    assert s.docs["utenti/vincenzo/anteprime/950"]["promemoria"] == DAY + timedelta(hours=3)
    again = PickyNtfy()
    await check(s, itunes, again, now=DAY + timedelta(hours=6))
    assert again.sent == []


async def test_a_reminder_gives_up_after_a_few_runs():
    s = store(extra={"utenti/vincenzo/anteprime/950": dict(ANNOUNCED)})
    itunes = FakeItunes(NEW_ALBUM)
    for hours in range(0, 3 * MAX_ATTEMPTS, 3):
        await check(s, itunes, PickyNtfy(broken=["Esce oggi"]), now=DAY + timedelta(hours=hours))
    assert s.docs["utenti/vincenzo/anteprime/950"]["promemoria"]  # stopped trying
    again = PickyNtfy()
    await check(s, itunes, again, now=DAY + timedelta(hours=12))
    assert again.sent == []


async def test_a_failed_announcement_does_not_repeat_the_new_release_notification():
    s = store()
    deezer = AVA_DEEZER + [deezer_rel(3, "Singolo Nuovo", "2026-11-12")]
    itunes = FakeItunes(NEW_ALBUM)
    first = PickyNtfy(broken=["In arrivo"])
    lines = await check(s, itunes, first, deezer)
    assert [n.title for n in first.sent] == ["Nuovo singolo: Ava Max"]
    assert "| Artisti da ricontrollare (notifica non riuscita) | 0 |" in lines  # the release went out fine
    second = PickyNtfy()
    await check(s, itunes, second, deezer)
    assert [n.title for n in second.sent] == ["In arrivo: Ava Max"]  # only the announcement


# ---- Accounts: a deleted one loses its data, an unconfirmed one gets nothing ----

def with_another_person(**extra):
    return store(extra={
        "utenti/ex": {"ntfy": "argomento-dell-ex"},
        f"utenti/ex/artisti/{AVA}": {"nome": "Ava Max", "lista": "controllare"},
        "utenti/ex/novita/1": {"titolo": "Sweet but Psycho"},
        "utenti/ex/telefoni/telefono-di-prova": {"token": "t"},
        **extra,
    })


async def test_a_deleted_account_gets_nothing_and_all_its_data_go():
    s = with_another_person()
    ntfy, lines = await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({"vincenzo": True}))
    assert not any(p.startswith("utenti/ex") for p in s.docs)
    assert "utenti/vincenzo/anteprime/950" in s.docs
    assert [n.title for n in ntfy.sent] == ["In arrivo: Ava Max"]
    assert "| Account eliminati: dati cancellati | 1 |" in lines
    assert "| Uscite in arrivo annunciate ora | 1 |" in lines  # one person, not two
    assert not any("utenti/ex" in line or "argomento-dell-ex" in line for line in lines)  # only the number


async def test_without_the_night_sweep_only_the_documents_already_read_are_deleted():
    # Every 3 hours the check reads the artists anyway: those go. Novità and settings are read
    # (and deleted) only in the night run, to stay inside the free reads of Firestore
    s = with_another_person()
    _, lines = await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({"vincenzo": True}), sweep=False)
    assert f"utenti/ex/artisti/{AVA}" not in s.docs
    assert "utenti/ex/novita/1" in s.docs and "utenti/ex" in s.docs
    assert "| Account eliminati: dati cancellati | 1 |" in lines


async def test_an_account_with_the_email_not_confirmed_gets_nothing_but_keeps_its_data():
    s = with_another_person()
    ntfy, lines = await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({"vincenzo": True, "ex": False}))
    assert f"utenti/ex/artisti/{AVA}" in s.docs
    assert not any(p.startswith("utenti/ex/anteprime/") for p in s.docs)
    assert [n.title for n in ntfy.sent] == ["In arrivo: Ava Max"]
    assert "| Account eliminati: dati cancellati | 0 |" in lines


async def test_if_the_accounts_cannot_be_read_nothing_is_deleted_or_sent():
    s = with_another_person()
    ntfy, lines = await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({}, broken=True))
    assert f"utenti/ex/artisti/{AVA}" in s.docs
    assert ntfy.sent == []
    assert not any("/anteprime/" in path for path in s.docs)
    ntfy, _ = await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({"vincenzo": True}))
    assert len(ntfy.sent) == 1
    assert any("Elenco degli account di Firebase non letto" in line for line in lines)


async def test_an_empty_list_of_accounts_deletes_nothing():
    # Nobody at all is more likely a wrong project than everyone gone
    s = with_another_person()
    before = dict(s.docs)
    ntfy, lines = await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({}))
    assert not ntfy.sent and s.docs == before
    assert "utenti/vincenzo" in s.docs and f"utenti/ex/artisti/{AVA}" in s.docs
    assert "| Account eliminati: dati cancellati | 0 |" in lines
    assert any("Elenco degli account di Firebase non letto" in line for line in lines)


async def test_a_reminder_for_an_unconfirmed_account_is_not_counted_as_sent():
    s = with_another_person(**{"utenti/ex/anteprime/950": dict(ANNOUNCED)})
    del s.docs["utenti/vincenzo/artisti/" + AVA]  # only the other person follows the artist
    ntfy, lines = await run(s, FakeItunes(NEW_ALBUM), now=DAY, directory=FakeDirectory({"vincenzo": True, "ex": False}))
    assert ntfy.sent == []
    assert "| Promemoria «esce oggi» | 0 |" in lines


async def test_recheck_weak_legacy_match_and_keep_bare_id():
    s = store()
    s.docs[f"visti/{AVA}"].update(itunes_id=17, itunes_comuni=1)
    itunes = FakeItunes(AVA_ITUNES_OLD)
    await run(s, itunes)
    assert s.docs[f"visti/{AVA}"]["itunes_id"] == ITUNES_AVA
    s = store()
    s.docs[f"visti/{AVA}"]["itunes_id"] = ITUNES_AVA
    await run(s, itunes)
    assert itunes.searches == 1
    await run(s, itunes, now=NOW + timedelta(days=31))
    assert itunes.searches == 2


async def test_one_lookup_per_match_and_oldest_preview_first(monkeypatch):
    clock = [0]
    monkeypatch.setattr("app.controllo.monotonic", lambda: clock[0])
    lookups = []

    class Slow(FakeItunes):
        async def artist_releases(self, artist_id):
            lookups.append(artist_id)
            clock[0] += 575
            return self.releases

    s = store(extra={"utenti/vincenzo/artisti/9": {"nome": "Altro", "lista": "controllare"},
                     "visti/9": {"itunes_id": 88, "ids": ["1", "2", "3"]}})
    itunes = Slow(AVA_ITUNES_OLD)
    ntfy, lines = await run(s, itunes, AVA_DEEZER + [deezer_rel(3, "Nuovo", NOW.date().isoformat())])
    assert len(ntfy.sent) == 1 and "3" in s.docs[f"visti/{AVA}"]["ids"]
    assert lookups == [ITUNES_AVA]
    assert "| Controlli iTunes rimandati | 1 |" in lines
    await run(s, itunes, now=NOW + timedelta(hours=3))
    assert lookups == [ITUNES_AVA, 88]


@pytest.mark.parametrize("change", [None, {"lista": "archivio"}, {"lista": "controllare", "tipi_avviso": ["single"]}])
async def test_reminder_and_pending_announcement_respect_current_preferences(change):
    s = store(extra={"utenti/vincenzo/anteprime/950": {**ANNOUNCED, "da_riprovare": True}})
    path = f"utenti/vincenzo/artisti/{AVA}"
    if change is None:
        del s.docs[path]
    else:
        s.docs[path].update(change)
    ntfy, _ = await run(s, FakeItunes(NEW_ALBUM), now=DAY)
    assert not ntfy.sent
    assert s.docs["utenti/vincenzo/anteprime/950"]["promemoria"] is None


async def test_preferences_changed_during_check():
    s = store(extra={"utenti/vincenzo/anteprime/950": dict(ANNOUNCED)})

    class Changed(FakeItunes):
        async def artist_releases(self, artist_id):
            s.docs[f"utenti/vincenzo/artisti/{AVA}"] = {"lista": "archivio"}
            return self.releases

    ntfy, _ = await run(s, Changed(NEW_ALBUM), now=DAY)
    assert not ntfy.sent


def test_same_title_other_artist_or_type_still_notified():
    from app.anteprime import announced_titles_around
    from app.controllo import NewRelease, UserNews, release_notifications

    song = deezer_rel(3, "Tonight", "2026-12-04")
    album = deezer_rel(4, "Tonight", "2026-12-04", "album")
    keys = announced_titles_around({"1": {**ANNOUNCED, "titolo": "Tonight"}}, DAY.date())
    news = UserNews(releases=[NewRelease(FollowedArtist(AVA, "Ava Max"), song, "single"),
                              NewRelease(FollowedArtist("2", "Delta"), album, "album")], skip_titles=keys)
    assert len(release_notifications(news, DAY)) == 2


def test_guest_and_lead_share_a_single_notification_or_reminder():
    from app.anteprime import announced_titles_around
    from app.controllo import NewRelease, UserNews, release_notifications

    song = deezer_rel(3, "Tonight (feat. Delta)", "2026-12-04")
    news = UserNews(releases=[NewRelease(FollowedArtist("2", "Delta"), song, "featuring"),
                              NewRelease(FollowedArtist(AVA, "Ava Max"), song, "single")])
    assert len(release_notifications(news, DAY)) == 1
    doc = {**ANNOUNCED, "titolo": "Tonight", "tipo": "single"}
    news.skip_titles = announced_titles_around({"1": doc}, DAY.date())
    assert release_notifications(news, DAY) == []


async def test_slow_reminder_queue_still_leaves_time_for_releases(monkeypatch):
    s = store(extra={"utenti/vincenzo/anteprime/950": dict(ANNOUNCED)})
    monkeypatch.setattr("app.controllo.QUEUE_UNTIL", 0)
    deezer = AVA_DEEZER + [deezer_rel(3, "Altro", DAY.date().isoformat())]
    ntfy, lines = await run(s, FakeItunes(NEW_ALBUM), deezer, now=DAY)
    assert [n.title for n in ntfy.sent] == ["Nuovo singolo: Ava Max"]
    assert s.docs["utenti/vincenzo/anteprime/950"]["promemoria"] is None
    assert "| Annunci e promemoria rimandati | 1 |" in lines
    assert "3" in s.docs[f"visti/{AVA}"]["ids"]

async def test_the_sweep_is_done_once_a_day_whatever_the_hour_of_the_runs():
    # GitHub starts the runs hours late or skips them: on 20/12/2026 none began between 1 and 4
    s = store()
    assert await sweep_due(s, NOW)  # never done
    await run(s, FakeItunes(NEW_ALBUM), sweep=True)
    assert not await sweep_due(s, NOW + timedelta(hours=9))
    assert await sweep_due(s, NOW + timedelta(hours=21))


async def test_the_scheduled_run_sweeps_only_when_a_day_has_passed():
    s = with_another_person()
    s.docs["config/pulizia"] = {"fatta": NOW - timedelta(hours=9)}
    await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({"vincenzo": True}), sweep=None)
    assert "utenti/ex/novita/1" in s.docs
    s = with_another_person()
    s.docs["config/pulizia"] = {"fatta": NOW - timedelta(hours=21)}
    await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({"vincenzo": True}), sweep=None)
    assert not any(p.startswith("utenti/ex") for p in s.docs)
    assert s.docs["config/pulizia"] == {"fatta": NOW}


async def test_a_run_without_the_list_of_accounts_leaves_the_sweep_to_the_next():
    s = store()
    await run(s, FakeItunes(NEW_ALBUM), directory=FakeDirectory({}), sweep=True)
    assert await sweep_due(s, NOW)
