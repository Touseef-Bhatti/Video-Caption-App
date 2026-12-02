"""Authenticated, read-only diagnostics for external services and render profiling."""

import asyncio
import os
import shutil
import tempfile
import httpx
import boto3
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession
from botocore.client import Config

from app.config import get_settings
from app.database import get_db
from app.security import get_current_user_id
from services.gemini_keys import post_gemini
from models.models import ProcessingJob, Project

router = APIRouter(prefix="/api/diagnostics", tags=["diagnostics"])


def _check(name: str, status: str, detail: str) -> dict[str, str]:
    return {"name": name, "status": status, "detail": detail}


async def _queue_checks(settings) -> list[dict[str, str]]:
    if settings.job_backend == "modal":
        def check_functions():
            import modal

            for name in ("process_video_job", "rerender_project_job"):
                name += settings.modal_function_suffix
                modal.Function.from_name(settings.modal_app_name, name).hydrate()
        try:
            await asyncio.to_thread(check_functions)
            return [_check("Modal jobs", "ok", "Processing and rendering functions are deployed.")]
        except Exception:
            return [_check("Modal jobs", "error", "Could not find the deployed processing and rendering functions.")]

    from redis.asyncio import Redis
    from workers.celery_app import celery_app

    client = Redis.from_url(settings.celery_broker_url, socket_connect_timeout=3, socket_timeout=3)
    try:
        await client.ping()
    except Exception:
        return [_check("Redis broker", "error", "Cannot reach the configured Celery broker."),
                _check("Celery worker", "blocked", "Cannot check workers until Redis is available.")]
    finally:
        await client.aclose()
    checks = [_check("Redis broker", "ok", "Connected and responding.")]
    try:
        replies = await asyncio.to_thread(celery_app.control.ping, timeout=2)
        count = len(replies or [])
        checks.append(_check("Celery worker", "ok" if count else "error",
                             f"{count} worker(s) responding." if count else "No Celery workers are responding."))
    except Exception:
        checks.append(_check("Celery worker", "error", "Could not contact a Celery worker."))
    return checks


@router.get("/system")
async def get_system_diagnostics(
    _user_id: str = Depends(get_current_user_id),
    db: AsyncSession = Depends(get_db),
) -> dict:
    """Check production dependencies without exposing secrets or changing state."""
    settings = get_settings()
    checks: list[dict[str, str]] = []

    try:
        await db.execute(text("SELECT 1"))
        checks.append(_check("Database", "ok", "Connected and responding."))
    except Exception:
        checks.append(_check("Database", "error", "Could not connect to the database."))

    checks.extend(await _queue_checks(settings))

    if settings.storage_provider == "modal":
        from services import storage_service

        volume_ready = storage_service.storage_status()
        checks.append(_check(
            "Video storage",
            "ok" if volume_ready else "error",
            "Modal Volume is mounted and writable." if volume_ready
            else "Modal Volume is not mounted or is not writable.",
        ))
    elif settings.storage_bucket and settings.storage_access_key and settings.storage_secret_key:
        def check_bucket() -> None:
            client = boto3.client(
                "s3",
                region_name=settings.storage_region,
                endpoint_url=settings.storage_endpoint_url or None,
                aws_access_key_id=settings.storage_access_key,
                aws_secret_access_key=settings.storage_secret_key,
                config=Config(
                    signature_version="s3v4",
                    connect_timeout=3,
                    read_timeout=3,
                    retries={"max_attempts": 1},
                ),
            )
            client.head_bucket(Bucket=settings.storage_bucket)

        try:
            await asyncio.to_thread(check_bucket)
            checks.append(_check("Video storage", "ok", "Bucket is reachable."))
        except Exception:
            checks.append(_check("Video storage", "error", "Bucket is not reachable with the current settings."))
    else:
        checks.append(_check("Video storage", "error", "Storage credentials or bucket are not configured."))

    ffmpeg_installed = shutil.which("ffmpeg") is not None
    checks.append(
        _check(
            "FFmpeg",
            "ok" if ffmpeg_installed else "error",
            "Installed." if ffmpeg_installed else "Not found in the backend container.",
        )
    )

    try:
        os.makedirs(settings.temp_storage_dir, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=settings.temp_storage_dir, delete=True):
            pass
        checks.append(_check("Temporary disk", "ok", "Writable."))
    except Exception:
        checks.append(_check("Temporary disk", "error", "Configured temporary directory is not writable."))

    # Linux cgroup memory is the container limit; do not expose paths or env values.
    try:
        with open("/sys/fs/cgroup/memory.current", encoding="utf-8") as current_file:
            used = int(current_file.read().strip())
        with open("/sys/fs/cgroup/memory.max", encoding="utf-8") as limit_file:
            raw_limit = limit_file.read().strip()
        if raw_limit != "max":
            limit = int(raw_limit)
            percent = round(used * 100 / limit)
            status = "warning" if percent >= 85 else "ok"
            checks.append(_check("Container memory", status, f"{percent}% of the container memory limit is in use."))
    except (OSError, ValueError):
        pass

    return {"checks": checks}


