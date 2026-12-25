"""The nightly "Compare in" run with fake Firestore and searches: what is saved, whose turn it is, limits."""

from __future__ import annotations

import asyncio
import dataclasses
from datetime import date, datetime, timedelta, timezone

import pytest

from app import giro_compare_in as giro
from app.giro_compare_in import MAX_SONGS, START_UNTIL, TURNS_PATH, artist_document, report_lines, run_search
from app.services.compare_in import CompareIn
from app.services.deezer import DeezerError, DeezerNotFound, DeezerTrack
from app.services.firestore import encode_fields
from app.services.musicbrainz import MusicBrainzError

NOW = datetime(2026, 12, 23, 2, 41, tzinfo=timezone.utc)
AMY, AVA, GAGA = "15741", "12948083", "75491"


def song(id_, title, album="Disco", album_id=1):
    return DeezerTrack(id=id_, title=title, artist_ids=(5, 15741), artist_names=("Halestorm", "Amy Lee"),
                       album_id=album_id, album=album, cover="https://cdn/c.jpg", release_date=date(2012, 4, 10),
                       link=f"https://www.deezer.com/track/{id_}")


FOUND = CompareIn(found=[song(7, "Break In (feat. Amy Lee)")], by_name=[[song(8, "777", "777", 2)]])


class Store:
    def __init__(self, *rows, turns=None, docs=None):
        self.rows = [(f"utenti/{uid}/artisti/{artist}", {"nome": "x", "lista": lista}) for uid, artist, lista in rows]
        self.docs = {**({TURNS_PATH: {"prossima": turns}} if turns else {}), **(docs or {})}
        self.reads = 0

    async def collection_group(self, collection_id):
        assert collection_id == "artisti"
        return self.rows

    async def get(self, path):
        self.reads += 1
        return self.docs.get(path)

    async def set(self, path, data):
        encode_fields(data)  # only what Firestore can hold
        self.docs[path] = data

    async def delete(self, path):
        self.docs.pop(path, None)

    @property
    def turns(self):
        return self.docs[TURNS_PATH]["prossima"]


@pytest.fixture()
def search(monkeypatch):
    """The search of an artist: ``answers`` holds the errors, ``calls`` who was searched."""
    class Search:
        answers, calls = {}, []

    async def fake(deezer, musicbrainz, artist_id):
        Search.calls.append(str(artist_id))
        answer = Search.answers.get(str(artist_id), FOUND)
        if isinstance(answer, Exception):
            raise answer
        return answer

    Search.answers, Search.calls = {}, []
    monkeypatch.setattr(giro, "compare_in", fake)
    return Search


async def test_only_songs_out_since_the_last_search_are_news(search):
    new, old = song(9, "Nuova"), song(10, "Vecchia ma trovata ora")
    new = dataclasses.replace(new, release_date=date(2026, 12, 11))
    unsure = dataclasses.replace(song(11, "Incerta"), release_date=date(2026, 12, 11))
    db = Store(("a", AMY, "controllare"))
    await run_search(db, None, None, NOW)
    assert "compare_nuove/15741" not in db.docs  # the first time nothing is news
    search.answers[AMY] = CompareIn(found=[*FOUND.found, new, old], to_confirm=[unsure])
    report = await run_search(db, None, None, NOW + timedelta(days=15))
    assert [s["titolo"] for s in db.docs["compare_nuove/15741"]["canzoni"]] == ["Nuova"] and report.new_songs == 1
    del db.docs["compare_nuove/15741"]
    await run_search(db, None, None, NOW + timedelta(days=30))
    assert "compare_nuove/15741" not in db.docs


async def test_songs_are_saved_once_for_everybody(search):
    db = Store(("a", AMY, "controllare"), ("b", AMY, "recuperando"))
    report = await run_search(db, None, None, NOW)
    assert search.calls == [AMY]
    saved = db.docs[f"compare/{AMY}"]
    assert saved["canzoni"][0] == {
        "chiave": "break in", "stato": "certa", "id": "7", "titolo": "Break In (feat. Amy Lee)",
        "artisti": ["Halestorm", "Amy Lee"], "disco": "Disco", "disco_id": "1", "data": "2012-04-10",
        "copertina": "https://cdn/c.jpg", "link": "https://www.deezer.com/track/7",
    }
    assert [s["stato"] for s in saved["canzoni"]] == ["certa", "confermare"]
    assert (report.searched, report.songs, report.to_confirm) == (1, 2, 1)
    assert not any(path.startswith("utenti/") for path in db.docs)  # nobody's own documents are touched


