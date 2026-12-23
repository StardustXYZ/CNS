""""Compare in": the songs of an artist on other people's records (Fase 12, giri 2 e 3).

Deezer lists only the artist's own discography. Here the titles come from MusicBrainz and are
looked for on Deezer, first with the ISRC (the code of that very recording), then with title
and main artist. A song enters by itself only if on Deezer it has the same title and the
artist's own ID. The same name with another ID is probably a namesake: to be confirmed.

Then the artist's name is searched on Deezer: what only this search finds has the right ID but
no second source (Deezer sometimes puts a namesake's songs under the same ID), so it is to be
confirmed too, record by record. Songs under another ID are not even proposed here: they would
be the whole discography of every namesake.
"""

from __future__ import annotations

from dataclasses import dataclass, field
import re

from app.services.deezer import DeezerNotFound, DeezerTrack
from app.services.discografia import base_title, normalize
from app.services.musicbrainz import Recording

# Other marks of a version, only for songs: the discography (three programs, same rules) does not
# need them. Without them "Chandelier (Cutmore Radio Edit)" would pass for a song CNS does not have
_SONG_MARKS = re.compile(r"\s*[(\[][^()\[\]]*\b(edit|dub|rmx|rework|chill|originals?|session|reprise)\b[^()\[\]]*[)\]]\s*$",
                         re.IGNORECASE)
_GUESTS = re.compile(r"\s*[(\[]\s*(?:feat|ft|featuring|with)\b[^()\[\]]*[)\]]", re.IGNORECASE)
MAX_ISRCS = 5  # codes tried for each song
MAX_TRACKS = 5  # search results opened for each song


@dataclass
class CompareIn:
    """What was found for one artist."""

    linked: bool = True  # False: MusicBrainz does not know this Deezer page
    own: int = 0  # different songs in the artist's own discography
    found: list[DeezerTrack] = field(default_factory=list)
    to_confirm: list[DeezerTrack] = field(default_factory=list)
    by_name: list[list[DeezerTrack]] = field(default_factory=list)  # to confirm, one list for each record
    missing: list[Recording] = field(default_factory=list)  # on MusicBrainz, not on Deezer


def song_key(title: str) -> str:
    """The same for all the versions of a song: "Broken (live)" and "Broken" are one."""
    shorter = title
    while True:
        cut = _SONG_MARKS.sub("", base_title(shorter))
        if not cut or cut == shorter:
            return normalize(shorter)
        shorter = cut


def is_plain(title: str) -> bool:
    """True for the song itself, False for a remix, a live… (the guests do not matter)."""
    return normalize(_GUESTS.sub("", title)) == song_key(title)


def group_songs(recordings: list[Recording]) -> dict[str, list[Recording]]:
    """The recordings of each song. Titles made only of symbols have no key and are left out."""
    songs: dict[str, list[Recording]] = {}
    for recording in recordings:
        if key := song_key(recording.title):
            songs.setdefault(key, []).append(recording)
    return songs


async def own_songs(deezer, artist_id: int) -> set[str]:
    """The songs already in CNS: those in the artist's releases where the artist really plays.

    Compilations of several artists hold other people's songs too: those do not count.
    """
    keys: set[str] = set()
    for release in await deezer.artist_releases(artist_id):
        try:
            tracks = await deezer.release_tracks(release.id)
        except DeezerNotFound:  # taken away in the meantime
            continue
        various = release.record_type == "compile"
        keys |= {song_key(t.title) for t in tracks if not various or artist_id in t.artist_ids}
    return keys


