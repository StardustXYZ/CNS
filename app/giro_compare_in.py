"""The "Compare in" run on GitHub Actions, once a night, apart from the check every 3 hours.

1. Reads the artists of every user from Firestore: each Deezer artist is searched once for everybody.
2. Searches the ones whose turn has come (``config/compare_in``): the new ones first, then those
   searched two weeks ago. It takes minutes for each artist, so what does not fit waits for the next run.
3. Writes the songs in ``compare/<Deezer id>``, one document for each artist: the apps read one
   document to show them all. What a person decides about a song ("È suo", "Non è suo",
   "Ascoltato") is not here: it is in that person's own artist document (field ``compare``), so a
   new search never touches it and it can always be changed.
4. The songs that came out since the last search go in ``compare_nuove/<Deezer id>``: the check
   every 3 hours tells who wants to know (app/controllo.py) and takes the document away.

The run's log is public: it shows only numbers, never the names of the artists or the users' codes.

Usage:
    python -m app.giro_compare_in
Exit code 1 if Firestore could not be read or written, or if every search failed.
"""

from __future__ import annotations

import asyncio
from dataclasses import dataclass
from datetime import datetime, timedelta
import os
import re
import sys
from time import monotonic
from zoneinfo import ZoneInfo

from app.config import settings
from app.controllo import LISTS_TO_CHECK, NEW_SONGS, group_artists
from app.services.compare_in import CompareIn, compare_in, song_key
from app.services.deezer import DeezerClient, DeezerError, DeezerNotFound, DeezerTrack
from app.services.firestore import DocumentStore, FirestoreClient, FirestoreError
from app.services.musicbrainz import MusicBrainzClient, MusicBrainzError

TURNS_PATH = "config/compare_in"  # Deezer id -> when to search it again (closed to the apps)
SEARCH_AGAIN = timedelta(days=14)
RETRY_AFTER = timedelta(days=1)  # Deezer or MusicBrainz did not answer
START_UNTIL = 35 * 60  # seconds from the start: after this no other artist is begun
STOP_AT = 50 * 60  # the search in progress is dropped here
MAX_SONGS = 800  # a document of Firestore holds 1 MiB
NEW_DAYS = 60  # an older song found only now is the catalogue filling in, not news
SURE, TO_CONFIRM = "certa", "confermare"


@dataclass
class Report:
    artists: int = 0
    searched: int = 0
    postponed: int = 0
    errors: int = 0
    missing: int = 0  # artists Deezer does not have any more
    songs: int = 0
    to_confirm: int = 0
    cut: int = 0  # songs left out of a document that was too long
    removed: int = 0
    new_songs: int = 0  # out since the last search, to be told


def song_document(track: DeezerTrack, state: str) -> dict:
    return {
        "chiave": song_key(track.title),  # the same after every search, even if Deezer's track changes
        "stato": state,
        "id": str(track.id),
        "titolo": track.title[:300],
        "artisti": [name[:200] for name in track.artist_names[:20]],
        "disco": track.album[:300],
        "disco_id": str(track.album_id or ""),
        "data": track.release_date.isoformat() if track.release_date else "",
        "copertina": track.cover or "",
        "link": track.link or "",
    }


def artist_document(result: CompareIn, now: datetime) -> tuple[dict, int]:
    """The document of the apps and how many songs did not fit. A song is there once, the sure one first."""
    tracks = [(t, SURE) for t in result.found]
    tracks += [(t, TO_CONFIRM) for t in [*result.to_confirm, *(t for record in result.by_name for t in record)]]
    songs: dict[str, dict] = {}
    for track, state in tracks:
        song = song_document(track, state)
        songs.setdefault(song["chiave"], song)
    kept = list(songs.values())[:MAX_SONGS]
    return {"canzoni": kept, "collegato": result.linked, "aggiornato": now}, len(songs) - len(kept)


def new_songs(before: dict | None, document: dict, now: datetime) -> list[dict]:
    """The sure and recent songs that the last search did not have; none the first time."""
    if before is None:
        return []
    known = {s.get("chiave") for s in before.get("canzoni") or []}
    oldest = (now - timedelta(days=NEW_DAYS)).date().isoformat()
    return [s for s in document["canzoni"] if s["stato"] == SURE and s["chiave"] not in known and s["data"] >= oldest]


