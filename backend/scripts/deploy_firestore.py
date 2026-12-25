"""Deploy Firestore security rules + indexes with the service account (no CLI login needed).

Run from backend/:  python scripts/deploy_firestore.py
"""
import json
import os
import sys
from pathlib import Path

import google.auth.transport.requests as tr
from google.oauth2 import service_account

ROOT = Path(__file__).resolve().parents[2]
CRED = ROOT / "backend" / "firebase-credentials.json"
DB = os.getenv("FIRESTORE_DATABASE_ID", "default")

creds = service_account.Credentials.from_service_account_file(
    CRED, scopes=["https://www.googleapis.com/auth/cloud-platform", "https://www.googleapis.com/auth/firebase"])
P = json.loads(CRED.read_text())["project_id"]
s = tr.AuthorizedSession(creds)


def err(r):
    try:
        return r.json().get("error", {}).get("message", "")[:200]
    except Exception:
        return r.text[:200]


src = (ROOT / "firebase" / "firestore.rules").read_text(encoding="utf-8")
r = s.post(f"https://firebaserules.googleapis.com/v1/projects/{P}/rulesets",
           json={"source": {"files": [{"name": "firestore.rules", "content": src}]}})
print("ruleset", r.status_code, err(r) if r.status_code >= 400 else "")
if r.status_code >= 400:
    sys.exit(1)
ruleset = r.json()["name"]
rel = f"projects/{P}/releases/cloud.firestore/{DB}"
r = s.patch(f"https://firebaserules.googleapis.com/v1/{rel}", json={"release": {"name": rel, "rulesetName": ruleset}})
if r.status_code == 404:
    r = s.post(f"https://firebaserules.googleapis.com/v1/projects/{P}/releases", json={"name": rel, "rulesetName": ruleset})
print("release", r.status_code, err(r) if r.status_code >= 400 else "")

for ix in json.loads((ROOT / "firebase" / "firestore.indexes.json").read_text())["indexes"]:
    fields = [{"fieldPath": f["fieldPath"], **({"arrayConfig": f["arrayConfig"]} if "arrayConfig" in f else {"order": f["order"]})}
              for f in ix["fields"]]
    url = f"https://firestore.googleapis.com/v1/projects/{P}/databases/{DB}/collectionGroups/{ix['collectionGroup']}/indexes"
    r = s.post(url, json={"queryScope": "COLLECTION", "fields": fields})
    status = "created" if r.status_code < 300 else ("exists" if r.status_code == 409 else f"{r.status_code} {err(r)}")
    print("index", ix["collectionGroup"], status)
