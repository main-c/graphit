"""
Service de téléchargement basé sur yt-dlp.

Responsabilités :
  - Gérer le cycle de vie des jobs (création, suivi, fin/erreur)
  - Construire les options yt-dlp (format, qualité, post-processing)
  - Exécuter les téléchargements dans un ThreadPoolExecutor
  - Stocker les jobs/batches dans Redis (partagé entre replicas)
"""

from __future__ import annotations

import asyncio
import json
import logging
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path
from typing import Any, Optional

import redis as redis_lib
import yt_dlp

from app.core.config import settings
from app.schemas.media import AudioFormat, JobStatus, Quality
from app.utils.file_manager import sanitize_output_dir

logger = logging.getLogger(__name__)

# ══════════════════════════════════════════════════════════════════════════════
# Client Redis
# ══════════════════════════════════════════════════════════════════════════════

_redis: Optional[redis_lib.Redis] = None


def _r() -> redis_lib.Redis:
    global _redis
    if _redis is None:
        _redis = redis_lib.from_url(settings.REDIS_URL, decode_responses=True)
    return _redis


def _job_key(job_id: str) -> str:
    return f"job:{job_id}"


def _batch_key(batch_id: str) -> str:
    return f"batch:{batch_id}"


_JOB_TTL = settings.CLEANUP_AFTER_HOURS * 3600


def _save_job(job: dict[str, Any]) -> None:
    _r().setex(_job_key(job["job_id"]), _JOB_TTL, json.dumps(job, default=str))


def _load_job(job_id: str) -> Optional[dict[str, Any]]:
    raw = _r().get(_job_key(job_id))
    return json.loads(raw) if raw else None


def _patch_job(job_id: str, **fields: Any) -> None:
    """Lit le job, applique les champs, réécrit — safe car un seul thread par job."""
    job = _load_job(job_id)
    if job is None:
        return
    job.update(fields)
    _save_job(job)


# Pool de threads partagé — limite la concurrence selon MAX_CONCURRENT_DOWNLOADS
_executor = ThreadPoolExecutor(max_workers=settings.MAX_CONCURRENT_DOWNLOADS)


# ══════════════════════════════════════════════════════════════════════════════
# Mapping qualité → format yt-dlp
# ══════════════════════════════════════════════════════════════════════════════

_QUALITY_FORMAT: dict[Quality, str] = {
    Quality.BEST: (
        "bestvideo[ext=mp4]+bestaudio[ext=m4a]"
        "/bestvideo+bestaudio/best"
    ),
    Quality.P1080: (
        "bestvideo[height<=1080][ext=mp4]+bestaudio[ext=m4a]"
        "/bestvideo[height<=1080]+bestaudio"
        "/best[height<=1080]/best"
    ),
    Quality.P720: (
        "bestvideo[height<=720][ext=mp4]+bestaudio[ext=m4a]"
        "/bestvideo[height<=720]+bestaudio"
        "/best[height<=720]/best"
    ),
    Quality.P480: (
        "bestvideo[height<=480][ext=mp4]+bestaudio[ext=m4a]"
        "/bestvideo[height<=480]+bestaudio"
        "/best[height<=480]/best"
    ),
    Quality.AUDIO_ONLY: "bestaudio/best",
}

_AUDIO_POSTPROCESSORS: dict[AudioFormat, dict[str, str]] = {
    AudioFormat.MP3:  {"key": "FFmpegExtractAudio", "preferredcodec": "mp3",  "preferredquality": "192"},
    AudioFormat.AAC:  {"key": "FFmpegExtractAudio", "preferredcodec": "aac",  "preferredquality": "192"},
    AudioFormat.OPUS: {"key": "FFmpegExtractAudio", "preferredcodec": "opus"},
}


# ══════════════════════════════════════════════════════════════════════════════
# Helpers internes
# ══════════════════════════════════════════════════════════════════════════════

def _new_job(
    url: str,
    platform: str,
    device_id: Optional[str] = None,
    title: Optional[str] = None,
    thumbnail: Optional[str] = None,
) -> str:
    job_id = str(uuid.uuid4())
    _save_job({
        "job_id": job_id,
        "status": JobStatus.PENDING,
        "progress": 0.0,
        "speed": None,
        "eta": None,
        "file_path": None,
        "error_message": None,
        "created_at": datetime.utcnow().isoformat(),
        "url": url,
        "platform": platform,
        "title": title,
        "thumbnail": thumbnail,
        "device_id": device_id,
    })
    return job_id


