"""MusicBrainz integration: every recording an artist is credited on, also on other people's records.

The artist is found only through the link to the Deezer page kept by MusicBrainz, never by
name: a search for "NARDI" would give Mauro Nardi. No key and no login. The rules of the
service: at most one call per second and a recognisable application name (no personal data
in it). When it is busy it answers 503 and says how many seconds to wait.
"""

from __future__ import annotations

import asyncio
from dataclasses import dataclass

import httpx

MUSICBRAINZ_API_URL = "https://musicbrainz.org/ws/2"
USER_AGENT = "CNS/1.1"
PAGE_SIZE = 100
MAX_PAGES = 100  # 10000 recordings: a safety stop
MIN_INTERVAL = 1.1  # seconds between calls: the limit is one per second


class MusicBrainzError(Exception):
    """MusicBrainz did not give the data (the message is in Italian)."""


@dataclass(frozen=True)
class Recording:
    """One recording: the same song has many (live, remix, radio edit…)."""

    title: str
    isrcs: tuple[str, ...] = ()
    credits: tuple[str, ...] = ()  # the artists, the main one first
    video: bool = False

    @classmethod
    def from_api(cls, hit: dict) -> Recording:
        return cls(
            title=hit.get("title") or "",
            isrcs=tuple(hit.get("isrcs") or ()),
            credits=tuple(c.get("name") or "" for c in hit.get("artist-credit") or ()),
            video=bool(hit.get("video")),
        )


class MusicBrainzClient:
    """Async MusicBrainz client. Use as ``async with MusicBrainzClient() as mb: ...``."""

    def __init__(
        self,
        timeout: float = 20.0,
        transport: httpx.AsyncBaseTransport | None = None,
        min_interval: float = MIN_INTERVAL,
        retry_wait: float = 2.0,
        retries: int = 10,
    ) -> None:
        self._client = httpx.AsyncClient(
            base_url=MUSICBRAINZ_API_URL,
            timeout=timeout,
            transport=transport,
            headers={"Accept": "application/json", "User-Agent": USER_AGENT},
        )
        self.min_interval = min_interval
        self.retry_wait = retry_wait
        self.retries = retries
        self.calls = 0
        self._last_call = 0.0

    async def __aenter__(self) -> MusicBrainzClient:
        return self

    async def __aexit__(self, *exc) -> None:
        await self._client.aclose()

    async def _get(self, url: str, params: dict) -> dict:
        failure = ""
        for attempt in range(self.retries + 1):
            loop = asyncio.get_running_loop()
            await asyncio.sleep(max(0.0, self._last_call + self.min_interval - loop.time()))
            self._last_call = loop.time()
            self.calls += 1
            asked = 0.0  # seconds MusicBrainz asks to wait
            try:
                resp = await self._client.get(url, params={**params, "fmt": "json"})
            except httpx.HTTPError as err:
                failure = f"MusicBrainz non risponde ({type(err).__name__})"
            else:
                if resp.status_code < 400:
                    try:
                        return resp.json()
                    except ValueError:
                        raise MusicBrainzError("risposta non leggibile di MusicBrainz") from None
                failure = f"MusicBrainz ha risposto con HTTP {resp.status_code}"
                if resp.status_code != 429 and resp.status_code < 500:
                    raise MusicBrainzError(failure)
                header = resp.headers.get("Retry-After", "")
                asked = float(header) if header.isdigit() else 0.0
            if attempt < self.retries:
                # A little longer at every failure, never less than asked, at most a minute
                await asyncio.sleep(min(60.0, max(asked, self.retry_wait * attempt)))
        raise MusicBrainzError(failure)

    async def artist_of_deezer(self, deezer_id: int) -> str | None:
        """The MusicBrainz code of the artist linked to this Deezer page, None without a sure link."""
        pages = [f"{host}/artist/{deezer_id}" for host in ("https://www.deezer.com", "https://deezer.com")]
        data = await self._get("/url", {"resource": pages, "inc": "artist-rels"})
        found = {
            rel["artist"]["id"]
            for url in data.get("urls", [])
            for rel in url.get("relations", [])
            if rel.get("artist") and not rel.get("ended")
        }
        return found.pop() if len(found) == 1 else None

    async def recordings(self, artist: str) -> list[Recording]:
        """All the recordings the artist is credited on, videos left out."""
        found: list[Recording] = []
        offset = 0
        for _ in range(MAX_PAGES):
            data = await self._get("/recording", {
                "artist": artist, "limit": PAGE_SIZE, "offset": offset, "inc": "artist-credits+isrcs"})
            page = data.get("recordings", [])
            found += [Recording.from_api(hit) for hit in page]
            offset += len(page)
            if not page or offset >= data.get("recording-count", 0):
                break
        return [r for r in found if not r.video and r.title]
