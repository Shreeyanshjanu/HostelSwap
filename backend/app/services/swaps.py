"""HostelSwap business rules on Firestore (Admin SDK, server-side only).

Clients can READ (via security rules) but every WRITE that matters goes through here,
so the 5-active-request limit, 5-day expiry, gender/hostel eligibility, compatibility
and two-sided confirmation cannot be bypassed.

Collections
  hostels/{code}                     reference data
  profiles/{uid}                     PII – owner only
  public_profiles/{uid}              first name, gender, hostel, verification
  registration_numbers/{reg}         uniqueness guard {uid}
  swap_requests/{id}                 public, non-PII request card
  swap_private/{id}                  {owner_id, current_room} – owner only
  interests/{id}                     participants = [owner, applicant]
  matches/{id}                       participants = [a, b]
  conversations/{matchId}            participants, last message, read map
  conversations/{id}/messages/{id}
  notifications/{id}                 user_id
  reports/{id}
  hostel_policies/{id}
"""
from __future__ import annotations

import re
from datetime import datetime, timedelta, timezone

from google.cloud import firestore as gfs
from google.cloud.firestore_v1 import FieldFilter

from app.core.errors import AppError
from app.core.firebase import db

MAX_ACTIVE = 5
MAX_DAYS = 5
HOSTELS = [(f"BH-{i}", f"Boys Hostel {i}", "male") for i in range(1, 9)] + \
          [(f"GH-{i}", f"Girls Hostel {i}", "female") for i in range(1, 7)]


def now() -> datetime:
    return datetime.now(timezone.utc)


def _err(msg: str, status: int = 400):
    raise AppError(msg, status, "rule_violation")


def seed_hostels() -> None:
    b = db().batch()
    for code, name, gender in HOSTELS:
        b.set(db().collection("hostels").document(code), {"code": code, "name": name, "gender": gender, "is_active": True}, merge=True)
    b.commit()


def hostel_map() -> dict[str, dict]:
    return {d.id: d.to_dict() for d in db().collection("hostels").stream()}


def notify(batch_or_tx, user_id: str, kind: str, title: str, body: str, data: dict | None = None):
    ref = db().collection("notifications").document()
    batch_or_tx.set(ref, {"user_id": user_id, "kind": kind, "title": title, "body": body,
                          "data": data or {}, "read_at": None, "created_at": now()})


def compatibility(x: dict, y: dict) -> int:
    if x["gender"] != y["gender"] or x["owner_id"] == y["owner_id"]:
        return 0
    if not (y["current_hostel"] in x["desired_hostels"] and x["current_hostel"] in y["desired_hostels"]):
        return 0
    s = 60
    if x.get("desired_ac") is not None and x["desired_ac"] != y["current_ac"]:
        return 0
    if y.get("desired_ac") is not None and y["desired_ac"] != x["current_ac"]:
        return 0
    s += 20
    s += 10 if x.get("desired_seater") in (None, y["current_seater"]) else -15
    s += 10 if y.get("desired_seater") in (None, x["current_seater"]) else -15
    return max(s, 1)


def _live(r: dict) -> bool:
    return r["status"] == "active" and r["expires_at"] > now()


# ------------------------------------------------------------------ profiles
PHONE = re.compile(r"^\+91[6-9]\d{9}$")
REG = re.compile(r"^\d{8}$")
NAME = re.compile(r"^[A-Za-z][A-Za-z .'-]{1,79}$")


def registration_available(reg: str) -> bool:
    return not db().collection("registration_numbers").document(reg).get().exists


