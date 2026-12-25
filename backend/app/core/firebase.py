"""Firebase Admin initialisation (server-only credentials)."""
from __future__ import annotations

import logging
import os
from functools import lru_cache

import firebase_admin
from firebase_admin import auth, credentials, firestore

from .config import BASE_DIR
from .errors import AppError

log = logging.getLogger("hostelswap.firebase")
DATABASE_ID = os.getenv("FIRESTORE_DATABASE_ID", "default")
CRED_PATH = os.getenv("FIREBASE_CREDENTIALS", str(BASE_DIR / "firebase-credentials.json"))


def _cred_source():
    raw = os.getenv("FIREBASE_CREDENTIALS_JSON", "").strip()
    if raw:
        import json
        return json.loads(raw)
    return CRED_PATH


def configured() -> bool:
    if os.getenv("FIREBASE_CREDENTIALS_JSON", "").strip():
        return True
    try:
        import json
        with open(CRED_PATH, encoding="utf-8") as f:
            return bool(json.load(f).get("private_key"))
    except Exception:
        return False


@lru_cache
def app() -> firebase_admin.App:
    if not configured():
        raise AppError("Firebase is not configured on the server.", 503, "firebase_unconfigured")
    return firebase_admin.initialize_app(credentials.Certificate(_cred_source()))


def db():
    return firestore.client(app(), database_id=DATABASE_ID)


def verify(token: str) -> dict:
    return auth.verify_id_token(token, app=app(), check_revoked=False)
