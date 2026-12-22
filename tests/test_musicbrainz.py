"""MusicBrainz client with a fake server: link to Deezer, pages, "busy" answers."""

from __future__ import annotations

import httpx
import pytest

from app.services.musicbrainz import MusicBrainzClient, MusicBrainzError
from tests.conftest import json_transport

URL, RECORDING = "/ws/2/url", "/ws/2/recording"


def client(routes, log=None, **extra) -> MusicBrainzClient:
    return MusicBrainzClient(transport=json_transport(routes, log), min_interval=0, retry_wait=0, **extra)


def page_of(*artists, ended=False) -> dict:
    return {"urls": [{"relations": [{"artist": {"id": a}, "ended": ended} for a in artists]}]}


async def test_artist_found_only_through_the_deezer_link():
    log = []
    async with client({URL: page_of("mb-amy", "mb-amy")}, log) as mb:
        assert await mb.artist_of_deezer(15741) == "mb-amy"
    assert "https://www.deezer.com/artist/15741" in log[0].url.params.get_list("resource")
    assert "@" not in log[0].headers["User-Agent"]  # no e-mail address


@pytest.mark.parametrize("answer", [{"urls": []}, page_of("one", "two"), page_of("old", ended=True)])
async def test_no_sure_link_no_artist(answer):
    async with client({URL: answer}) as mb:
        assert await mb.artist_of_deezer(1) is None


async def test_recordings_of_all_the_pages_without_videos():
    first = {"recording-count": 3, "recordings": [
        {"title": "Broken", "isrcs": ["X1"], "artist-credit": [{"name": "Seether"}, {"name": "Amy Lee"}]},
        {"title": "Broken", "video": True}]}
    second = {"recording-count": 3, "recordings": [{"title": "Break In"}]}
    log = []
    async with client({RECORDING: [first, second]}, log) as mb:
        found = await mb.recordings("mb-amy")
    assert [r.title for r in found] == ["Broken", "Break In"]
    assert found[0].credits == ("Seether", "Amy Lee") and found[0].isrcs == ("X1",)
    assert [r.url.params["offset"] for r in log] == ["0", "2"]


async def test_busy_waits_and_tries_again():
    busy = httpx.Response(503, headers={"Retry-After": "0"}, json={"error": "busy"})
    async with client({URL: [busy, busy, page_of("mb-amy")]}) as mb:
        assert await mb.artist_of_deezer(1) == "mb-amy"
        assert mb.calls == 3


async def test_always_busy_is_an_error():
    async with client({URL: httpx.Response(503, json={})}, retries=2) as mb:
        with pytest.raises(MusicBrainzError, match="503"):
            await mb.artist_of_deezer(1)