def create_profile(uid: str, email: str, data: dict) -> dict:
    full_name, phone, reg = data["full_name"].strip(), data["phone_number"], data["registration_number"]
    gender, hostel = data["gender"], data["hostel_number"]
    if not NAME.match(full_name): _err("Enter a valid full name.")
    if not PHONE.match(phone): _err("Enter a valid Indian mobile number.")
    if not REG.match(reg): _err("Registration number must be 8 digits.")
    h = hostel_map().get(hostel)
    if not h or h["gender"] != gender: _err("Choose a hostel that matches your gender.")
    client = db()
    prof_ref, reg_ref = client.collection("profiles").document(uid), client.collection("registration_numbers").document(reg)

    @gfs.transactional
    def tx(t):
        if prof_ref.get(transaction=t).exists: _err("Profile already exists.", 409)
        owner = reg_ref.get(transaction=t)
        if owner.exists and owner.get("uid") != uid:
            _err("This registration number is already registered. Sign in or contact support.", 409)
        ts = now()
        prof = {"id": uid, "full_name": full_name, "email": email, "phone_number": phone, "registration_number": reg,
                "hostel_number": hostel, "gender": gender, "verification_status": "unverified",
                "created_at": ts, "updated_at": ts}
        t.set(reg_ref, {"uid": uid, "created_at": ts})
        t.set(prof_ref, prof)
        t.set(client.collection("public_profiles").document(uid), _public(prof))
        return prof

    return tx(client.transaction())


def _public(p: dict) -> dict:
    return {"id": p["id"], "first_name": p["full_name"].split(" ")[0], "gender": p["gender"],
            "hostel_number": p["hostel_number"], "verification_status": p["verification_status"]}


def update_profile(uid: str, full_name: str, phone: str, hostel: str) -> None:
    ref = db().collection("profiles").document(uid)
    p = ref.get()
    if not p.exists: _err("Profile not found.", 404)
    p = p.to_dict()
    if not NAME.match(full_name.strip()): _err("Enter a valid full name.")
    if not PHONE.match(phone): _err("Enter a valid Indian mobile number.")
    h = hostel_map().get(hostel)
    if not h or h["gender"] != p["gender"]: _err("Choose a hostel that matches your gender.")
    p.update(full_name=full_name.strip(), phone_number=phone, hostel_number=hostel, updated_at=now())
    b = db().batch()
    b.update(ref, {"full_name": p["full_name"], "phone_number": phone, "hostel_number": hostel, "updated_at": p["updated_at"]})
    b.set(db().collection("public_profiles").document(uid), _public(p))
    b.commit()


def _profile(uid: str) -> dict:
    p = db().collection("profiles").document(uid).get()
    if not p.exists: _err("Complete your profile first.", 403)
    return p.to_dict()


# ------------------------------------------------------------------ requests
def create_request(uid: str, d: dict) -> dict:
    me = _profile(uid)
    hm = hostel_map()
    if d["current_hostel"] not in hm or hm[d["current_hostel"]]["gender"] != me["gender"]:
        _err("Current hostel is not valid for your profile.")
    desired = list(dict.fromkeys(d["desired_hostels"]))
    if any(h not in hm or hm[h]["gender"] != me["gender"] or not hm[h]["is_active"] for h in desired):
        _err("You can only request hostels open to your gender.")
    if d["current_hostel"] in desired and d.get("desired_ac") is None and d.get("desired_seater") is None:
        _err("Desired option must differ from your current room.")
    days = int(d.get("expires_in_days", MAX_DAYS))
    if not 1 <= days <= MAX_DAYS: _err("Expiry must be between 1 and 5 days.")
    active = [r for r in db().collection("swap_requests").where(filter=FieldFilter("owner_id", "==", uid))
              .where(filter=FieldFilter("status", "in", ["active", "matched"])).stream()
              if r.get("expires_at") > now()]
    if len(active) >= MAX_ACTIVE:
        _err("You already have 5 active requests. Cancel one before posting another.")
    ts = now()
    ref = db().collection("swap_requests").document()
    doc = {"id": ref.id, "owner_id": uid, "gender": me["gender"], "current_hostel": d["current_hostel"],
           "current_ac": d["current_ac"], "current_seater": d["current_seater"], "desired_hostels": desired,
           "desired_ac": d.get("desired_ac"), "desired_seater": d.get("desired_seater"),
           "reason": (d.get("reason") or "").strip() or None, "status": "active",
           "expires_at": ts + timedelta(days=days), "created_at": ts, "updated_at": ts,
           "owner_first_name": me["full_name"].split(" ")[0], "owner_verification": me["verification_status"],
           "interest_count": 0}
    b = db().batch()
    b.set(ref, doc)
    b.set(db().collection("swap_private").document(ref.id), {"owner_id": uid, "current_room": (d.get("current_room") or "").strip() or None})
    b.commit()
    return doc


