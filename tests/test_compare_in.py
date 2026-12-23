"""The search of the songs on other people's records, with fake Deezer and MusicBrainz."""

from __future__ import annotations

from dataclasses import replace
from datetime import date
import json

import pytest

from app.cerca_compare_in import search
from app.services.compare_in import compare_in, is_plain, song_key
from app.services.deezer import DeezerArtist, DeezerError, DeezerNotFound, DeezerRelease, DeezerTrack
from app.services.musicbrainz import Recording

AMY, NAMESAKE, SEETHER = 15741, 999, 1189


def track(id_, title, *artists, day=None, album="Disco") -> DeezerTrack:
    return DeezerTrack(id=id_, title=title, artist_ids=tuple(i for i, _ in artists),
                       artist_names=tuple(n for _, n in artists), album=album, release_date=day)


class FakeDeezer:
    def __init__(self, own=(), tracks=(), isrcs=None, own_type="album", by_name=(), records=None):
        self.own, self.tracks, self.isrcs = own, {t.id: t for t in tracks}, isrcs or {}
        self.by_name, self.records = by_name, records or {}
        self.own_type, self.searches = own_type, []

    async def get_artist(self, artist_id):
        return DeezerArtist(id=artist_id, name="Amy Lee")

    async def artist_releases(self, artist_id):
        return [DeezerRelease(id=1, title="Mio", record_type=self.own_type)]

    async def release_tracks(self, release_id):
        return list(self.own) if release_id == 1 else [self.tracks[i] for i in self.records.get(release_id, ())]

    async def get_track(self, track_id):
        return self.tracks[track_id]

    async def track_by_isrc(self, isrc):
        if isrc not in self.isrcs:
            raise DeezerNotFound("no data")
        return self.tracks[self.isrcs[isrc]]

    async def search_tracks(self, query, limit=25):
        """Like the real one: only the main artist."""
        self.searches.append(query)
        return [track(t.id, t.title, (t.artist_ids[0], t.artist_names[0])) for t in self.tracks.values()]

    async def search_all_tracks(self, query):
        """Only the main artist, as in the real search."""
        return [track(t.id, t.title, (t.artist_ids[0], t.artist_names[0]))
                for t in self.tracks.values() if t.id in self.by_name]


class FakeMusicBrainz:
    def __init__(self, *recordings, artist="mb-amy"):
        self.list, self.artist = list(recordings), artist

    async def artist_of_deezer(self, deezer_id):
        return self.artist

    async def recordings(self, artist):
        return self.list


async def look(deezer, *recordings):
    return await compare_in(deezer, FakeMusicBrainz(*recordings), AMY)


async def test_found_with_the_isrc_without_searching():
    deezer = FakeDeezer(tracks=[track(7, "Break In (feat. Amy Lee)", (5, "Halestorm"), (AMY, "Amy Lee"))],
                        isrcs={"X1": 7})
    result = await look(deezer, Recording("Break In", ("X0", "X1"), ("Halestorm", "Amy Lee")))
    assert [t.id for t in result.found] == [7]
    assert deezer.searches == []


async def test_found_by_title_checking_all_the_artists_and_taking_the_oldest():
    both = ((SEETHER, "Seether"), (AMY, "Amy Lee"))
    deezer = FakeDeezer(tracks=[
        track(1, "Broken", *both, day=date(2013, 1, 1), album="Raccolta"),
        track(2, "Broken", *both, day=date(2004, 6, 1), album="Disclaimer II"),
        track(3, "Broken", (SEETHER, "Seether"), day=date(2002, 1, 1)),
        track(4, "Broken Heart", *both, day=date(2001, 1, 1)),  # it only starts the same
    ])
    result = await look(deezer, Recording("Broken (live)", (), ("Seether", "Amy Lee")))
    assert [t.album for t in result.found] == ["Disclaimer II"]
    assert deezer.searches[0] == "Broken Seether"


async def test_namesake_is_to_confirm_and_nobody_is_missing():
    deezer = FakeDeezer(tracks=[track(1, "Uno", (NAMESAKE, "Amy Lee")), track(2, "Due", (SEETHER, "Seether"))])
    result = await look(deezer, Recording("Uno", (), ("Amy Lee",)), Recording("Due", (), ("Amy Lee",)))
    assert result.found == []
    assert [t.id for t in result.to_confirm] == [1]
    assert [r.title for r in result.missing] == ["Due"]


async def test_songs_already_in_the_discography_are_left_out():
    deezer = FakeDeezer(own=[track(1, "Speak to Me", (AMY, "Amy Lee"))])
    result = await look(deezer, Recording("Speak to Me (acoustic)", (), ("Amy Lee",)))
    assert (result.found, result.missing, result.own) == ([], [], 1)


async def test_same_title_of_others_in_a_collection_does_not_count_as_already_there():
    deezer = FakeDeezer(own=[track(1, "Broken", (3, "Altri"))], own_type="compile",
                        tracks=[track(2, "Broken", (SEETHER, "Seether"), (AMY, "Amy Lee"))])
    result = await look(deezer, Recording("Broken", (), ("Seether", "Amy Lee")))
    assert [t.id for t in result.found] == [2]


