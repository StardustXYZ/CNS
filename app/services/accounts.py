"""The accounts of Firebase Authentication, read from GitHub with the service account.

The check asks once per run which of the people with data in Firestore still have an
account, and whether its e-mail is confirmed (Identity Toolkit REST API, accounts:lookup).
Anyone can make an account; the data of the accounts that no longer exist (deleted from
the app while offline, or from the Firebase console) are then deleted by the check.
"""

from __future__ import annotations

from typing import Protocol

import httpx

IDENTITY_URL = "https://identitytoolkit.googleapis.com/v1"
AUTH_SCOPES = ["https://www.googleapis.com/auth/cloud-platform"]
LOOKUP_BATCH = 100  # user codes asked in one call


class AccountsError(Exception):
    """The list of accounts could not be read (the message is in Italian, shown in the report)."""


class AccountDirectory(Protocol):
    """Anything that tells which accounts exist (the real client or a test fake)."""

    async def lookup(self, uids: list[str]) -> dict[str, bool]:
        """User code -> e-mail confirmed, for the accounts that exist; the others are missing."""
        ...


class AuthClient:
    """Async client of accounts:lookup. Use as ``async with AuthClient(project, token) as auth: ...``."""

    def __init__(self, project_id: str, token: str, timeout: float = 15.0,
                 transport: httpx.AsyncBaseTransport | None = None) -> None:
        self._url = f"{IDENTITY_URL}/projects/{project_id}/accounts:lookup"
        self._client = httpx.AsyncClient(timeout=timeout, transport=transport,
                                         headers={"Authorization": f"Bearer {token}"})

    async def __aenter__(self) -> AuthClient:
        return self

    async def __aexit__(self, *exc) -> None:
        await self._client.aclose()

    async def lookup(self, uids: list[str]) -> dict[str, bool]:
        found: dict[str, bool] = {}
        for start in range(0, len(uids), LOOKUP_BATCH):
            try:
                resp = await self._client.post(self._url, json={"localId": uids[start:start + LOOKUP_BATCH]})
            except httpx.HTTPError as err:
                raise AccountsError(f"Firebase Authentication non risponde ({type(err).__name__})") from err
            if resp.status_code >= 400:
                raise AccountsError(f"Firebase Authentication ha risposto con HTTP {resp.status_code}")
            try:
                payload = resp.json()
            except ValueError as err:
                raise AccountsError("Elenco degli account non leggibile") from err
            if not isinstance(payload, dict) or not isinstance(payload.get("users", []), list) or "error" in payload:
                raise AccountsError("Elenco degli account non valido")
            for user in payload.get("users", []):
                uid = user.get("localId") if isinstance(user, dict) else None
                if not isinstance(uid, str) or uid not in uids[start:start + LOOKUP_BATCH]:
                    raise AccountsError("Account non riconosciuto")
                found[uid] = user.get("emailVerified") is True
        return found