def update_request(uid: str, rid: str, d: dict) -> None:
    ref = db().collection("swap_requests").document(rid)
    r = ref.get()
    if not r.exists or r.get("owner_id") != uid: _err("Request not found.", 404)
    r = r.to_dict()
    if not _live(r): _err("Only active requests can be edited.")
    hm, me = hostel_map(), _profile(uid)
    desired = list(dict.fromkeys(d["desired_hostels"]))
    if any(h not in hm or hm[h]["gender"] != me["gender"] for h in desired): _err("You can only request hostels open to your gender.")
    b = db().batch()
    b.update(ref, {"desired_hostels": desired, "desired_ac": d.get("desired_ac"), "desired_seater": d.get("desired_seater"),
                   "reason": (d.get("reason") or "").strip() or None, "updated_at": now()})
    b.set(db().collection("swap_private").document(rid), {"owner_id": uid, "current_room": (d.get("current_room") or "").strip() or None})
    b.commit()


def _interests_where(field: str, value: str, status: str = "pending"):
    return db().collection("interests").where(filter=FieldFilter(field, "==", value)).where(filter=FieldFilter("status", "==", status)).stream()


def cancel_request(uid: str, rid: str) -> None:
    ref = db().collection("swap_requests").document(rid)
    r = ref.get()
    if not r.exists or r.get("owner_id") != uid or r.get("status") != "active": _err("Request not found or not active.")
    b = db().batch()
    b.update(ref, {"status": "cancelled", "updated_at": now()})
    for i in _interests_where("request_id", rid): b.update(i.reference, {"status": "declined", "updated_at": now()})
    for i in _interests_where("offer_request_id", rid): b.update(i.reference, {"status": "withdrawn", "updated_at": now()})
    b.commit()


def delete_request(uid: str, rid: str) -> None:
    ref = db().collection("swap_requests").document(rid)
    r = ref.get()
    if not r.exists or r.get("owner_id") != uid: _err("Request not found.", 404)
    if r.get("status") in ("matched", "confirmed"): _err("Cancel the related match first.")
    if r.get("status") == "active": cancel_request(uid, rid)
    ref.delete()
    db().collection("swap_private").document(rid).delete()


def find_matches(uid: str, rid: str) -> list[dict]:
    mine = db().collection("swap_requests").document(rid).get()
    if not mine.exists or mine.get("owner_id") != uid: _err("Request not found.", 404)
    mine = mine.to_dict()
    out = []
    for y in db().collection("swap_requests").where(filter=FieldFilter("status", "==", "active")) \
            .where(filter=FieldFilter("gender", "==", mine["gender"])).stream():
        y = y.to_dict()
        if y["expires_at"] <= now(): continue
        s = compatibility(mine, y)
        if s > 0:
            out.append({"request_id": y["id"], "score": s, "current_hostel": y["current_hostel"], "current_ac": y["current_ac"],
                        "current_seater": y["current_seater"], "desired_hostels": y["desired_hostels"],
                        "owner_first_name": y["owner_first_name"], "owner_verification": y["owner_verification"],
                        "expires_at": y["expires_at"].isoformat()})
    return sorted(out, key=lambda c: -c["score"])[:50]


def _card(r: dict) -> dict:
    """Non-PII snapshot embedded in interests for display."""
    keys = ["id", "owner_id", "gender", "current_hostel", "current_ac", "current_seater", "desired_hostels",
            "desired_ac", "desired_seater", "reason", "status", "expires_at", "created_at", "owner_first_name", "owner_verification"]
    return {k: r.get(k) for k in keys}


