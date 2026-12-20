"""The list of accounts of Firebase Authentication (accounts:lookup), without the network."""

import asyncio
import json

import httpx
import pytest

from app.services.accounts import LOOKUP_BATCH, AccountsError, AuthClient


def run(coro):
    return asyncio.run(coro)


def test_it_asks_in_batches_and_returns_only_the_accounts_that_exist():
    asked = []

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.url.path == "/v1/projects/demo-cns/accounts:lookup"
        assert request.headers["Authorization"] == "Bearer tok"
        uids = json.loads(request.content)["localId"]
        asked.append(len(uids))
        users = [{"localId": u, "emailVerified": u != "u1"} for u in uids if u != "u0"]  # u0 is gone
        return httpx.Response(200, json={"users": users} if users else {})

    async def go():
        async with AuthClient("demo-cns", "tok", transport=httpx.MockTransport(handler)) as auth:
            return await auth.lookup([f"u{i}" for i in range(LOOKUP_BATCH + 5)])

    found = run(go())
    assert asked == [LOOKUP_BATCH, 5]
    assert "u0" not in found
    assert found["u1"] is False and found["u2"] is True
    assert len(found) == LOOKUP_BATCH + 4


def test_an_error_of_firebase_is_an_accounts_error():
    async def go():
        transport = httpx.MockTransport(lambda request: httpx.Response(403, json={"error": {"message": "no"}}))
        async with AuthClient("demo-cns", "tok", transport=transport) as auth:
            await auth.lookup(["u1"])

    with pytest.raises(AccountsError, match="HTTP 403"):
        run(go())


def test_malformed_partial_list_is_not_used_for_deletion():
    async def go():
        data = {"users": [{"localId": "u1", "emailVerified": True}, {}]}
        transport = httpx.MockTransport(lambda request: httpx.Response(200, json=data))
        async with AuthClient("demo-cns", "tok", transport=transport) as auth:
            await auth.lookup(["u1", "u2"])

    with pytest.raises(AccountsError):
        run(go())