def _fmt_speed(bps: Optional[float]) -> Optional[str]:
    if bps is None:
        return None
    if bps >= 1_000_000:
        return f"{bps / 1_000_000:.1f} MB/s"
    if bps >= 1_000:
        return f"{bps / 1_000:.1f} KB/s"
    return f"{bps:.0f} B/s"


def _make_progress_hook(job_id: str):
    def hook(d: dict[str, Any]) -> None:
        status = d.get("status")
        if status == "downloading":
            total = d.get("total_bytes") or d.get("total_bytes_estimate")
            downloaded = d.get("downloaded_bytes", 0)
            progress = round(downloaded / total * 100, 1) if total and total > 0 else 0.0
            eta = d.get("eta")
            _patch_job(job_id,
                       status=JobStatus.DOWNLOADING,
                       progress=progress,
                       speed=_fmt_speed(d.get("speed")),
                       eta=int(eta) if eta is not None else None)
        elif status == "finished":
            _patch_job(job_id, status=JobStatus.PROCESSING, progress=100.0, eta=0)
    return hook


def _build_ydl_opts(
    job_id: str,
    output_dir: Path,
    format_id: Optional[str],
    quality: Quality,
    extract_audio: bool,
    audio_format: AudioFormat,
) -> dict[str, Any]:
    if format_id:
        fmt = format_id
    elif extract_audio or quality == Quality.AUDIO_ONLY:
        fmt = _QUALITY_FORMAT[Quality.AUDIO_ONLY]
    else:
        fmt = _QUALITY_FORMAT[quality]

    outtmpl = str(output_dir / f"{job_id}_%(title)s.%(ext)s")

    opts: dict[str, Any] = {
        "format": fmt,
        "outtmpl": outtmpl,
        "progress_hooks": [_make_progress_hook(job_id)],
        "noplaylist": True,
        "ignoreerrors": False,
        "no_warnings": False,
        "max_filesize": settings.MAX_FILE_SIZE_MB * 1024 * 1024,
    }

    if not extract_audio and quality != Quality.AUDIO_ONLY:
        opts["merge_output_format"] = "mp4"

    if extract_audio or quality == Quality.AUDIO_ONLY:
        opts["writethumbnail"] = True
        opts["postprocessors"] = [
            _AUDIO_POSTPROCESSORS[audio_format].copy(),
            {"key": "EmbedThumbnail"},
            {"key": "FFmpegMetadata"},
        ]

    if settings.YTDLP_COOKIES_FILE:
        opts["cookiefile"] = settings.YTDLP_COOKIES_FILE
    if settings.YTDLP_COOKIES_FROM_BROWSER:
        opts["cookiesfrombrowser"] = (settings.YTDLP_COOKIES_FROM_BROWSER,)
    if settings.YTDLP_PROXY:
        opts["proxy"] = settings.YTDLP_PROXY
    if settings.YTDLP_USER_AGENT:
        opts["http_headers"] = {"User-Agent": settings.YTDLP_USER_AGENT}
    if settings.YTDLP_PO_TOKEN:
        opts["extractor_args"] = {"youtube": {"po_token": [settings.YTDLP_PO_TOKEN]}}
    if settings.FFMPEG_LOCATION:
        opts["ffmpeg_location"] = settings.FFMPEG_LOCATION

    return opts


def _run_download(job_id: str, url: str, ydl_opts: dict[str, Any]) -> None:
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(url, download=True)

        if info is None:
            raise ValueError("Impossible de récupérer les informations du média.")

        filepath: Optional[str] = None
        requested = info.get("requested_downloads") or []
        if requested:
            filepath = requested[0].get("filepath")
        if not filepath:
            filepath = info.get("filepath") or info.get("_filename")

        _patch_job(job_id,
                   status=JobStatus.DONE,
                   progress=100.0,
                   file_path=filepath if filepath and Path(filepath).exists() else None,
                   title=info.get("title"),
                   thumbnail=info.get("thumbnail"))
        logger.info("Job %s terminé → %s", job_id, filepath)

    except yt_dlp.utils.DownloadError as exc:
        msg = str(exc)
        logger.error("Job %s — DownloadError : %s", job_id, msg)
        _patch_job(job_id, status=JobStatus.ERROR,
                   error_message=f"Erreur de téléchargement : {msg}")

    except Exception as exc:
        logger.exception("Job %s — erreur inattendue", job_id)
        _patch_job(job_id, status=JobStatus.ERROR,
                   error_message=f"Erreur inattendue : {exc}")