# ------------------------------------------------------------------ interests
def express_interest(uid: str, rid: str, offer_id: str, message: str | None) -> dict:
    client = db()
    t_ref, o_ref = client.collection("swap_requests").document(rid), client.collection("swap_requests").document(offer_id)
    i_ref = client.collection("interests").document(f"{rid}_{uid}")

    @gfs.transactional
    def tx(t):
        target, offer, existing = t_ref.get(transaction=t), o_ref.get(transaction=t), i_ref.get(transaction=t)
        if not target.exists or not _live(target.to_dict()): _err("This request is no longer available.")
        if not offer.exists or offer.get("owner_id") != uid or not _live(offer.to_dict()):
            _err("Choose one of your own active requests to offer.")
        target, offer = target.to_dict(), offer.to_dict()
        if target["owner_id"] == uid: _err("You cannot apply to your own request.")
        score = compatibility(offer, target)
        if score == 0: _err("These requests are not compatible (gender, hostel or room preferences differ).")
        if existing.exists and existing.get("status") != "withdrawn":
            _err("You have already expressed interest in this request.")
        ts = now()
        doc = {"id": i_ref.id, "request_id": rid, "request_owner_id": target["owner_id"], "applicant_id": uid,
               "offer_request_id": offer_id, "participants": [target["owner_id"], uid],
               "message": (message or "").strip()[:300] or None, "status": "pending", "score": score,
               "request": _card(target), "offer": _card(offer), "created_at": ts, "updated_at": ts}
        t.set(i_ref, doc)
        t.update(t_ref, {"interest_count": gfs.Increment(1)})
        notify(t, target["owner_id"], "interest", "New swap interest",
               f"A student in {offer['current_hostel']} wants to swap with your {target['current_hostel']} room.",
               {"request_id": rid, "interest_id": i_ref.id})
        return doc

    return tx(client.transaction())


def withdraw_interest(uid: str, iid: str) -> None:
    ref = db().collection("interests").document(iid)
    i = ref.get()
    if not i.exists or i.get("applicant_id") != uid or i.get("status") != "pending": _err("Interest not found or no longer pending.")
    b = db().batch()
    b.update(ref, {"status": "withdrawn", "updated_at": now()})
    b.update(db().collection("swap_requests").document(i.get("request_id")), {"interest_count": gfs.Increment(-1)})
    b.commit()


def respond_interest(uid: str, iid: str, accept: bool) -> str | None:
    client = db()
    i_ref = client.collection("interests").document(iid)

    @gfs.transactional
    def tx(t):
        i = i_ref.get(transaction=t)
        if not i.exists or i.get("request_owner_id") != uid: _err("Interest not found.", 404)
        i = i.to_dict()
        if i["status"] != "pending": _err("This interest was already handled.")
        a_ref = client.collection("swap_requests").document(i["request_id"])
        b_ref = client.collection("swap_requests").document(i["offer_request_id"])
        a, b = a_ref.get(transaction=t).to_dict(), b_ref.get(transaction=t).to_dict()
        ts = now()
        if not accept:
            t.update(i_ref, {"status": "declined", "updated_at": ts})
            t.update(a_ref, {"interest_count": gfs.Increment(-1)})
            notify(t, i["applicant_id"], "interest", "Interest declined",
                   f"The owner of the {a['current_hostel']} request chose another option.", {"request_id": a["id"]})
            return None
        if not a or not b or not _live(a) or not _live(b): _err("One of the requests is no longer active.")
        score = compatibility(a, b)
        if score == 0: _err("Requests are no longer compatible.")
        m_ref = client.collection("matches").document()
        t.update(i_ref, {"status": "accepted", "updated_at": ts})
        t.update(a_ref, {"status": "matched", "updated_at": ts, "interest_count": gfs.Increment(-1)})
        t.update(b_ref, {"status": "matched", "updated_at": ts})
        t.set(m_ref, {"id": m_ref.id, "interest_id": iid, "request_a_id": a["id"], "request_b_id": b["id"],
                      "student_a_id": a["owner_id"], "student_b_id": b["owner_id"], "participants": [a["owner_id"], b["owner_id"]],
                      "a_confirmed_at": ts, "b_confirmed_at": None, "status": "awaiting_confirmation",
                      "compatibility": score, "request_a": _card(a), "request_b": _card(b), "created_at": ts, "updated_at": ts})
        t.set(client.collection("conversations").document(m_ref.id), {
            "id": m_ref.id, "match_id": m_ref.id, "student_a_id": a["owner_id"], "student_b_id": b["owner_id"],
            "participants": [a["owner_id"], b["owner_id"]], "last_message_at": None, "last_message_preview": None,
            "read": {a["owner_id"]: ts, b["owner_id"]: ts}, "created_at": ts})
        notify(t, b["owner_id"], "match", "Match found – confirm your swap",
               f"Your offer for {a['current_hostel']} was accepted. Confirm to lock in the swap.",
               {"match_id": m_ref.id, "conversation_id": m_ref.id})
        return m_ref.id

    return tx(client.transaction())


