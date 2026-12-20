"""Build the CNS site for GitHub Pages: the files in web/ with this build's version.

The service worker caches the app under a name with the build time, so a new build makes
the phones download the new files (as in CNV's export_static).

Usage:
    python -m app.build_site --out site
"""

from __future__ import annotations

import argparse
from datetime import datetime
from hashlib import sha256
import json
from pathlib import Path
import shutil
from zoneinfo import ZoneInfo

from app.config import ROOT_DIR, settings

WEB_DIR = ROOT_DIR / "web"
PLACEHOLDER = "__BUILD__"
MARKER = ".cns-site.json"
VERSIONED = ("sw.js", "app.js")  # files that carry the build version


def _manifest(folder: Path) -> dict[str, str]:
    """Record only generated files. Refuse links, including Windows directory junctions."""
    files = {}
    for entry in folder.rglob("*"):
        if entry.is_symlink() or entry.resolve() != entry:
            raise ValueError("Collegamento nella cartella di destinazione")
        if entry != folder / MARKER:
            files[entry.relative_to(folder).as_posix()] = "" if entry.is_dir() else sha256(entry.read_bytes()).hexdigest()
    return files


def build_site(out_dir: Path, build: str, web_dir: Path = WEB_DIR) -> None:
    """Copy the web app into ``out_dir`` and stamp it with ``build``."""
    source = web_dir.resolve(strict=True)
    target = out_dir.resolve()
    if (out_dir.is_symlink() or target == source or target in source.parents or source in target.parents
            or target == ROOT_DIR.resolve() or target in ROOT_DIR.resolve().parents
            or getattr(out_dir, "is_junction", lambda: False)()):
        raise ValueError("Destinazione non sicura per il sito")
    out_dir = target
    marker = out_dir / MARKER
    if out_dir.exists():
        if not marker.is_file() or marker.is_symlink():
            raise ValueError("La destinazione non è un sito generato da CNS")
        saved = json.loads(marker.read_text(encoding="utf-8"))
        if not isinstance(saved, dict) or not all(name in saved for name in VERSIONED) or saved != _manifest(out_dir):
            raise ValueError("La cartella del sito è stata modificata")
        shutil.rmtree(out_dir)
    shutil.copytree(web_dir, out_dir, ignore=shutil.ignore_patterns("test"))  # the JS tests stay out of the site
    for name in VERSIONED:
        path = out_dir / name
        text = path.read_text(encoding="utf-8")
        if PLACEHOLDER not in text:
            raise ValueError(f"{name} non contiene {PLACEHOLDER}: la versione non verrebbe aggiornata")
        path.write_text(text.replace(PLACEHOLDER, build), encoding="utf-8")
    marker.write_text(json.dumps(_manifest(out_dir), sort_keys=True), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Costruisce il sito di CNS per GitHub Pages")
    parser.add_argument("--out", default="site", help="cartella di destinazione (default: site)")
    out_dir = Path(parser.parse_args().out)
    build = datetime.now(ZoneInfo(settings.TIMEZONE)).isoformat(timespec="minutes")
    build_site(out_dir, build)
    print(f"Sito di CNS in {out_dir} (versione {build})")


if __name__ == "__main__":
    main()
