"""The Friday summary: the releases of the week and the announced ones of the next seven days,
in one notification for the people who turned it on (``utenti/<code>``: ``riepilogo: true``).

GitHub starts the runs late or skips them, so it goes out at the first run from Friday at 9
to Sunday evening, once: ``utenti/<code>/riepiloghi/ultimo`` keeps the Friday already told (the
daily cleaning takes it away with the account).
"""

from __future__ import annotations

from datetime import date, datetime, timedelta

from app.anteprime import announcement_key
from app.services.ntfy import is_quiet, list_notification

WEEKLY_COLLECTION = "riepiloghi"
FROM_HOUR = 9
WEEK = timedelta(days=7)


def summary_friday(now: datetime) -> date | None:
    """The Friday whose summary can go out now, or None."""
    days = (now.weekday() - 4) % 7  # since Friday
    if days > 2 or (days == 0 and now.hour < FROM_HOUR) or is_quiet(now):
        return None
    return now.date() - timedelta(days=days)


def weekly_notification(novita: list[dict], coming: list[dict], now: datetime):
    """One notification, or None in a week with nothing. ``novita`` and ``coming`` are the
    person's documents: the releases told in the last seven days and the ones about to come out."""
    out = sorted((n for n in novita if isinstance(n.get("notificata"), datetime) and now - n["notificata"] < WEEK),
                 key=lambda n: n["notificata"], reverse=True)
    first, last = now.date().isoformat(), (now.date() + WEEK).isoformat()
    # Friday is the day records come out: one of today that Deezer does not have yet is still "in arrivo"
    same = lambda d: announcement_key(str(d.get("artista_id", "")), d.get("titolo", ""), d.get("tipo", ""))  # noqa: E731
    told = {same(n) for n in out}
    soon = sorted((a for a in coming if first <= str(a.get("data") or "") <= last and same(a) not in told),
                  key=lambda a: a["data"])
    if not out and not soon:
        return None
    parts = []
    if out:
        parts.append("1 uscita" if len(out) == 1 else f"{len(out)} uscite")
    if soon:
        parts.append(f"{len(soon)} in arrivo")
    day = lambda a: "Oggi" if a["data"] == first else f"{a['data'][8:10]}/{a['data'][5:7]}"  # noqa: E731
    lines = [f"{day(a)} {a.get('artista', '')}: {a.get('titolo', '')}" for a in soon]
    lines += [f"{n.get('artista', '')}: {n.get('titolo', '')}" for n in out]
    return list_notification("La settimana: " + ", ".join(parts), lines, now)
