"""End-to-end API test against the running backend + real Firebase project.

Creates two throw-away verified test students, runs the whole swap lifecycle, checks
the business rules, then deletes everything it created.
Run (backend running on :8000):  python tests/e2e_flow.py
"""
import json
import sys
import uuid
from pathlib import Path

import httpx
from firebase_admin import auth

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from app.core import firebase  # noqa: E402

API = "http://127.0.0.1:8000"
GS = json.loads((Path(__file__).resolve().parents[2] / "frontend/android/app/google-services.json").read_text())
WEB_KEY = GS["client"][0]["api_key"][0]["current_key"]  # public client key
results, created = [], []


def check(name, cond, detail=""):
    results.append((name, bool(cond)))
    print(("PASS " if cond else "FAIL ") + name + (f"  [{detail}]" if detail and not cond else ""))


def student(tag, gender, hostel, reg):
    email = f"hs-test-{tag}-{uuid.uuid4().hex[:6]}@example.com"
    u = auth.create_user(email=email, password="Test12345", email_verified=True, app=firebase.app())
    created.append(u.uid)
    tok = httpx.post(f"https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={WEB_KEY}",
                     json={"email": email, "password": "Test12345", "returnSecureToken": True}).json()["idToken"]
    h = {"Authorization": f"Bearer {tok}"}
    r = httpx.post(f"{API}/v1/profile", headers=h, json={"full_name": f"Test {tag.title()} Student", "phone_number": "+919876543210",
                                                         "registration_number": reg, "hostel_number": hostel, "gender": gender})
    return u.uid, h, r


def call(m, path, h, body=None):
    r = httpx.request(m, API + path, headers=h, json=body, timeout=60)
    return r.status_code, r.json()