# ------------------------------------------------------------------ matches
def _match(uid: str, mid: str, t=None) -> tuple:
    ref = db().collection("matches").document(mid)
    m = ref.get(transaction=t) if t else ref.get()
    if not m.exists or uid not in m.get("participants"): _err("Match not found.", 404)
    return ref, m.to_dict()


DISCLAIMER = "Next: apply for a mutual transfer through UMS / Residential Services. HostelSwap does not change allotments."


def confirm_match(uid: str, mid: str) -> dict:
    client = db()

    @gfs.transactional
    def tx(t):
        ref, m = _match(uid, mid, t)
        if m["status"] != "awaiting_confirmation": _err(f"This match is {m['status']}.")
        ts = now()
        field = "a_confirmed_at" if uid == m["student_a_id"] else "b_confirmed_at"
        m[field] = m[field] or ts
        other = m["student_b_id"] if uid == m["student_a_id"] else m["student_a_id"]
        upd = {field: m[field], "updated_at": ts}
        if m["a_confirmed_at"] and m["b_confirmed_at"]:
            upd["status"] = m["status"] = "confirmed"
            for rid in (m["request_a_id"], m["request_b_id"]):
                t.update(client.collection("swap_requests").document(rid), {"status": "confirmed", "updated_at": ts})
            for s in (m["student_a_id"], m["student_b_id"]):
                notify(t, s, "confirmation", "Swap confirmed by both students", DISCLAIMER, {"match_id": mid})
        else:
            notify(t, other, "confirmation", "Your match confirmed", "Your swap partner confirmed. Your confirmation is pending.", {"match_id": mid})
        t.update(ref, upd)
        return m

    m = tx(client.transaction())
    if m["status"] == "confirmed":  # close other pending interests on both requests
        b = client.batch()
        for rid in (m["request_a_id"], m["request_b_id"]):
            for f in ("request_id", "offer_request_id"):
                for i in _interests_where(f, rid): b.update(i.reference, {"status": "declined", "updated_at": now()})
        b.commit()
    return {"id": mid, "status": m["status"]}


def cancel_match(uid: str, mid: str) -> None:
    client = db()

    @gfs.transactional
    def tx(t):
        ref, m = _match(uid, mid, t)
        if m["status"] in ("completed", "cancelled"): _err(f"This match is already {m['status']}.")
        reqs = [client.collection("swap_requests").document(r) for r in (m["request_a_id"], m["request_b_id"])]
        snaps = [r.get(transaction=t) for r in reqs]
        ts = now()
        t.update(ref, {"status": "cancelled", "updated_at": ts})
        for r, s in zip(reqs, snaps):
            if s.exists:
                t.update(r, {"status": "active" if s.get("expires_at") > ts else "expired", "updated_at": ts})
        other = m["student_b_id"] if uid == m["student_a_id"] else m["student_a_id"]
        notify(t, other, "match", "Match cancelled", "Your swap partner cancelled the match. Your request is visible again.", {"match_id": mid})

    tx(client.transaction())