async def run_search(db: DocumentStore, deezer, musicbrainz, now: datetime, *, clock=monotonic) -> Report:
    start = clock()
    report = Report()
    artists = group_artists(await db.collection_group("artisti"))
    if not artists:  # more likely a failed reading than nobody left: nothing is deleted
        return report
    turns: dict[str, datetime] = dict((await db.get(TURNS_PATH) or {}).get("prossima") or {})

    for artist_id in [i for i in turns if i not in artists]:  # nobody follows it any more
        await db.delete(f"compare/{artist_id}")
        del turns[artist_id]
        report.removed += 1
    if report.removed:
        await db.set(TURNS_PATH, {"prossima": turns})

    wanted = {a.id for a in artists.values() if any(d.get("lista") in LISTS_TO_CHECK for d in a.followers.values())}
    report.artists = len(wanted)
    due = sorted((i for i in wanted if i not in turns or turns[i] <= now),
                 key=lambda i: (i in turns, turns.get(i, now), int(i)))
    for index, artist_id in enumerate(due):
        spent = clock() - start
        if spent >= START_UNTIL:
            report.postponed = len(due) - index
            break
        try:
            async with asyncio.timeout(STOP_AT - spent):
                result = await compare_in(deezer, musicbrainz, int(artist_id))
        except TimeoutError:
            if index:  # it did not have the whole time: next run
                report.postponed = len(due) - index
                break
            report.errors += 1  # alone it takes more than a run: the others must not wait for it
            turns[artist_id] = now + SEARCH_AGAIN
        except DeezerNotFound:  # its page is not on Deezer any more: asking again every night is useless
            report.missing += 1
            turns[artist_id] = now + SEARCH_AGAIN
        except (DeezerError, MusicBrainzError):  # what was found last time stays
            report.errors += 1
            turns[artist_id] = now + RETRY_AFTER
        else:
            document, cut = artist_document(result, now)
            path = f"compare/{artist_id}"
            before = await db.get(path) if artist_id in turns else None  # the first search costs no reading
            news = new_songs(before, document, now)
            if news:  # first the queue: a run that stops here finds them again
                await db.set(f"{NEW_SONGS}/{artist_id}", {"canzoni": news, "trovate": now})
                report.new_songs += len(news)
            await db.set(path, document)
            turns[artist_id] = now + SEARCH_AGAIN
            report.searched += 1
            report.songs += len(document["canzoni"])
            report.to_confirm += sum(s["stato"] == TO_CONFIRM for s in document["canzoni"])
            report.cut += cut
        await db.set(TURNS_PATH, {"prossima": turns})  # at once: a run that stops does not start again from zero
    return report


def report_lines(report: Report) -> list[str]:
    return [
        "| | Numero |",
        "|---|---|",
        f"| Artisti seguiti | {report.artists} |",
        f"| Artisti cercati ora | {report.searched} |",
        f"| Artisti rimandati al prossimo giro | {report.postponed} |",
        f"| Ricerche non riuscite | {report.errors} |",
        f"| Artisti che Deezer non ha più | {report.missing} |",
        f"| Canzoni trovate in dischi di altri | {report.songs} |",
        f"| …da confermare | {report.to_confirm} |",
        f"| …uscite dopo l'ultima ricerca | {report.new_songs} |",
        f"| Canzoni lasciate fuori (troppe) | {report.cut} |",
        f"| Artisti tolti (non li segue più nessuno) | {report.removed} |",
    ]


async def run() -> tuple[str, bool]:
    now = datetime.now(ZoneInfo(settings.TIMEZONE)).replace(microsecond=0)
    try:
        async with (FirestoreClient.from_settings() as db, DeezerClient(retry_network=True) as deezer,
                    MusicBrainzClient() as musicbrainz):
            report = await run_search(db, deezer, musicbrainz, now)
        lines, ok = report_lines(report), not report.errors or report.searched > 0
    except FirestoreError as err:  # the reason without paths, as in the check: the log is public
        lines, ok = [f"❌ {re.sub(r'[^ ]*/[^ ]*', '…', str(err))}"], False
    return "\n".join(["## Compare in", "", *lines, ""]), ok


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    text, ok = asyncio.run(run())
    print(text)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(text)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