def main():
    db = firebase.db()
    regA, regB = str(90000000 + uuid.uuid4().int % 9999999), str(80000000 + uuid.uuid4().int % 9999999)
    a, ha, r = student("a", "male", "BH-2", regA); check("profile A created", r.status_code == 200, r.text)
    b, hb, r = student("b", "male", "BH-5", regB); check("profile B created", r.status_code == 200, r.text)
    _, _, r = student("dup", "male", "BH-1", regA); check("duplicate registration rejected", r.status_code == 409, r.text)

    s, j = call("GET", f"/v1/registration/{regA}/available", {}); check("reg availability = false", j["data"]["available"] is False)
    s, j = call("POST", "/v1/requests", ha, {"current_hostel": "GH-1", "current_ac": True, "current_seater": 2, "desired_hostels": ["BH-5"]})
    check("wrong-gender current hostel rejected", s == 400)
    s, j = call("POST", "/v1/requests", ha, {"current_hostel": "BH-2", "current_ac": False, "current_seater": 4, "desired_hostels": ["GH-2"]})
    check("wrong-gender desired hostel rejected", s == 400)
    s, j = call("POST", "/v1/requests", ha, {"current_hostel": "BH-2", "current_ac": False, "current_seater": 4, "expires_in_days": 9, "desired_hostels": ["BH-5"]})
    check("expiry > 5 days rejected", s == 422)

    s, j = call("POST", "/v1/requests", ha, {"current_hostel": "BH-2", "current_ac": False, "current_seater": 4, "current_room": "214",
                                            "desired_hostels": ["BH-5"], "reason": "Closer to my block"})
    check("A creates request", s == 200, j); ra = j["data"]["id"]
    s, j = call("POST", "/v1/requests", hb, {"current_hostel": "BH-5", "current_ac": False, "current_seater": 4, "current_room": "607",
                                            "desired_hostels": ["BH-2", "BH-3"], "desired_ac": False})
    check("B creates request", s == 200, j); rb = j["data"]["id"]
    s, j = call("POST", "/v1/requests", hb, {"current_hostel": "BH-5", "current_ac": False, "current_seater": 4, "desired_hostels": ["BH-7"]})
    rb_incompat = j["data"]["id"]

    s, j = call("GET", f"/v1/requests/{ra}/matches", ha)
    ids = [c["request_id"] for c in j["data"]]
    check("matchmaking finds mutual request", rb in ids, ids)
    check("matchmaking excludes non-mutual request", rb_incompat not in ids)

    s, j = call("POST", f"/v1/requests/{ra}/interest", hb, {"offer_request_id": rb_incompat})
    check("incompatible offer rejected", s == 400, j)
    s, j = call("POST", f"/v1/requests/{ra}/interest", ha, {"offer_request_id": ra})
    check("cannot apply to own request", s == 400)
    s, j = call("POST", f"/v1/requests/{ra}/interest", hb, {"offer_request_id": rb, "message": "Happy to swap!"})
    check("B expresses interest", s == 200, j); iid = j["data"]["id"]
    s, j = call("POST", f"/v1/requests/{ra}/interest", hb, {"offer_request_id": rb})
    check("duplicate interest rejected", s == 400)
    check("A notified of interest", any(n.get("kind") == "interest" for n in
          (d.to_dict() for d in db.collection("notifications").where("user_id", "==", a).stream())))

    s, j = call("POST", f"/v1/interests/{iid}/respond", hb, {"accept": True})
    check("applicant cannot accept own interest", s == 404)
    s, j = call("POST", f"/v1/interests/{iid}/respond", ha, {"accept": True})
    check("A accepts -> match proposed", s == 200 and j["data"]["match_id"], j); mid = j["data"]["match_id"]
    m = db.collection("matches").document(mid).get().to_dict()
    check("match awaiting both confirmations", m["status"] == "awaiting_confirmation" and m["b_confirmed_at"] is None)

    s, j = call("GET", f"/v1/matches/{mid}/partner", ha)
    check("phone hidden before both confirm", j["data"]["phone_number"] is None and j["data"]["room"] is None, j)
    s, j = call("POST", f"/v1/conversations/{mid}/messages", hb, {"body": "Hi! When can we apply on UMS?"})
    check("chat message sent", s == 200, j)
    s, j = call("POST", f"/v1/matches/{mid}/confirm", ha)
    check("A confirm is idempotent (still awaiting B)", s == 200 and j["data"]["status"] == "awaiting_confirmation", j)
    s, j = call("POST", f"/v1/matches/{mid}/confirm", hb)
    check("B confirms -> confirmed", s == 200 and j["data"]["status"] == "confirmed", j)
    s, j = call("GET", f"/v1/matches/{mid}/partner", ha)
    check("phone + room shared after both confirm", j["data"]["phone_number"] == "+919876543210" and j["data"]["room"] == "607", j)
    st = {d: db.collection("swap_requests").document(d).get().get("status") for d in (ra, rb)}
    check("both requests confirmed", set(st.values()) == {"confirmed"}, st)
    s, j = call("POST", f"/v1/matches/{mid}/complete", hb)
    check("mark completed", s == 200)

    # 5 active request limit
    for k in range(5):
        call("POST", "/v1/requests", ha, {"current_hostel": "BH-2", "current_ac": False, "current_seater": 4, "desired_hostels": [f"BH-{k + 3}"]})
    s, j = call("POST", "/v1/requests", ha, {"current_hostel": "BH-2", "current_ac": False, "current_seater": 4, "desired_hostels": ["BH-8"]})
    check("6th active request blocked (max 5)", s == 400 and "5 active" in j["error"]["message"], j)

    # cancellation + expiry
    mine = [d.id for d in db.collection("swap_requests").where("owner_id", "==", a).where("status", "==", "active").stream()]
    s, _ = call("POST", f"/v1/requests/{mine[0]}/cancel", ha); check("cancel request", s == 200)
    s, _ = call("POST", f"/v1/requests/{mine[1]}/cancel", hb); check("cannot cancel someone else's request", s == 400)
    from datetime import datetime, timedelta, timezone
    db.collection("swap_requests").document(mine[1]).update({"expires_at": datetime.now(timezone.utc) - timedelta(minutes=1)})
    from app.services import swaps
    swaps.expire_requests()
    check("expiry job marks request expired", db.collection("swap_requests").document(mine[1]).get().get("status") == "expired")

    s, _ = call("GET", "/v1/requests/x/matches", {}); check("unauthenticated request rejected", s == 401)


def cleanup():
    db = firebase.db()
    for uid in created:
        for col, field in (("swap_requests", "owner_id"), ("swap_private", "owner_id"), ("notifications", "user_id")):
            for d in db.collection(col).where(field, "==", uid).stream():
                d.reference.delete()
        for col in ("interests", "matches", "conversations"):
            for d in db.collection(col).where("participants", "array_contains", uid).stream():
                if col == "conversations":
                    for m in d.reference.collection("messages").stream():
                        m.reference.delete()
                d.reference.delete()
        p = db.collection("profiles").document(uid).get()
        if p.exists:
            db.collection("registration_numbers").document(p.get("registration_number")).delete()
            p.reference.delete()
        db.collection("public_profiles").document(uid).delete()
        auth.delete_user(uid, app=firebase.app())


if __name__ == "__main__":
    try:
        main()
    finally:
        cleanup()
    passed = sum(ok for _, ok in results)
    print(f"\n{passed}/{len(results)} checks passed")
    sys.exit(0 if passed == len(results) else 1)
