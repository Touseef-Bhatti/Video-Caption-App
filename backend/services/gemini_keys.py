"""Process-local round-robin selection and failover for Gemini API keys."""

import threading
from typing import Any

import httpx

from app.config import Settings, get_settings

_lock = threading.Lock()
_next_key_index = 0


def ordered_gemini_api_keys(settings: Settings | None = None) -> list[str]:
    """Return keys starting with the next round-robin key, without duplicates."""
    global _next_key_index

    settings = settings or get_settings()
    keys = list(dict.fromkeys(
        key.strip()
        for key in (settings.gemini_api_key, settings.gemini_api_key_2)
        if key and key.strip()
    ))
    if not keys:
        return []

    with _lock:
        start = _next_key_index % len(keys)
        _next_key_index = (start + 1) % len(keys)

    return keys[start:] + keys[:start]


async def post_gemini(
    client: httpx.AsyncClient,
    url: str,
    *,
    settings: Settings | None = None,
    **request_kwargs: Any,
) -> httpx.Response:
    """Send one Gemini request, alternating its first key and failing over."""
    keys = ordered_gemini_api_keys(settings)
    if not keys:
        raise RuntimeError("No Gemini API keys are configured")

    headers = dict(request_kwargs.pop("headers", {}) or {})
    last_response: httpx.Response | None = None
    last_error: httpx.RequestError | None = None
    for key in keys:
        try:
            response = await client.post(
                url,
                headers={**headers, "x-goog-api-key": key},
                **request_kwargs,
            )
        except httpx.RequestError as exc:
            last_error = exc
            continue

        if response.is_success:
            return response
        last_response = response

    if last_response is not None:
        return last_response
    if last_error is not None:
        raise last_error
    raise RuntimeError("Gemini request failed without a provider response")