async def find_song(deezer, artist_id: int, artist_name: str, key: str,
                    recordings: list[Recording]) -> tuple[DeezerTrack | None, bool]:
    """The song on Deezer and whether it is surely the artist's (False: a namesake)."""
    tried: set[int] = set()
    sure: list[DeezerTrack] = []
    doubtful: list[DeezerTrack] = []

    def sort_out(track: DeezerTrack) -> None:
        if track.id in tried:
            return
        tried.add(track.id)
        if song_key(track.title) != key:
            return
        if artist_id in track.artist_ids:
            sure.append(track)
        elif normalize(artist_name) in {normalize(name) for name in track.artist_names}:
            doubtful.append(track)

    recordings = sorted(recordings, key=lambda r: not is_plain(r.title))  # the original first
    isrcs = list(dict.fromkeys(code for r in recordings for code in r.isrcs))
    for code in isrcs[:MAX_ISRCS]:
        try:
            sort_out(await deezer.track_by_isrc(code))
        except DeezerNotFound:
            continue
    if not any(is_plain(t.title) for t in sure):  # nothing, or only a remix: the original may be there
        mains = list(dict.fromkeys(r.credits[0] for r in recordings if r.credits))[:2]
        title = base_title(recordings[0].title)
        for query in dict.fromkeys([*(f"{title} {main}" for main in mains), f"{title} {artist_name}"]):
            hits = [t for t in await deezer.search_tracks(query) if song_key(t.title) == key]
            for hit in [t for t in hits if t.id not in tried][:MAX_TRACKS]:
                try:  # the search gives only the main artist: the others are in the track
                    sort_out(await deezer.get_track(hit.id))
                except DeezerNotFound:
                    continue
            if any(is_plain(t.title) for t in sure):
                break
    best = sure or doubtful
    if not best:
        return None, False
    return best_track(best), bool(sure)


def best_track(tracks: list[DeezerTrack]) -> DeezerTrack:
    # The original before remixes and lives, then the oldest: usually the record where the song first came out, not a later collection
    return min(tracks, key=lambda t: (not is_plain(t.title), t.release_date is None, str(t.release_date)))


async def search_by_name(deezer, artist_id: int, artist_name: str, known: set[str]) -> list[list[DeezerTrack]]:
    """The songs with the artist's ID found searching the name, except the ``known`` ones, by record."""
    songs: dict[str, list[DeezerTrack]] = {}
    opened: set[int] = set()

    async def check(hit: DeezerTrack) -> None:
        """The search gives only the main artist: the track is opened to see the others."""
        key = song_key(hit.title)
        if not key or key in known or hit.id in opened:
            return
        opened.add(hit.id)
        try:
            track = await deezer.get_track(hit.id)
        except DeezerNotFound:
            return
        if artist_id in track.artist_ids:
            songs.setdefault(key, []).append(track)

    for query in (artist_name, f"feat. {artist_name}"):
        for hit in await deezer.search_all_tracks(query):
            await check(hit)
    # The search stops at 300 results: the other songs of the artist on the same records
    for album in dict.fromkeys(t.album_id for tracks in list(songs.values()) for t in tracks if t.album_id):
        try:
            tracks = await deezer.release_tracks(album)
        except DeezerNotFound:
            continue
        for track in tracks:
            if artist_id in track.artist_ids:
                await check(track)

    records: dict[object, list[DeezerTrack]] = {}
    for tracks in songs.values():
        track = best_track(tracks)
        records.setdefault(track.album_id or track.album, []).append(track)
    return list(records.values())


async def compare_in(deezer, musicbrainz, artist_id: int) -> CompareIn:
    """All the songs of the artist that are not in the artist's own discography."""
    mb_artist = await musicbrainz.artist_of_deezer(artist_id)
    name = (await deezer.get_artist(artist_id)).name
    own = await own_songs(deezer, artist_id)
    result = CompareIn(linked=mb_artist is not None, own=len(own))
    listed = await musicbrainz.recordings(mb_artist) if mb_artist else []
    known = set(own)
    for key, recordings in group_songs(listed).items():
        if key in own:
            continue
        track, sure = await find_song(deezer, artist_id, name, key, recordings)
        if track is None:
            result.missing.append(recordings[0])
        elif sure:
            result.found.append(track)
            known.add(key)
        else:
            result.to_confirm.append(track)
    result.by_name = await search_by_name(deezer, artist_id, name, known)
    return result
