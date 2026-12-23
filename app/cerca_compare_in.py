"""Looks for the "Compare in" songs of some artists and writes them in a file to read.

The names go only in the file: the screen (public log, when it runs on GitHub) gets counts.
Nothing is written on Firebase.

Usage:
    python -m app.cerca_compare_in --file elenco.json 15741 171625
Exit code 1 if an artist could not be read.
"""

from __future__ import annotations

import argparse
import asyncio
import json
from pathlib import Path
import time

from app.services.compare_in import CompareIn, compare_in
from app.services.deezer import DeezerClient, DeezerError, DeezerTrack
from app.services.musicbrainz import MusicBrainzClient, MusicBrainzError


def track_data(track: DeezerTrack) -> dict:
    return {
        "id": track.id, "titolo": track.title, "artisti": list(track.artist_names), "disco": track.album,
        "data": track.release_date.isoformat() if track.release_date else None, "link": track.link,
    }


def report(result: CompareIn, seconds: float) -> dict:
    return {
        "collegato": result.linked,
        "gia_in_cns": result.own,
        "trovate": [track_data(t) for t in result.found],
        "da_confermare": [track_data(t) for t in result.to_confirm],
        "da_confermare_per_disco": [[track_data(t) for t in record] for record in result.by_name],
        "non_su_deezer": [{"titolo": r.title, "artisti": list(r.credits)} for r in result.missing],
        "secondi": round(seconds),
    }


async def search(deezer, musicbrainz, ids: list[int], file: Path) -> bool:
    """One artist at a time; the file is saved after each, so an error does not lose the others."""
    reports: dict[str, dict] = {}
    all_ok = True
    for number, artist_id in enumerate(ids, 1):
        start = time.perf_counter()
        try:
            result = await compare_in(deezer, musicbrainz, artist_id)
        except (DeezerError, MusicBrainzError) as err:
            all_ok = False
            reports[str(artist_id)] = {"errore": str(err)}
            print(f"Artista {number}: errore ({err})", flush=True)
        else:
            seconds = time.perf_counter() - start
            reports[str(artist_id)] = report(result, seconds)
            linked = "" if result.linked else ", non collegato a MusicBrainz"
            print(f"Artista {number}: {len(result.found)} trovate, {len(result.to_confirm)} da confermare, "
                  f"{sum(map(len, result.by_name))} cercando il nome ({len(result.by_name)} dischi), "
                  f"{len(result.missing)} non su Deezer, {seconds:.0f} secondi{linked}", flush=True)
        file.write_text(json.dumps(reports, ensure_ascii=False, indent=1), encoding="utf-8")
    return all_ok


async def run(ids: list[int], file: Path) -> bool:
    async with DeezerClient(retry_network=True) as deezer, MusicBrainzClient() as musicbrainz:
        return await search(deezer, musicbrainz, ids, file)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("artisti", type=int, nargs="+", help="ID degli artisti su Deezer")
    parser.add_argument("--file", type=Path, required=True, help="dove scrivere l'elenco (JSON)")
    args = parser.parse_args()
    raise SystemExit(0 if asyncio.run(run(args.artisti, args.file)) else 1)


if __name__ == "__main__":
    main()