def complete_match(uid: str, mid: str) -> None:
    ref, m = _match(uid, mid)
    if m["status"] != "confirmed": _err("Only confirmed swaps can be marked complete.")
    b = db().batch()
    b.update(ref, {"status": "completed", "updated_at": now()})
    for rid in (m["request_a_id"], m["request_b_id"]):
        b.update(db().collection("swap_requests").document(rid), {"status": "completed", "updated_at": now()})
    b.commit()


def partner(uid: str, mid: str) -> dict:
    _, m = _match(uid, mid)
    pid = m["student_b_id"] if uid == m["student_a_id"] else m["student_a_id"]
    prq = m["request_b_id"] if uid == m["student_a_id"] else m["request_a_id"]
    p = db().collection("profiles").document(pid).get().to_dict() or {}
    shared = m["status"] in ("confirmed", "completed")
    room = db().collection("swap_private").document(prq).get()
    full = p.get("full_name", "Student")
    return {"full_name": full if shared else full.split(" ")[0], "hostel_number": p.get("hostel_number"),
            "verification": p.get("verification_status", "unverified"),
            "phone_number": p.get("phone_number") if shared else None,
            "room": (room.get("current_room") if room.exists else None) if shared else None}


# ------------------------------------------------------------------ chat
def send_message(uid: str, cid: str, body: str) -> dict:
    body = body.strip()
    if not 1 <= len(body) <= 2000: _err("Message must be 1–2000 characters.")
    client = db()
    c_ref = client.collection("conversations").document(cid)
    c = c_ref.get()
    if not c.exists or uid not in c.get("participants"): _err("Conversation not found.", 404)
    m = client.collection("matches").document(c.get("match_id")).get()
    if not m.exists or m.get("status") == "cancelled": _err("This match was cancelled; messaging is closed.")
    ts = now()
    msg_ref = c_ref.collection("messages").document()
    other = [p for p in c.get("participants") if p != uid][0]
    b = client.batch()
    b.set(msg_ref, {"id": msg_ref.id, "conversation_id": cid, "sender_id": uid, "body": body, "created_at": ts})
    b.update(c_ref, {"last_message_at": ts, "last_message_preview": body[:80], f"read.{uid}": ts})
    notify(b, other, "message", "New message", body[:80], {"conversation_id": cid, "match_id": c.get("match_id")})
    b.commit()
    return {"id": msg_ref.id}


def mark_read(uid: str, cid: str) -> None:
    ref = db().collection("conversations").document(cid)
    c = ref.get()
    if c.exists and uid in c.get("participants"):
        ref.update({f"read.{uid}": now()})


# ------------------------------------------------------------------ jobs
def expire_requests() -> int:
    client, ts, n = db(), now(), 0
    for r in client.collection("swap_requests").where(filter=FieldFilter("status", "==", "active")).stream():
        d = r.to_dict()
        if d["expires_at"] <= ts:
            b = client.batch()
            b.update(r.reference, {"status": "expired", "updated_at": ts})
            notify(b, d["owner_id"], "expiry", "Request expired",
                   f"Your {d['current_hostel']} swap request expired. Post a new one any time.", {"request_id": d["id"]})
            for i in _interests_where("request_id", d["id"]): b.update(i.reference, {"status": "declined", "updated_at": ts})
            b.commit()
            n += 1
        elif d["expires_at"] - ts < timedelta(days=1) and not d.get("expiry_warned"):
            b = client.batch()
            b.update(r.reference, {"expiry_warned": True})
            notify(b, d["owner_id"], "expiry", "Request expires soon",
                   f"Your {d['current_hostel']} request expires in under 24 hours.", {"request_id": d["id"]})
            b.commit()
    return n
