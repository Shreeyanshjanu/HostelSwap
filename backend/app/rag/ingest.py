"""Ingestion pipeline: discover -> download -> extract -> clean -> chunk -> embed -> store.

Run:  python -m app.rag.ingest            (incremental; re-indexes changed sources)
      python -m app.rag.ingest --force    (rebuild everything)

Every chunk keeps: source_id, title, url, page, official flag, content hash.
Downloaded files are cached under data/corpus/ so the index can be rebuilt offline.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import logging
import re
import sys
from pathlib import Path

import httpx
from bs4 import BeautifulSoup
from pypdf import PdfReader

from app.core.config import get_settings
from app.rag import store

log = logging.getLogger("hostelswap.ingest")
UA = {"User-Agent": "Mozilla/5.0 (HostelSwap policy indexer; student project)"}
MAX_BYTES = 25 * 1024 * 1024  # safe file processing: cap downloads at 25 MB
CHUNK_CHARS, OVERLAP = 1100, 180


def load_sources() -> list[dict]:
    return json.loads(Path(get_settings().sources_file).read_text(encoding="utf-8-sig"))["sources"]


def download(src: dict) -> bytes | None:
    cache = Path(get_settings().corpus_dir) / f"{src['id']}.{ 'pdf' if src['type']=='pdf' else 'html'}"
    cache.parent.mkdir(parents=True, exist_ok=True)
    try:
        with httpx.stream("GET", src["url"], headers=UA, timeout=httpx.Timeout(30, read=180), follow_redirects=True) as r:
            r.raise_for_status()
            ctype = r.headers.get("content-type", "")
            if src["type"] == "pdf" and "pdf" not in ctype and "octet" not in ctype:
                raise ValueError(f"unexpected content-type {ctype}")
            buf = io.BytesIO()
            for part in r.iter_bytes():
                buf.write(part)
                if buf.tell() > MAX_BYTES:
                    raise ValueError("file too large")
        data = buf.getvalue()
        cache.write_bytes(data)
        return data
    except Exception as e:
        log.warning("download failed for %s: %s", src["id"], e)
        if cache.exists():
            log.info("using cached copy for %s", src["id"])
            return cache.read_bytes()
        return None


def clean(text: str) -> str:
    text = text.replace("\u00a0", " ").replace("\u2019", "'").replace("\ufffd", "-")
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n\s*\n+", "\n\n", text)
    text = re.sub(r"(?m)^\s*(Page \d+|E&OE\s*\d*)\s*$", "", text)
    return text.strip()


def extract(src: dict, data: bytes) -> list[tuple[int | None, str]]:
    """Return a list of (page_number, text)."""
    if src["type"] == "pdf":
        reader = PdfReader(io.BytesIO(data))
        pages = []
        for i, p in enumerate(reader.pages[: src.get("max_pages", 200)]):
            try:
                pages.append((i + 1, clean(p.extract_text() or "")))
            except Exception:
                continue
        return [p for p in pages if len(p[1]) > 40]
    soup = BeautifulSoup(data, "html.parser")
    for tag in soup(["script", "style", "noscript", "header", "footer", "nav", "form", "iframe", "svg"]):
        tag.decompose()
    main = soup.find("main") or soup.find("article") or soup.body or soup
    blocks = []
    for el in main.find_all(["h1", "h2", "h3", "h4", "p", "li", "td", "th"]):
        t = el.get_text(" ", strip=True)
        if len(t) > 2:
            blocks.append(("\n## " + t) if el.name in ("h1", "h2", "h3", "h4") else t)
    text = clean("\n".join(dict.fromkeys(blocks)))  # de-duplicate repeated nav blocks
    # Drop admission-call boilerplate from LPU pages.
    text = re.sub(r"(?is)talk to an admissions advisor.*?8\.00 P\.M", "", text)
    return [(None, text)] if len(text) > 80 else []


def chunk(text: str) -> list[str]:
    paras = [p.strip() for p in re.split(r"\n{2,}|(?<=\.)\n", text) if p.strip()]
    chunks, cur = [], ""
    for p in paras:
        if len(cur) + len(p) + 1 <= CHUNK_CHARS:
            cur = f"{cur}\n{p}" if cur else p
            continue
        if cur:
            chunks.append(cur)
        while len(p) > CHUNK_CHARS:  # hard-split long paragraphs at sentence boundaries
            cut = p.rfind(". ", 0, CHUNK_CHARS)
            cut = cut + 1 if cut > CHUNK_CHARS // 2 else CHUNK_CHARS
            chunks.append(p[:cut])
            p = p[max(0, cut - OVERLAP):]
        cur = (chunks[-1][-OVERLAP:] + "\n" + p) if chunks else p
    if cur:
        chunks.append(cur)
    return [c for c in chunks if len(c) > 60]


def ingest(force: bool = False, only: str | None = None) -> dict:
    import numpy as np
    old_vecs, old_chunks = store.all_chunks()
    keep = {}  # source_id -> (chunks, vecs) carried over unchanged
    for idx, c in enumerate(old_chunks):
        keep.setdefault(c["meta"]["source_id"], ([], []))
        keep[c["meta"]["source_id"]][0].append(c)
        keep[c["meta"]["source_id"]][1].append(old_vecs[idx])
    report = {"indexed": [], "skipped": [], "failed": []}
    sources = load_sources()
    out_chunks, out_vecs = [], []
    for src in sources:
        prev = keep.get(src["id"])
        if only and src["id"] != only:
            if prev:
                out_chunks += prev[0]; out_vecs += prev[1]
            continue
        data = download(src)
        if not data:
            report["failed"].append(src["id"])
            if prev:
                out_chunks += prev[0]; out_vecs += prev[1]
            continue
        digest = hashlib.sha256(data).hexdigest()[:16]
        if not force and prev and prev[0][0]["meta"].get("hash") == digest:
            report["skipped"].append(src["id"])
            out_chunks += prev[0]; out_vecs += prev[1]
            continue
        try:
            pages = extract(src, data)
        except Exception as e:
            log.warning("extract failed for %s: %s", src["id"], e)
            report["failed"].append(src["id"])
            continue
        docs = []
        for page, text in pages:
            for j, c in enumerate(chunk(text)):
                docs.append({"id": f"{src['id']}:{page or 0}:{j}", "text": c,
                             "meta": {"source_id": src["id"], "title": src["title"], "url": src["url"], "page": page or 0,
                                      "official": bool(src.get("official")), "hash": digest, "note": src.get("note", "")}})
        if not docs:
            report["failed"].append(src["id"])
            continue
        vecs = store.embed([d["text"] for d in docs])
        out_chunks += docs; out_vecs += list(vecs)
        report["indexed"].append({"id": src["id"], "chunks": len(docs), "pages": len(pages)})
        log.info("indexed %s: %d chunks", src["id"], len(docs))
    store.save(out_chunks, np.array(out_vecs, dtype=np.float32) if out_vecs else np.zeros((0, 384), dtype=np.float32))
    report["total_chunks"] = len(out_chunks)
    return report

if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--only")
    a = ap.parse_args()
    print(json.dumps(ingest(a.force, a.only), indent=2))
    sys.exit(0)
