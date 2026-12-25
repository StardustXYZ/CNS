"""New songs on other people's records: who is told, once, and what waits in the queue."""

from datetime import timedelta

import pytest

from app.controllo import MAX_ATTEMPTS
from tests.test_controllo import AVA, AVA_OLD, FakeDeezer, FakeNtfy, NOW, artists, seen_from
from tests.test_riepilogo import Store, run_check

QUEUE = f"compare_nuove/{AVA}"
SONG = {"chiave": "insieme", "stato": "certa", "id": "77", "titolo": "Insieme", "artisti": ["Kygo", "Ava Max"], "disco": "Golden",
        "data": "2026-11-06", "copertina": "https://cdn/c.jpg", "link": "https://www.deezer.com/track/77"}


class Queue(Store):
    async def delete(self, path):
        self.docs.pop(path, None)


def store(lista="controllare", artist=None, songs=(SONG,), **settings):
    return Queue(artists(("vincenzo", AVA, "Ava Max", lista, artist or {})), {
        f"visti/{AVA}": seen_from(AVA, "Ava Max", AVA_OLD),
        "utenti/vincenzo": {"ntfy": "argomento", "dischi_altri": True, **settings},
        QUEUE: {"canzoni": list(songs), "trovate": NOW},
    })


async def check(db, ntfy, hours=0):
    return await run_check(db, FakeDeezer({AVA: AVA_OLD}), NOW + timedelta(hours=hours), ntfy)


async def test_told_once_with_whose_record_it_is():
    db, ntfy = store(), FakeNtfy()
    lines = await check(db, ntfy)
    [(topic, n)] = ntfy.sent
    assert (topic, n.title, n.message) == ("argomento", "Sul disco di altri: Ava Max", "Insieme\nKygo · Golden\nUscita il 06/11/2026")
    saved = db.docs["utenti/vincenzo/novita/brano-77"]
    assert (saved["titolo"], saved["tipo"], saved["artista_id"]) == ("Insieme", "featuring", AVA)
    assert QUEUE not in db.docs
    assert "| Canzoni su dischi di altri da avvisare | 1 |" in lines and not any("Insieme" in x for x in lines)
    await check(db, ntfy, 3)
    assert len(ntfy.sent) == 1


@pytest.mark.parametrize("db", [
    store(dischi_altri=False), store(dischi_altri=None), store(lista="recuperando"), store(artist={"tipi_avviso": ["album"]}),
    store(artist={"compare": {"insieme": {"s": "n", "t": 1}}}), store(songs=[{"chiave": "x"}]),
], ids=["spento", "mai scelto", "recuperando", "featuring spenti", "già scelta", "rovinata"])
async def test_who_does_not_want_it_is_not_told_and_the_queue_empties(db):
    ntfy = FakeNtfy()
    await check(db, ntfy)
    assert ntfy.sent == [] and QUEUE not in db.docs
    assert not any("/novita/" in p for p in db.docs)


async def test_a_failed_notification_stays_in_the_queue_for_a_few_runs():
    db = store()
    await check(db, FakeNtfy(fail=True))
    assert QUEUE in db.docs
    ntfy = FakeNtfy()
    await check(db, ntfy, 3)
    assert len(ntfy.sent) == 1 and QUEUE not in db.docs
    db = store()
    for run in range(MAX_ATTEMPTS):
        await check(db, FakeNtfy(fail=True), 3 * run)
    assert QUEUE not in db.docs
