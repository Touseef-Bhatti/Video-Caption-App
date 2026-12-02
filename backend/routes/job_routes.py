import asyncio
import logging

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.security import get_current_user_id
from models.models import Caption, ProcessingJob, Project, Video, JobStatus
from schemas.schemas import JobStatusResponse
from workers.task_queue import cancel_task, submit_job
from workers.tasks import process_video_job

router = APIRouter(prefix="/api/jobs", tags=["jobs"])
projects_router = APIRouter(prefix="/api/projects", tags=["jobs"])


async def _get_owned_job(job_id: str, user_id: str, db: AsyncSession) -> ProcessingJob:
    job = await db.get(ProcessingJob, job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found.")
    project = await db.get(Project, job.project_id)
    if not project or project.user_id != user_id:
        raise HTTPException(status_code=404, detail="Job not found.")
    return job


@router.get("/{job_id}", response_model=JobStatusResponse)
async def get_job(job_id: str, user_id: str = Depends(get_current_user_id), db: AsyncSession = Depends(get_db)):
    job = await _get_owned_job(job_id, user_id, db)
    return JobStatusResponse(
        id=job.id, project_id=job.project_id, status=job.status, stage=job.stage,
        progress=job.progress, error=job.error, created_at=job.created_at,
    )


@router.post("/{job_id}/retry", response_model=JobStatusResponse)
async def retry_processing_job(
    job_id: str,
    user_id: str = Depends(get_current_user_id),
    db: AsyncSession = Depends(get_db),
):
    """Requeue a failed initial transcription without uploading the video again."""
    job = await db.scalar(
        select(ProcessingJob)
        .where(ProcessingJob.id == job_id)
        .with_for_update()
    )
    if not job:
        raise HTTPException(status_code=404, detail="Job not found.")
    project = await db.get(Project, job.project_id)
    if not project or project.user_id != user_id:
        raise HTTPException(status_code=404, detail="Job not found.")
    if job.status != JobStatus.failed:
        raise HTTPException(status_code=409, detail="Only failed caption jobs can be retried.")
    if job.render_snapshot is not None:
        raise HTTPException(status_code=409, detail="This job is not a caption-generation job.")
    has_caption = await db.scalar(
        select(Caption.id).where(Caption.project_id == project.id).limit(1)
    )
    has_video = await db.scalar(
        select(Video.id).where(Video.project_id == project.id).limit(1)
    )
    if has_caption or not has_video:
        raise HTTPException(status_code=409, detail="This video cannot be retried for caption generation.")

    job.status = JobStatus.queued
    job.stage = "Queued"
    job.progress = 0
    job.error = None
    job.celery_task_id = None
    project.status = "processing"
    await db.commit()

    try:
        await submit_job(process_video_job, job, db)
    except Exception as exc:
        logging.getLogger(__name__).exception("Could not retry caption job %s", job.id)
        raise HTTPException(
            status_code=503,
            detail="Could not restart caption generation right now. Please try again shortly.",
        ) from exc

    return JobStatusResponse(
        id=job.id, project_id=job.project_id, status=job.status, stage=job.stage,
        progress=job.progress, error=job.error, created_at=job.created_at,
    )


@router.post("/{job_id}/cancel", response_model=JobStatusResponse)
async def cancel_job(job_id: str, user_id: str = Depends(get_current_user_id), db: AsyncSession = Depends(get_db)):
    job = await _get_owned_job(job_id, user_id, db)
    if job.status in (JobStatus.completed, JobStatus.failed, JobStatus.cancelled):
        raise HTTPException(status_code=400, detail="This job has already finished and can't be cancelled.")

    # Persist cancellation first; workers also check it at stage boundaries
    # if the scheduler cannot immediately stop the remote call.
    job.status = JobStatus.cancelled
    job.stage = "Cancelled"
    await db.commit()
    if job.celery_task_id:
        try:
            await asyncio.to_thread(cancel_task, job.celery_task_id)
        except Exception:
            # Cooperative cancellation remains effective if the scheduler is down.
            logging.getLogger(__name__).exception("Could not stop task for job %s", job.id)
    return JobStatusResponse(
        id=job.id, project_id=job.project_id, status=job.status, stage=job.stage,
        progress=job.progress, error=job.error, created_at=job.created_at,
    )


@projects_router.get("/{project_id}/jobs/latest", response_model=JobStatusResponse)
async def get_latest_job_for_project(project_id: str, user_id: str = Depends(get_current_user_id), db: AsyncSession = Depends(get_db)):
    """Dashboard fix: a project alone doesn't tell the client which job to
    poll for progress, since a project can have had several jobs (original
    processing + any re-renders). Always returns the most recently created
    one so 'resume watching progress' has somewhere to point."""
    project = await db.get(Project, project_id)
    if not project or project.user_id != user_id:
        raise HTTPException(status_code=404, detail="Project not found.")
    job = await db.scalar(
        select(ProcessingJob).where(ProcessingJob.project_id == project_id).order_by(ProcessingJob.created_at.desc())
    )
    if not job:
        raise HTTPException(status_code=404, detail="No jobs found for this project yet.")
    return JobStatusResponse(
        id=job.id, project_id=job.project_id, status=job.status, stage=job.stage,
        progress=job.progress, error=job.error, created_at=job.created_at,
    )
