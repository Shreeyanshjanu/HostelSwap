"""HostelSwap API – FastAPI entrypoint.

Run: uvicorn app.main:app --host 0.0.0.0 --port 8000
Docs: http://localhost:8000/docs
"""
from __future__ import annotations

import logging
from contextlib import asynccontextmanager
from datetime import datetime, timezone

from apscheduler.schedulers.background import BackgroundScheduler
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core import errors, firebase
from app.core.config import get_settings
from app.core.errors import ok
from app.rag import store
from app.routers import assistant, swaps
from app.services import swaps as swaps_svc

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("hostelswap")
for noisy in ("httpx", "httpcore", "chromadb", "sentence_transformers"):
    logging.getLogger(noisy).setLevel(logging.WARNING)


def expire_job():
    if not firebase.configured():
        return
    try:
        n = swaps_svc.expire_requests()
        if n:
            log.info("expired %s requests", n)
    except Exception as e:
        log.warning("expiry job failed: %s", e)


@asynccontextmanager
async def lifespan(_: FastAPI):
    sched = BackgroundScheduler()
    sched.add_job(expire_job, "interval", minutes=15, id="expire", next_run_time=datetime.now())
    sched.start()
    try:
        store.embedder()  # warm up the embedding model
    except Exception as e:
        log.warning("embedding model warm-up failed: %s", e)
    s = get_settings()
    if firebase.configured():
        try:
            swaps_svc.seed_hostels()
        except Exception as e:
            log.warning("hostel seed failed: %s", e)
    log.info("HostelSwap API up | firebase=%s llm=%s chunks=%s",
             firebase.configured(), s.llm_configured, store.count())
    yield
    sched.shutdown(wait=False)


app = FastAPI(title="HostelSwap API", version="2.0.0", lifespan=lifespan,
              description="Room-swap coordination and LPU hostel-policy assistant. "
                          "HostelSwap does not approve or execute official hostel allocation changes.")
errors.install(app)
app.add_middleware(CORSMiddleware, allow_origins=get_settings().cors_origins or ["*"],
                   allow_credentials=False, allow_methods=["GET", "POST", "PATCH", "DELETE"], allow_headers=["Authorization", "Content-Type"])
app.include_router(assistant.router)
app.include_router(swaps.router)


@app.get("/health", tags=["health"])
async def health():
    s = get_settings()
    return ok({"status": "healthy", "time": datetime.now(timezone.utc).isoformat(),
               "firebase": firebase.configured(), "llm": s.llm_configured, "kb_chunks": store.count()})
