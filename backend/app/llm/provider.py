"""Replaceable LLM provider. Any OpenAI-compatible API works (xAI Grok by default).

Configure with LLM_BASE_URL / LLM_MODEL / GROK_API_KEY (or LLM_API_KEY).
The key is never logged.
"""
from __future__ import annotations

import logging

import httpx

from app.core.config import get_settings

log = logging.getLogger("hostelswap.llm")


class LLMUnavailable(Exception):
    """Raised when the provider is missing, expired, rate limited or down."""


class LLMProvider:
    def __init__(self) -> None:
        self.s = get_settings()

    @property
    def available(self) -> bool:
        return self.s.llm_configured

    def chat(self, messages: list[dict], temperature: float = 0.2, max_tokens: int = 700) -> str:
        if not self.available:
            raise LLMUnavailable("No LLM API key configured")
        try:
            r = httpx.post(
                f"{self.s.llm_base_url.rstrip('/')}/chat/completions",
                headers={"Authorization": f"Bearer {self.s.llm_api_key}"},
                json={"model": self.s.llm_model, "messages": messages,
                      "temperature": temperature, "max_tokens": max_tokens},
                timeout=self.s.llm_timeout_s,
            )
        except httpx.HTTPError as e:
            log.warning("LLM network error: %s", type(e).__name__)
            raise LLMUnavailable("LLM network error") from None
        if r.status_code in (401, 403):
            log.warning("LLM auth rejected (status %s) – key missing/expired", r.status_code)
            raise LLMUnavailable("LLM key rejected or expired")
        if r.status_code == 429:
            raise LLMUnavailable("LLM rate limited")
        if r.status_code >= 400:
            log.warning("LLM error status %s", r.status_code)
            raise LLMUnavailable(f"LLM error {r.status_code}")
        try:
            return r.json()["choices"][0]["message"]["content"].strip()
        except Exception:
            raise LLMUnavailable("Malformed LLM response") from None


_provider: LLMProvider | None = None


def get_llm() -> LLMProvider:
    global _provider
    if _provider is None:
        _provider = LLMProvider()
    return _provider
