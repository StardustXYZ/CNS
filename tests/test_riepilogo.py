"""The Friday summary: when it goes out, what it says, once for each person."""

from datetime import datetime, timedelta
from functools import partial

import pytest

from app.controllo import run_check as scheduled_check
from app.riepilogo import summary_friday, weekly_notification
from tests.conftest import VerifiedAccounts
from tests.test_controllo import AVA, AVA_OLD, FakeDeezer, FakeNtfy, FakeStore, NOW, ROME, artists, seen_from

TOLD = "utenti/vincenzo/riepiloghi/ultimo"
run_check = partial(scheduled_check, directory=VerifiedAccounts())


class Store(FakeStore):
    async def collection_group(self, collection_id):
        if collection_id == "artisti":
            return self.artists
        return [(p, d) for p, d in self.docs.items() if p.split("/")[-2] == collection_id]


def store(**settings):
    return Store(artists(("vincenzo", AVA, "Ava Max", "controllare", {})), {
        f"visti/{AVA}": seen_from(AVA, "Ava Max", AVA_OLD),
        "utenti/vincenzo": {"ntfy": "argomento", **settings},
        "utenti/vincenzo/novita/5": {"artista": "Ava Max", "titolo": "Nuova", "notificata": NOW - timedelta(days=2)},
        "utenti/amica/novita/6": {"artista": "Altra", "titolo": "Di un'altra", "notificata": NOW},
    })


@pytest.mark.parametrize("day, hour, friday", [
    (13, 8, None), (13, 9, "2026-11-13"), (13, 23, None), (14, 10, "2026-11-13"), (15, 22, "2026-11-13"), (16, 10, None), (12, 10, None),
])
def test_it_goes_out_from_friday_morning_to_sunday(day, hour, friday):
    found = summary_friday(datetime(2026, 11, day, hour, tzinfo=ROME))
    assert (found.isoformat() if found else None) == friday


def test_only_the_last_week_and_the_next_one():
    told = lambda title, days: {"artista": "A", "artista_id": "1", "titolo": title, "notificata": NOW - timedelta(days=days)}  # noqa: E731
    due = lambda title, day: {"artista": "B", "titolo": title, "data": day}  # noqa: E731
    n = weekly_notification([told("Nuova", 1), told("Vecchia", 8), {"titolo": "Senza data"}],
                            [due("Presto", "2026-11-20"), due("Lontana", "2026-12-20"), due("Di oggi", "2026-11-13"),
                             {**due("Nuova", "2026-11-13"), "artista": "A", "artista_id": "1"}, due("Ieri", "2026-11-12"), due("Senza", "")], NOW)
    assert n.title == "La settimana: 1 uscita, 2 in arrivo"  # "Nuova" is already out: told once
    assert n.message == "Oggi B: Di oggi\n20/11 B: Presto\nA: Nuova"
    assert weekly_notification([told("Vecchia", 8)], [], NOW) is None


async def test_once_a_week_and_only_to_who_wants_it():
    ntfy, off, on = FakeNtfy(), store(), store(riepilogo=True)
    await run_check(off, FakeDeezer({AVA: AVA_OLD}), NOW, ntfy)
    assert ntfy.sent == [] and TOLD not in off.docs
    for hours in (0, 3, 24):
        await run_check(on, FakeDeezer({AVA: AVA_OLD}), NOW + timedelta(hours=hours), ntfy)
    assert [(t, n.title, n.message) for t, n in ntfy.sent] == [("argomento", "La settimana: 1 uscita", "Ava Max: Nuova")]


async def test_one_persons_error_does_not_block_the_others():
    db = store(riepilogo=True)
    db.artists = artists(("amica", AVA, "Ava Max", "controllare", {}), ("vincenzo", AVA, "Ava Max", "controllare", {}))
    db.docs["utenti/amica"] = {"ntfy": "rotto", "riepilogo": True}

    class Broken(FakeNtfy):
        def __call__(self, topic):
            if topic == "rotto":
                raise ValueError("sender rotto")
            return super().__call__(topic)

    ntfy = Broken()
    await run_check(db, FakeDeezer({AVA: AVA_OLD}), NOW, ntfy)
    assert [t for t, _ in ntfy.sent] == ["argomento"]
    assert db.docs[TOLD] == {"venerdi": "2026-11-13"} and "utenti/amica/riepiloghi/ultimo" not in db.docs


async def test_a_failed_summary_is_tried_again():
    db = store(riepilogo=True)
    await run_check(db, FakeDeezer({AVA: AVA_OLD}), NOW, FakeNtfy(fail=True))
    assert TOLD not in db.docs
    ntfy = FakeNtfy()
    lines = await run_check(db, FakeDeezer({AVA: AVA_OLD}), NOW + timedelta(hours=3), ntfy)
    assert len(ntfy.sent) == 1 and "| Riepiloghi del venerdì | 1 |" in lines
