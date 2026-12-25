"""Environment-based configuration. Secrets are only ever read from env/.env."""
from __future__ import annotations

import os
from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parents[2]
load_dotenv(BASE_DIR / ".env")


def _env(name: str, default: str = "") -> str:
    return os.getenv(name, default).strip()


@dataclass(frozen=True)
class Settings:
    env: str = _env("APP_ENV", "development")
    # Supabase
    supabase_url: str = _env("SUPABASE_URL")
    supabase_anon_key: str = _env("SUPABASE_ANON_KEY")
    supabase_service_role_key: str = _env("SUPABASE_SERVICE_ROLE_KEY")
    # LLM (OpenAI-compatible; defaults to xAI Grok)
    llm_provider: str = _env("LLM_PROVIDER", "grok")
    llm_api_key: str = _env("GROK_API_KEY") or _env("LLM_API_KEY")
    llm_base_url: str = _env("LLM_BASE_URL", "https://api.x.ai/v1")
    llm_model: str = _env("LLM_MODEL", "grok-4-fast")
    llm_timeout_s: float = float(_env("LLM_TIMEOUT_S", "45"))
    # RAG
    embedding_model: str = _env("EMBEDDING_MODEL", "sentence-transformers/all-MiniLM-L6-v2")
    chroma_path: str = _env("CHROMA_PATH", str(BASE_DIR / "data" / "chroma"))
    corpus_dir: str = _env("CORPUS_DIR", str(BASE_DIR / "data" / "corpus"))
    sources_file: str = _env("RAG_SOURCES_FILE", str(BASE_DIR / "app" / "rag" / "sources.json"))
    collection: str = _env("RAG_COLLECTION", "lpu_hostel_policies_v2")
    top_k: int = int(_env("RAG_TOP_K", "6"))
    min_relevance: float = float(_env("RAG_MIN_RELEVANCE", "0.30"))
    # API
    cors_origins: list[str] = field(default_factory=lambda: [o for o in _env("CORS_ORIGINS", "").split(",") if o])
    rate_limit_per_min: int = int(_env("RATE_LIMIT_PER_MIN", "30"))
    admin_token: str = _env("ADMIN_TOKEN")

    @property
    def llm_configured(self) -> bool:
        return bool(self.llm_api_key)

    @property
    def supabase_configured(self) -> bool:
        return bool(self.supabase_url and self.supabase_anon_key)


@lru_cache
def get_settings() -> Settings:
    return Settings()
