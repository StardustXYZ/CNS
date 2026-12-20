"""How a run ends on GitHub: red when nobody could be told, and no user codes in the public log."""

import contextlib

import pytest

from app import controllo
from app.services.firestore import FirestoreError


@pytest.fixture
def offline(monkeypatch):
    monkeypatch.setattr(controllo, "service_account_info", lambda: {"project_id": "demo"})
    monkeypatch.setattr(controllo, "service_account_token", lambda info, scopes: "token")
    monkeypatch.setattr(controllo.FirestoreClient, "from_settings", lambda: contextlib.nullcontext())
    for name in ("FcmClient", "AuthClient", "DeezerClient", "ItunesClient"):
        monkeypatch.setattr(controllo, name, lambda *args: contextlib.nullcontext())


async def test_unread_accounts_make_the_run_fail(offline, monkeypatch):
    async def check(*args, **kwargs):
        return await real(None, None, None, None, directory=None)

    real = controllo.run_check
    monkeypatch.setattr(controllo, "run_check", check)
    report, ok = await controllo.run()
    assert not ok and controllo.ACCOUNTS_UNREAD in report


async def test_firestore_error_keeps_the_reason_but_not_the_path(offline, monkeypatch):
    async def check(*args, **kwargs):
        raise FirestoreError("Firestore ha risposto con HTTP 429: Quota exceeded for utenti/codiceSegreto/artisti/12")

    monkeypatch.setattr(controllo, "run_check", check)
    report, ok = await controllo.run()
    assert not ok and "HTTP 429: Quota exceeded" in report and "codiceSegreto" not in report
