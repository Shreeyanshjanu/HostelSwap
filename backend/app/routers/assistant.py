from __future__ import annotations

from typing import Literal

from fastapi import APIRouter, Depends, Header
from pydantic import BaseModel, Field

from app.core.config import get_settings
from app.core.errors import AppError, ok
from app.core.security import CurrentUser, rate_limit
from app.llm.provider import get_llm
from app.rag import assistant, store

router = APIRouter(prefix="/v1/assistant", tags=["assistant"])


class Turn(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=4000)


class AskBody(BaseModel):
    question: str = Field(min_length=2, max_length=800)
    history: list[Turn] = Field(default_factory=list, max_length=12)


@router.post("/ask", summary="Ask the LPU hostel-policy assistant (RAG, cited)")
async def ask(body: AskBody, user: CurrentUser = Depends(rate_limit("assistant", 20))):
    return ok(assistant.answer(body.question, [t.model_dump() for t in body.history]))


@router.get("/status", summary="Knowledge base and model status")
async def status():
    s = get_settings()
    return ok({"chunks": store.count(), "llm_configured": get_llm().available,
               "llm_provider": s.llm_provider, "llm_model": s.llm_model})


@router.post("/reindex", summary="Re-run document ingestion (admin)")
async def reindex(force: bool = False, x_admin_token: str | None = Header(default=None)):
    s = get_settings()
    if not s.admin_token or x_admin_token != s.admin_token:
        raise AppError("Admin token required.", 403, "forbidden")
    from app.rag.ingest import ingest
    return ok(ingest(force=force))