def _extract_info_sync(url: str, ydl_opts: dict[str, Any]) -> dict[str, Any]:
    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        return ydl.extract_info(url, download=False)  # type: ignore[return-value]


# ══════════════════════════════════════════════════════════════════════════════
# API publique (appelée depuis les routers)
# ══════════════════════════════════════════════════════════════════════════════

async def get_media_info(url: str) -> dict[str, Any]:
    ydl_opts: dict[str, Any] = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "noplaylist": True,
    }
    if settings.YTDLP_COOKIES_FILE:
        ydl_opts["cookiefile"] = settings.YTDLP_COOKIES_FILE
    if settings.YTDLP_COOKIES_FROM_BROWSER:
        ydl_opts["cookiesfrombrowser"] = (settings.YTDLP_COOKIES_FROM_BROWSER,)
    if settings.YTDLP_PROXY:
        ydl_opts["proxy"] = settings.YTDLP_PROXY
    if settings.YTDLP_PO_TOKEN:
        ydl_opts["extractor_args"] = {"youtube": {"po_token": [settings.YTDLP_PO_TOKEN]}}

    loop = asyncio.get_running_loop()
    return await loop.run_in_executor(_executor, _extract_info_sync, url, ydl_opts)


async def get_playlist_info(url: str) -> dict[str, Any]:
    ydl_opts: dict[str, Any] = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": True,
        "noplaylist": False,
        "playlistend": 100,
        "ignoreerrors": True,
    }
    if settings.YTDLP_COOKIES_FILE:
        ydl_opts["cookiefile"] = settings.YTDLP_COOKIES_FILE
    if settings.YTDLP_PROXY:
        ydl_opts["proxy"] = settings.YTDLP_PROXY
    if settings.YTDLP_PO_TOKEN:
        ydl_opts["extractor_args"] = {"youtube": {"po_token": [settings.YTDLP_PO_TOKEN]}}

    loop = asyncio.get_running_loop()
    return await loop.run_in_executor(_executor, _extract_info_sync, url, ydl_opts)


async def start_download(
    url: str,
    platform: str,
    format_id: Optional[str],
    output_dir: Optional[str],
    quality: Quality,
    extract_audio: bool,
    audio_format: AudioFormat,
    device_id: Optional[str] = None,
    title: Optional[str] = None,
    thumbnail: Optional[str] = None,
) -> str:
    job_id = _new_job(url, platform, device_id=device_id, title=title, thumbnail=thumbnail)
    safe_dir = sanitize_output_dir(output_dir, job_id)
    ydl_opts = _build_ydl_opts(
        job_id=job_id,
        output_dir=safe_dir,
        format_id=format_id,
        quality=quality,
        extract_audio=extract_audio,
        audio_format=audio_format,
    )
    loop = asyncio.get_running_loop()
    loop.run_in_executor(_executor, _run_download, job_id, url, ydl_opts)
    return job_id


async def start_batch_download(
    items: list,
    platform: str,
    format_id: Optional[str],
    output_dir: Optional[str],
    quality: Quality,
    extract_audio: bool,
    audio_format: AudioFormat,
) -> tuple[str, list[str]]:
    batch_id = str(uuid.uuid4())
    job_ids: list[str] = []

    for item in items:
        jid = await start_download(
            url=item.url,
            platform=platform,
            format_id=format_id,
            output_dir=output_dir,
            quality=quality,
            extract_audio=extract_audio,
            audio_format=audio_format,
            title=item.title,
            thumbnail=item.thumbnail,
        )
        job_ids.append(jid)

    _r().setex(
        _batch_key(batch_id),
        _JOB_TTL,
        json.dumps({"batch_id": batch_id, "job_ids": job_ids,
                    "created_at": datetime.utcnow().isoformat()}),
    )
    return batch_id, job_ids


def get_job(job_id: str) -> Optional[dict[str, Any]]:
    return _load_job(job_id)


def get_batch(batch_id: str) -> Optional[dict[str, Any]]:
    raw = _r().get(_batch_key(batch_id))
    return json.loads(raw) if raw else None


def cleanup_old_jobs(max_age_hours: Optional[int] = None) -> int:
    # Redis gère l'expiration via TTL — rien à faire manuellement.
    return 0
