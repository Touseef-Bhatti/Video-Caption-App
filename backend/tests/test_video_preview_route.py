from types import SimpleNamespace
from unittest.mock import AsyncMock

import pytest
from fastapi import HTTPException

from routes import video_routes


@pytest.mark.asyncio
async def test_preview_url_uses_one_owned_video_lookup_and_returns_expiry(monkeypatch):
    video = SimpleNamespace(storage_key="uploads/source.mp4", width=1080, height=1920)
    db = SimpleNamespace(scalar=AsyncMock(return_value=video))
    sign = lambda key, expires_seconds: f"https://r2.example/{key}?ttl={expires_seconds}"
    monkeypatch.setattr(video_routes.storage_service, "signed_download_url", sign)

    result = await video_routes.get_video_preview_url("project-1", "user-1", db)

    db.scalar.assert_awaited_once()
    assert "projects.user_id" in str(db.scalar.await_args.args[0])
    assert result == {
        "preview_url": "https://r2.example/uploads/source.mp4?ttl=3600",
        "expires_in_seconds": 3600,
        "width": 1080,
        "height": 1920,
    }


@pytest.mark.asyncio
async def test_preview_url_hides_missing_or_unowned_projects(monkeypatch):
    db = SimpleNamespace(scalar=AsyncMock(return_value=None))
    sign = AsyncMock()
    monkeypatch.setattr(video_routes.storage_service, "signed_download_url", sign)

    with pytest.raises(HTTPException) as error:
        await video_routes.get_video_preview_url("project-1", "other-user", db)

    assert error.value.status_code == 404
    sign.assert_not_awaited()