@router.get("/gemini")
async def test_gemini():
    """Run a Gemini probe without returning its API key."""
    settings = get_settings()

    url = (
        "https://generativelanguage.googleapis.com/v1beta/models/"
        f"{settings.gemini_model}:generateContent"
    )
    payload = {"contents": [{"parts": [{"text": "Reply with exactly OK"}]}]}

    started = asyncio.get_running_loop().time()
    try:
        async with httpx.AsyncClient(timeout=httpx.Timeout(20, connect=5)) as client:
            response = await post_gemini(
                client,
                url,
                json=payload,
                settings=settings,
            )
    except httpx.TimeoutException as exc:
        return JSONResponse(status_code=504, content={
            "ok": False,
            "http_status": 504,
            "model": settings.gemini_model,
            "api_key_configured": bool(settings.gemini_api_key or settings.gemini_api_key_2),
            "response_text": "",
            "error": "Gemini request timed out.",
            "diagnostics": {
                "stage": "backend_to_gemini",
                "type": type(exc).__name__,
                "message": "The backend timed out waiting for Google's Gemini API.",
                "elapsed_ms": round((asyncio.get_running_loop().time() - started) * 1000),
                "hint": "Check Gemini service availability and retry. The API key was not returned.",
            },
        })
    except httpx.RequestError as exc:
        return JSONResponse(status_code=502, content={
            "ok": False,
            "http_status": 502,
            "model": settings.gemini_model,
            "api_key_configured": bool(settings.gemini_api_key or settings.gemini_api_key_2),
            "response_text": "",
            "error": "Could not connect to Gemini.",
            "diagnostics": {
                "stage": "backend_to_gemini",
                "type": type(exc).__name__,
                "message": "The backend could not connect to Google's Gemini API.",
                "detail": str(exc)[:300],
                "elapsed_ms": round((asyncio.get_running_loop().time() - started) * 1000),
                "hint": "Check backend outbound internet access, DNS, TLS, and Gemini API availability.",
            },
        })

    try:
        body = response.json()
    except ValueError:
        body = {}

    error = body.get("error", {}) if isinstance(body, dict) else {}
    text = ""
    if response.is_success:
        candidates = body.get("candidates", [])
        if candidates:
            text = candidates[0].get("content", {}).get("parts", [{}])[0].get("text", "")

    error_message = error.get("message", "") if isinstance(error, dict) else ""
    provider_body_excerpt = response.text[:1200]
    for api_key in (settings.gemini_api_key, settings.gemini_api_key_2):
        if api_key:
            error_message = str(error_message).replace(api_key, "[REDACTED]")
            provider_body_excerpt = provider_body_excerpt.replace(api_key, "[REDACTED]")
    error_status = error.get("status") if isinstance(error, dict) else None
    error_code = error.get("code") if isinstance(error, dict) else None
    hint = "Gemini accepted the diagnostic request." if response.is_success else (
        "Check the configured Gemini model and API access." if response.status_code in (400, 401, 403, 404)
        else "Gemini is rate limiting this project; wait before retrying." if response.status_code == 429
        else "Gemini is temporarily unavailable; retry after a short delay." if response.status_code >= 500
        else "Review the provider status and error details below."
    )
    result = {
        "ok": response.is_success,
        "http_status": response.status_code,
        "model": settings.gemini_model,
        "api_key_configured": bool(settings.gemini_api_key or settings.gemini_api_key_2),
        "response_text": text,
        "error": "" if response.is_success else (error_message or f"Gemini returned HTTP {response.status_code}."),
    }
    if not response.is_success:
        result["diagnostics"] = {
            "stage": "gemini_provider_response",
            "elapsed_ms": round((asyncio.get_running_loop().time() - started) * 1000),
            "provider_status": error_status,
            "provider_code": error_code,
            "provider_response_excerpt": provider_body_excerpt,
            "request_id": response.headers.get("x-request-id") or response.headers.get("x-goog-request-id"),
            "hint": hint,
        }
    return result


@router.get("/jobs/{job_id}/render")
async def get_render_diagnostics(
    job_id: str,
    user_id: str = Depends(get_current_user_id),
    db: AsyncSession = Depends(get_db),
) -> dict:
    """Return detailed timing for the authenticated owner of a render job."""
    job = await db.get(ProcessingJob, job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found.")
    project = await db.get(Project, job.project_id)
    if not project or project.user_id != user_id:
        raise HTTPException(status_code=404, detail="Job not found.")
    return {
        "job_id": job.id,
        "project_id": job.project_id,
        "status": job.status.value if hasattr(job.status, "value") else str(job.status),
        "diagnostics": job.render_diagnostics or {},
    }
