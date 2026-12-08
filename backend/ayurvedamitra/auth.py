"""Who may call the API.

- SUPABASE_URL + SUPABASE_ANON_KEY set: callers send their Supabase session as `Authorization: Bearer <jwt>`;
  we confirm it with Supabase's /auth/v1/user and cache the answer for a few minutes.
- AYURVEDAMITRA_APP_TOKEN set: a shared secret in `X-App-Token` is also accepted (scripts, older app builds).
- Neither set (local development): open.
"""
from __future__ import annotations

import hmac
import os
import time

import httpx

CACHE_SECONDS = 300
_verified: dict[str, float] = {}  # token -> time it stops being trusted


def configured() -> bool:
    return bool(_supabase() or os.environ.get("AYURVEDAMITRA_APP_TOKEN"))


def _supabase() -> tuple[str, str] | None:
    url, key = os.environ.get("SUPABASE_URL", "").rstrip("/"), os.environ.get("SUPABASE_ANON_KEY", "")
    return (url, key) if url and key else None


def app_token_ok(given: str) -> bool:
    expected = os.environ.get("AYURVEDAMITRA_APP_TOKEN", "")
    return bool(expected) and hmac.compare_digest(given.encode(), expected.encode())


async def supabase_session_ok(jwt: str) -> bool:
    cfg = _supabase()
    if not cfg or not jwt:
        return False
    now = time.monotonic()
    if _verified.get(jwt, 0) > now:
        return True
    url, key = cfg
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            r = await client.get(f"{url}/auth/v1/user", headers={"apikey": key, "Authorization": f"Bearer {jwt}"})
    except httpx.HTTPError:
        return False
    if r.status_code != 200:
        return False
    if len(_verified) > 1000:
        _verified.clear()
    _verified[jwt] = now + CACHE_SECONDS
    return True


async def allowed(headers) -> bool:
    if not configured():
        return True
    if app_token_ok(headers.get("x-app-token", "")):
        return True
    auth = headers.get("authorization", "")
    return auth.lower().startswith("bearer ") and await supabase_session_ok(auth[7:].strip())
