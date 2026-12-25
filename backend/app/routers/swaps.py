"""Swap, profile, match and chat endpoints (Firebase-authenticated)."""
from __future__ import annotations

import re

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field, field_validator

from app.core.errors import AppError, ok
from app.core.security import CurrentUser, current_user, ip_rate_limit, rate_limit, verified_user
from app.services import swaps as svc

router = APIRouter(prefix="/v1", tags=["hostelswap"])
HOSTEL = r"^(BH|GH)-\d{1,2}$"


class ProfileIn(BaseModel):
    full_name: str = Field(min_length=2, max_length=80)
    phone_number: str = Field(pattern=r"^\+91[6-9]\d{9}$")
    registration_number: str = Field(pattern=r"^\d{8}$")
    hostel_number: str = Field(pattern=HOSTEL)
    gender: str = Field(pattern=r"^(male|female)$")


class ProfileUpdate(BaseModel):
    full_name: str = Field(min_length=2, max_length=80)
    phone_number: str = Field(pattern=r"^\+91[6-9]\d{9}$")
    hostel_number: str = Field(pattern=HOSTEL)


@router.get("/registration/{reg}/available", dependencies=[Depends(ip_rate_limit("reg", 20))],
            summary="Is a registration number free? (boolean only)")
async def reg_available(reg: str):
    if not re.fullmatch(r"\d{8}", reg):
        raise AppError("Registration number must be 8 digits.", 422, "validation_error")
    return ok({"available": svc.registration_available(reg)})


@router.get("/hostels")
async def hostels():
    return ok(sorted(svc.hostel_map().values(), key=lambda h: (h["gender"], int(h["code"].split("-")[1]))))


@router.post("/profile", summary="Create my profile (after sign-up)")
async def create_profile(body: ProfileIn, user: CurrentUser = Depends(current_user)):
    p = svc.create_profile(user.id, user.email or "", body.model_dump())
    return ok({k: (v.isoformat() if hasattr(v, "isoformat") else v) for k, v in p.items()})


@router.patch("/profile")
async def update_profile(body: ProfileUpdate, user: CurrentUser = Depends(current_user)):
    svc.update_profile(user.id, body.full_name, body.phone_number, body.hostel_number)
    return ok()


class RequestIn(BaseModel):
    current_hostel: str = Field(pattern=HOSTEL)
    current_ac: bool
    current_seater: int = Field(ge=1, le=8)
    current_room: str | None = Field(default=None, max_length=12)
    desired_hostels: list[str] = Field(min_length=1, max_length=6)
    desired_ac: bool | None = None
    desired_seater: int | None = Field(default=None, ge=1, le=8)
    reason: str | None = Field(default=None, max_length=400)
    expires_in_days: int = Field(default=5, ge=1, le=5)

    @field_validator("desired_hostels")
    @classmethod
    def _h(cls, v):
        if any(not re.fullmatch(HOSTEL, h) for h in v):
            raise ValueError("invalid hostel code")
        return v


class RequestUpdate(BaseModel):
    desired_hostels: list[str] = Field(min_length=1, max_length=6)
    desired_ac: bool | None = None
    desired_seater: int | None = Field(default=None, ge=1, le=8)
    reason: str | None = Field(default=None, max_length=400)
    current_room: str | None = Field(default=None, max_length=12)


def _iso(d):
    if isinstance(d, dict):
        return {k: _iso(v) for k, v in d.items()}
    if isinstance(d, list):
        return [_iso(v) for v in d]
    return d.isoformat() if hasattr(d, "isoformat") else d


@router.post("/requests", summary="Create swap request (max 5 active, expires within 5 days)")
async def create_request(body: RequestIn, user: CurrentUser = Depends(rate_limit("create", 10))):
    return ok(_iso(svc.create_request(user.id, body.model_dump())))


@router.patch("/requests/{rid}")
async def update_request(rid: str, body: RequestUpdate, user: CurrentUser = Depends(verified_user)):
    svc.update_request(user.id, rid, body.model_dump()); return ok()


@router.post("/requests/{rid}/cancel")
async def cancel_request(rid: str, user: CurrentUser = Depends(verified_user)):
    svc.cancel_request(user.id, rid); return ok()


@router.delete("/requests/{rid}")
async def delete_request(rid: str, user: CurrentUser = Depends(verified_user)):
    svc.delete_request(user.id, rid); return ok()


@router.get("/requests/{rid}/matches", summary="Compatible requests for one of my requests")
async def matches_for(rid: str, user: CurrentUser = Depends(verified_user)):
    return ok(svc.find_matches(user.id, rid))


class InterestIn(BaseModel):
    offer_request_id: str = Field(min_length=1, max_length=64)
    message: str | None = Field(default=None, max_length=300)


@router.post("/requests/{rid}/interest")
async def interest(rid: str, body: InterestIn, user: CurrentUser = Depends(rate_limit("interest", 20))):
    return ok(_iso(svc.express_interest(user.id, rid, body.offer_request_id, body.message)))


class RespondIn(BaseModel):
    accept: bool


@router.post("/interests/{iid}/respond")
async def respond(iid: str, body: RespondIn, user: CurrentUser = Depends(verified_user)):
    return ok({"match_id": svc.respond_interest(user.id, iid, body.accept)})


@router.post("/interests/{iid}/withdraw")
async def withdraw(iid: str, user: CurrentUser = Depends(verified_user)):
    svc.withdraw_interest(user.id, iid); return ok()


@router.post("/matches/{mid}/{action}", summary="confirm | cancel | complete")
async def match_action(mid: str, action: str, user: CurrentUser = Depends(verified_user)):
    if action == "confirm":
        return ok(svc.confirm_match(user.id, mid))
    if action == "cancel":
        svc.cancel_match(user.id, mid); return ok()
    if action == "complete":
        svc.complete_match(user.id, mid); return ok()
    raise AppError("Unknown action.", 404, "not_found")


@router.get("/matches/{mid}/partner", summary="Partner details; phone & room only after both confirm")
async def partner(mid: str, user: CurrentUser = Depends(verified_user)):
    return ok(svc.partner(user.id, mid))


class MessageIn(BaseModel):
    body: str = Field(min_length=1, max_length=2000)


@router.post("/conversations/{cid}/messages")
async def send(cid: str, body: MessageIn, user: CurrentUser = Depends(rate_limit("msg", 40))):
    return ok(svc.send_message(user.id, cid, body.body))


@router.post("/conversations/{cid}/read")
async def read(cid: str, user: CurrentUser = Depends(current_user)):
    svc.mark_read(user.id, cid); return ok()
