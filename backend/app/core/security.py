"""Firebase ID-token verification and simple per-user rate limiting."""
from __future__ import annotations

import time
from collections import defaultdict, deque
from dataclasses import dataclass

from fastapi import Depends, Header, Request

from .config import get_settings
from .errors import AppError
from . import firebase


@dataclass
class CurrentUser:
    id: str
    email: str | None
    email_verified: bool


async def current_user(authorization: str | None = Header(default=None)) -> CurrentUser:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise AppError("Sign in required.", 401, "unauthorized")
    token = authorization.split(" ", 1)[1].strip()
    try:
        claims = firebase.verify(token)
    except AppError:
        raise
    except Exception:
        raise AppError("Your session has expired. Please sign in again.", 401, "unauthorized")
    return CurrentUser(id=claims["uid"], email=claims.get("email"), email_verified=bool(claims.get("email_verified")))


async def verified_user(user: CurrentUser = Depends(current_user)) -> CurrentUser:
    if not user.email_verified:
        raise AppError("Please verify your email address first.", 403, "email_unverified")
    return user


_hits: dict[str, deque] = defaultdict(deque)


def _check(key: str, limit: int):
    q, now = _hits[key], time.time()
    while q and now - q[0] > 60:
        q.popleft()
    if len(q) >= limit:
        raise AppError("Too many requests. Please wait a minute.", 429, "rate_limited")
    q.append(now)


def rate_limit(bucket: str, per_min: int | None = None, require_verified: bool = True):
    limit = per_min or get_settings().rate_limit_per_min
    dep_user = verified_user if require_verified else current_user

    async def dep(user: CurrentUser = Depends(dep_user)) -> CurrentUser:
        _check(f"{bucket}:{user.id}", limit)
        return user

    return dep


def ip_rate_limit(bucket: str, per_min: int):
    async def dep(request: Request):
        _check(f"{bucket}:{request.client.host if request.client else 'x'}", per_min)
    return dep