def on_record(id_, title, record, *artists) -> DeezerTrack:
    return replace(track(id_, title, *artists, album=f"Disco {record}"), album_id=record)


async def test_without_the_link_only_the_search_by_name():
    deezer = FakeDeezer(tracks=[on_record(5, "Uno", 50, (AMY, "Amy Lee"))], by_name=[5])
    result = await compare_in(deezer, FakeMusicBrainz(Recording("Due"), artist=None), AMY)
    assert result.linked is False and result.found == [] and deezer.searches == []
    assert [[t.id for t in record] for record in result.by_name] == [[5]]


async def test_search_by_name_looks_at_the_guests_and_leaves_namesakes_out():
    deezer = FakeDeezer(by_name=[1, 2, 3], tracks=[
        on_record(1, "777", 10, (3, "ZIS"), (AMY, "Amy Lee")),
        on_record(2, "Altra", 20, (NAMESAKE, "Amy Lee")),
        on_record(3, "Amy Lee", 30, (3, "ZIS"))])
    result = await look(deezer)
    assert [[t.title for t in record] for record in result.by_name] == [["777"]]
    assert result.found == result.to_confirm == []


async def test_the_other_songs_of_a_record_come_with_it():
    amy = (AMY, "Amy Lee")
    deezer = FakeDeezer(by_name=[1], records={10: [1, 2, 3]}, tracks=[
        on_record(1, "Blind", 10, amy), on_record(2, "Blind, Pt. 2", 10, amy),
        on_record(3, "Di altri", 10, (3, "ZIS"))])
    assert [[t.id for t in record] for record in (await look(deezer)).by_name] == [[1, 2]]


async def test_search_by_name_skips_what_is_known():
    both = ((SEETHER, "Seether"), (AMY, "Amy Lee"))
    deezer = FakeDeezer(own=[track(9, "Speak to Me", (AMY, "Amy Lee"))], by_name=[1, 2],
                        tracks=[on_record(1, "Broken", 10, *both),
                                on_record(2, "Speak to Me (Live)", 20, (AMY, "Amy Lee"))])
    result = await look(deezer, Recording("Broken", (), ("Seether", "Amy Lee")))
    assert [t.id for t in result.found] == [1] and result.by_name == []


async def test_the_original_wins_over_an_older_remix_found_with_the_isrc():
    both = ((5, "David Guetta"), (AMY, "Amy Lee"))
    deezer = FakeDeezer(isrcs={"X1": 1}, tracks=[
        track(1, "Titanium (Alesso Remix)", *both, day=date(2010, 1, 1)),
        track(2, "Titanium (feat. Amy Lee)", *both, day=date(2011, 12, 9))])
    result = await look(deezer, Recording("Titanium (Alesso remix)", ("X1",), ("David Guetta", "Amy Lee")))
    assert [t.id for t in result.found] == [2]


async def test_only_a_remix_is_better_than_nothing():
    deezer = FakeDeezer(isrcs={"X1": 1}, tracks=[track(1, "Uno (Night Remix)", (AMY, "Amy Lee"))])
    assert [t.id for t in (await look(deezer, Recording("Uno", ("X1",), ("Amy Lee",)))).found] == [1]


@pytest.mark.parametrize("title", [
    "Chandelier (Cutmore Radio Edit)", "Chandelier (MK D-troit Dub)", "Chandelier (Rhapsody Originals)",
    "Chandelier (Edit) [feat. X]", "Chandelier (Live)", "Chandelier (Original)"])
def test_versions_of_the_same_song(title):
    assert song_key(title) == "chandelier" and not is_plain(title)


def test_the_guests_do_not_make_a_version():
    assert is_plain("Titanium (feat. Sia)") and is_plain("With or Without You") and is_plain("Baby (One More Time)")


def test_song_key():
    assert song_key("(Edit)") == "edit"  # never empty
    assert song_key("Broken (feat. Amy Lee) [Live]") == song_key("BROKEN")
    assert song_key("Broken") != song_key("Broken Heart")


async def test_file_has_the_songs_and_the_log_only_counts(tmp_path, capsys):
    deezer = FakeDeezer(tracks=[track(2, "Broken", (SEETHER, "Seether"), (AMY, "Amy Lee"), day=date(2004, 6, 1))])
    file = tmp_path / "elenco.json"
    assert await search(deezer, FakeMusicBrainz(Recording("Broken", (), ("Seether",))), [AMY], file)
    assert json.loads(file.read_text(encoding="utf-8"))[str(AMY)]["trovate"][0]["data"] == "2004-06-01"
    log = capsys.readouterr().out
    assert "1 trovate" in log and "Broken" not in log and "Amy" not in log and str(AMY) not in log


async def test_an_error_does_not_stop_the_others(tmp_path):
    class Down(FakeDeezer):
        async def get_artist(self, artist_id):
            if artist_id == 1:
                raise DeezerError("giù")
            return await super().get_artist(artist_id)

    file = tmp_path / "elenco.json"
    assert await search(Down(), FakeMusicBrainz(), [1, AMY], file) is False
    saved = json.loads(file.read_text(encoding="utf-8"))
    assert saved["1"] == {"errore": "giù"} and saved[str(AMY)]["trovate"] == []
