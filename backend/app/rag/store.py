"""Lightweight vector store: fastembed (ONNX, no PyTorch) + a NumPy index on disk.

Fits comfortably in a 512 MB container (Render free tier). The index lives in
backend/rag_index/ (embeddings.npy + chunks.json) and is committed to the repo,
so deployments don't need to re-download LPU documents.
"""
from __future__ import annotations

import json
import logging
import threading
from pathlib import Path

import numpy as np

from app.core.config import BASE_DIR, get_settings

log = logging.getLogger("hostelswap.rag")
INDEX_DIR = Path(BASE_DIR) / "rag_index"
_lock = threading.Lock()
_model = None
_vecs: np.ndarray | None = None
_chunks: list[dict] | None = None


def embedder():
    global _model
    with _lock:
        if _model is None:
            from fastembed import TextEmbedding
            _model = TextEmbedding(get_settings().embedding_model)
    return _model


def embed(texts: list[str]) -> np.ndarray:
    v = np.array(list(embedder().embed(texts)), dtype=np.float32)
    return v / np.linalg.norm(v, axis=1, keepdims=True).clip(min=1e-9)


def _load():
    global _vecs, _chunks
    if _chunks is None:
        try:
            _vecs = np.load(INDEX_DIR / "embeddings.npy")
            _chunks = json.loads((INDEX_DIR / "chunks.json").read_text(encoding="utf-8"))
        except FileNotFoundError:
            _vecs, _chunks = np.zeros((0, 384), dtype=np.float32), []
    return _vecs, _chunks


def save(chunks: list[dict], vecs: np.ndarray) -> None:
    global _vecs, _chunks
    INDEX_DIR.mkdir(parents=True, exist_ok=True)
    np.save(INDEX_DIR / "embeddings.npy", vecs.astype(np.float32))
    (INDEX_DIR / "chunks.json").write_text(json.dumps(chunks, ensure_ascii=False), encoding="utf-8")
    _vecs, _chunks = vecs, chunks


def all_chunks() -> tuple[np.ndarray, list[dict]]:
    return _load()


def count() -> int:
    return len(_load()[1])


def search(query: str, k: int) -> list[dict]:
    vecs, chunks = _load()
    if not chunks:
        return []
    scores = vecs @ embed([query])[0]
    top = np.argsort(-scores)[:k]
    return [{"text": chunks[i]["text"], "meta": chunks[i]["meta"], "score": round(float(scores[i]), 4)} for i in top]
