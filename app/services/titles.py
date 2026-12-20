"""Name and title normalization, so the same name matches across spellings (from CNV)."""

from __future__ import annotations

from app.services.discografia import normalize


def normalize_title(raw: str) -> str:
    """Use the same spelling for artist searches, guest names and release keys."""
    return normalize(raw)