async def test_new_artists_first_then_the_oldest_and_not_before_two_weeks(search):
    db = Store(("a", AMY, "controllare"), ("a", AVA, "controllare"), ("a", GAGA, "controllare"), ("a", "9", "controllare"),
               turns={AMY: NOW - timedelta(days=1), AVA: NOW - timedelta(days=3), "9": NOW + timedelta(days=1)})
    await run_search(db, None, None, NOW)
    assert search.calls == [GAGA, AVA, AMY]
    assert db.turns[GAGA] == NOW + timedelta(days=14)
    assert db.turns["9"] == NOW + timedelta(days=1)


async def test_archived_artists_are_not_searched_but_keep_their_songs(search):
    db = Store(("a", AMY, "archivio"), turns={AMY: NOW - timedelta(days=1)}, docs={f"compare/{AMY}": {"canzoni": []}})
    await run_search(db, None, None, NOW)
    assert search.calls == []
    assert f"compare/{AMY}" in db.docs


@pytest.mark.parametrize("error", [DeezerError("x"), MusicBrainzError("x")])
async def test_an_error_keeps_the_old_songs_and_does_not_stop_the_others(search, error):
    search.answers[AMY] = error
    db = Store(("a", AMY, "controllare"), ("a", AVA, "controllare"), docs={f"compare/{AMY}": {"canzoni": ["vecchie"]}})
    report = await run_search(db, None, None, NOW)
    assert db.docs[f"compare/{AMY}"] == {"canzoni": ["vecchie"]}
    assert db.turns[AMY] == NOW + timedelta(days=1)
    assert f"compare/{AVA}" in db.docs
    assert (report.errors, report.searched) == (1, 1)


async def test_an_artist_deezer_does_not_have_waits_two_weeks_and_is_not_an_error(search):
    # Alone on its night it would make every run fail, day after day
    search.answers[AMY] = DeezerNotFound("no data")
    db = Store(("a", AMY, "controllare"), docs={f"compare/{AMY}": {"canzoni": ["vecchie"]}})
    report = await run_search(db, None, None, NOW)
    assert db.docs[f"compare/{AMY}"] == {"canzoni": ["vecchie"]}
    assert db.turns[AMY] == NOW + timedelta(days=14)
    assert (report.errors, report.missing) == (0, 1)


async def test_when_time_is_over_the_others_wait_for_the_next_run(search):
    times = iter([0, 0, START_UNTIL])
    db = Store(("a", AMY, "controllare"), ("a", AVA, "controllare"))
    report = await run_search(db, None, None, NOW, clock=lambda: next(times))
    assert search.calls == [AMY]
    assert report.postponed == 1
    assert AVA not in db.turns


async def test_an_artist_too_long_even_alone_does_not_block_the_next_runs(monkeypatch):
    async def endless(*_):
        await asyncio.sleep(60)

    monkeypatch.setattr(giro, "compare_in", endless)
    monkeypatch.setattr(giro, "STOP_AT", 0.01)
    db = Store(("a", AMY, "controllare"))
    report = await run_search(db, None, None, NOW)
    assert report.errors == 1
    assert db.turns[AMY] > NOW


async def test_songs_of_artists_nobody_follows_are_removed(search):
    db = Store(("a", AMY, "controllare"), turns={AMY: NOW + timedelta(days=1), AVA: NOW + timedelta(days=1)},
               docs={f"compare/{AVA}": {}, f"compare/{AMY}": {}})
    report = await run_search(db, None, None, NOW)
    assert f"compare/{AVA}" not in db.docs and f"compare/{AMY}" in db.docs
    assert AVA not in db.turns
    assert report.removed == 1


async def test_an_empty_reading_deletes_nothing(search):
    db = Store(turns={AMY: NOW}, docs={f"compare/{AMY}": {}})
    await run_search(db, None, None, NOW)
    assert f"compare/{AMY}" in db.docs


async def test_only_one_read_besides_the_artists(search):
    """The free plan has 50,000 reads a day: the turns are one document, not one for each artist."""
    db = Store(*(("a", str(i), "controllare") for i in range(1, 30)))
    await run_search(db, None, None, NOW)
    assert db.reads == 1


def test_a_song_found_twice_is_sure_and_long_lists_are_cut():
    twice, _ = artist_document(CompareIn(found=[song(1, "Broken")], by_name=[[song(2, "Broken (Live)")]]), NOW)
    assert [(s["id"], s["stato"]) for s in twice["canzoni"]] == [("1", "certa")]
    many, cut = artist_document(CompareIn(found=[song(i, f"Canzone {i}") for i in range(MAX_SONGS + 5)]), NOW)
    assert (len(many["canzoni"]), cut) == (MAX_SONGS, 5)


async def test_the_public_report_has_no_names_or_codes(search):
    db = Store(("codice-segreto", AMY, "controllare"))
    text = "\n".join(report_lines(await run_search(db, None, None, NOW)))
    for secret in ("codice-segreto", AMY, "Amy", "Break"):
        assert secret not in text
