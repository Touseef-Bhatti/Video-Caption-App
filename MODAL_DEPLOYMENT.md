# Deploy the backend on Modal and the frontend on Cloudflare Pages

Modal hosts FastAPI, transcription workers, video export workers, and scheduled
cleanup. Cloudflare Pages hosts the HTML/CSS/JavaScript public and account pages,
plus the Flutter editing workspace. Keep the existing PostgreSQL database and
Gemini API; private video files and resumable upload chunks live in a Modal
Volume. Local Docker Compose runs
FastAPI, Celery workers, Redis, and Celery Beat together for a repeatable local
baseline.

Frontend: [video-caption-app.pages.dev](https://video-caption-app.pages.dev/).
Backend API: `https://touseef12345bhatti--video-caption-app-web-ap-south.ap-south.modal.run`.
Manage it in the [Modal deployment dashboard](https://modal.com/apps/touseef12345bhatti/main/deployed/video-caption-app).
The backend health endpoint is `https://touseef12345bhatti--video-caption-app-web-ap-south.ap-south.modal.run/api/health`.

## Configure Cloudflare Pages

Set the Pages project root to `/` and use these build settings:

| Setting | Value |
|---|---|
| Build command | `bash scripts/build_cloudflare_pages.sh` |
| Build output directory | `frontend/build/web` |
| Pages runtime variable | `BACKEND_ORIGIN=https://touseef12345bhatti--video-caption-app-web-ap-south.ap-south.modal.run` |

The Pages build creates the HTML/CSS/JavaScript public and account pages and
builds the Flutter editing workspace under `/workspace/`. The Pages Worker
proxies `/api/*` to `BACKEND_ORIGIN`, keeping browser API requests same-origin
so the HttpOnly session cookie works. Set `BACKEND_ORIGIN` as a Pages Worker
runtime variable under Settings > Variables and Secrets, then deploy. Keep the Pages origin in Modal's
`CORS_ALLOWED_ORIGINS`/`FRONTEND_URL` configuration.

## Deploy from PowerShell

Run from the repository root with Python 3.12 installed:

```powershell
python -m venv .venv-modal
.\.venv-modal\Scripts\python.exe -m pip install -r requirements-modal.txt
.\.venv-modal\Scripts\python.exe -m modal token new
.\deploy_modal.ps1
```

Finish Modal's browser login before running the deployment script. GPU use
requires a valid payment method in Modal. The script uploads `backend/.env`
to the private `caption-app-config` Modal Secret, runs existing Alembic
migrations once, and deploys `modal_app.py`. It prints the public web URL.
The Modal endpoint serves `/api/*`; Cloudflare Pages serves the public pages
and Flutter workspace. For a different frontend domain, set `FRONTEND_URL` in
the Modal secret and redeploy. Build native mobile apps with
`--dart-define=API_BASE_URL=<the Modal web URL>`.

Ensure `backend/.env` contains reachable production values for `DATABASE_URL`,
`JWT_SECRET`, `GEMINI_API_KEY`, `GEMINI_MODEL`, and `STORAGE_*`. A localhost
database or a Docker Compose hostname such as `postgres` will not be reachable
from Modal. Preserve the existing JWT secret to keep issued login tokens valid.
The deployment migrates this app's `uploads/`, `exports/`, and `upload-chunks/`
objects from the configured S3-compatible bucket (including Cloudflare R2)
into the `caption-app-media` Modal Volume before deploying the new app. Keep the old
`STORAGE_*` bucket credentials configured for this first deployment. Migration
is resumable, checks every copied file size, and records completion in the
Volume. The old bucket is left untouched so you can verify the app before
removing its credentials or data.

Secrets are excluded from the container build. Modal overrides the old hosting
settings `ENVIRONMENT`, `JOB_BACKEND`, `CHUNK_STORAGE_BACKEND`,
`STORAGE_PROVIDER=modal`, `MODAL_STORAGE_PATH`, and `TEMP_STORAGE_DIR`. The API
discovers its Modal URL for password reset links
and browser access. For a custom domain, configure it in Modal and include
`PUBLIC_APP_URL=https://your-domain` in the secret before redeploying.

## Runtime layout

| Function | Resources | Purpose |
|---|---|---|
| `web` | 1 CPU core, 2 GiB, at most 2 containers | Flutter files and FastAPI |
| `process_video_job-worker` | 1 CPU core, 2 GiB, at most 4 containers | Audio extraction and Gemini transcription |
| `rerender_project_job-worker` | T4/L4/A10 selected by export profile, 4 CPU cores, 8 GiB, 30-minute timeout, at most 1 container per GPU profile | Caption graphics, compositing, video encoding |
| `cleanup_expired_files` | Every 15 minutes | Expired upload chunks and interrupted job recovery |
| `migrate` | Explicit one-off command | Alembic migrations |
| `check_render_hardware` | Explicit one-off command | Actual NVENC encode smoke test |

Exports preserve the uploaded video's dimensions, frame rate, and original
audio stream. Caption frames remain at 15 fps on a layer capped at 720 px.
Low profiles prefer T4, medium profiles prefer L4, and 2K high-frame-rate or
4K profiles prefer A10; Modal falls back through compatible GPU types,
including T4 for high profiles when preferred GPUs are busy. The API
allows one active render per user, and each GPU profile is capped at one
container to bound aggregate GPU use.

## Run the full local Docker stack

Configure `backend/.env` with the Gemini and storage credentials needed by the
pipeline. The default Compose configuration uses its own PostgreSQL and Redis
containers, so local jobs do not write into the production database. Start all
services from PowerShell:

```powershell
.\run_docker_local.ps1
```

This Docker-only local workflow does not call Modal. The local Compose override
forces Celery jobs and local upload chunks even if `backend/.env` targets Modal.
The stack starts the API at `http://localhost:9001`, the frontend at
`http://localhost:9000`, transcription and render workers, Redis, and Celery
Beat. The frontend is compiled into its Nginx image before the container starts
and waits for the API health check. Restarting containers does not rebuild the
Flutter JavaScript in a live server. For hot reload during development, stop
the frontend container and run
`.\frontend\run_web.ps1 -ApiBaseUrl http://localhost:9001` separately.

For worker timing comparisons, submit the same input through the local Docker
stack and the Modal app and compare the pipeline stage durations recorded by
the application. Both paths call the same `workers.tasks` implementation, but
the local path queues through Redis/Celery while production dispatches Modal
functions directly. Queue startup, scheduler overhead, CPU allocation, and GPU
availability differ, so total wall time is not an apples-to-apples measurement
of the media pipeline alone. Compare stage durations and resource settings
separately from queue wait time.

CPU values are physical cores. The web service scales to zero; the first
request can take longer while its container starts. GPU workers only run for
render jobs and hardware checks. Concurrency caps bound simultaneous resource
usage; they are not a dollar spending limit.

Modal dispatch replaces Redis/Celery in deployed containers. The existing
`processing_jobs.celery_task_id` column stores Modal `fc-` call IDs to preserve
the database schema. Status polling and ownership checks keep using the database.
Cancellation records the database state before stopping the Modal call. Workers
check cancellation before beginning work. Startup of a web container never
marks separate workers as interrupted. Scheduled recovery checks Modal call
results before marking unfinished database jobs as failed.

Upload chunks, source videos, and exports are stored in the private Modal
Volume, so other API and worker containers can access them. Downloads use
short-lived signed URLs served by the API, including byte-range responses for
video preview and seeking. Containers use local disk while validating and
rendering files. Chunks are removed after completion or cancellation; inactive
upload sessions expire after the configured retention.

## Region and storage location

The web endpoint routes through Modal's `ap-south` input plane (Mumbai). The
processing and render workers compute in Mumbai but use Modal's default input
route: `.spawn()` is not supported for workers routed through `ap-south`. They
use the `-worker` function suffix so their routing can differ from the API and
existing `-ap-south` functions. Modal does not allow changing a function's
routing region after deployment. The Cloudflare Pages `BACKEND_ORIGIN` above
continues to point to the Mumbai API.

Modal currently stores durable Volume data in US object storage, even when the
app runs in Mumbai. Function payloads larger than 2 MiB also route through US
object storage. This moves compute and API routing nearer to the Mumbai
database; it does not relocate the Modal Volume. See [region selection](https://modal.com/docs/guide/region-selection)
and [data residency](https://modal.com/docs/guide/data-residency).

## GPU validation and CPU alternative

```powershell
.\.venv-modal\Scripts\python.exe -c "import json, modal; print(json.dumps(modal.Function.from_name('video-caption-app', 'check_render_hardware').remote(), indent=2))"
```

This command allocates an L4, A10, or T4 and incurs compute charges while it runs. It tests
an actual `h264_nvenc` encode, rather than assuming an encoder listed by FFmpeg
works. `CAPTION_VIDEO_ENCODER=auto` uses NVENC when this test succeeds and logs
a warning before falling back to `libx264` when it fails. Export diagnostics
record the selected encoder, preset, and quality controls. NVENC CQ and x264
CRF are different controls; equal numeric values do not establish equal quality.

Chromium still uses the existing software graphics path. Hardware video encoding
does not remove the per-frame screenshot cost or accelerate the Gemini API.
Benchmark total export time and visual quality before claiming a speed increase.

The default `-RenderGpu auto` prefers L4 and allows A10/T4 when L4 capacity is
unavailable. Use `-RenderGpu L4` to require L4, or deploy without a GPU:

```powershell
.\deploy_modal.ps1 -RenderGpu none
```

Use the same `MODAL_APP_NAME`, `MODAL_CONFIG_SECRET`, and `MODAL_RENDER_GPU`
environment variables for later manual Modal commands when using custom values.
Do not run `modal serve` against production data: dispatch looks up the deployed
app's worker functions. Deploy changes together with `modal deploy`.

## Verification

After deployment, open `/api/health`, register or sign in, upload a short video,
wait for captions, edit and save, export, and verify audio and caption appearance.
Also test upload resume, cancellation, and `/api/diagnostics/system` while signed
in. It reports Modal functions instead of requiring Redis. Production hides the
development-only Gemini and detailed rendering diagnostics endpoints.

References: [ASGI web apps](https://modal.com/docs/guide/webhooks),
[background jobs](https://modal.com/docs/guide/job-queue),
[GPU setup](https://modal.com/docs/guide/gpu),
[pricing](https://modal.com/pricing).
