"""
Service de téléchargement basé sur yt-dlp.

Responsabilités :
  - Gérer le cycle de vie des jobs (création, suivi, fin/erreur)
  - Construire les options yt-dlp (format, qualité, post-processing)
  - Exécuter les téléchargements dans un ThreadPoolExecutor
  - Exposer le store de jobs/batches (dict en mémoire, Redis-ready)
"""

from __future__ import annotations

import asyncio
import logging
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Optional

import yt_dlp

from app.core.config import settings
from app.schemas.media import AudioFormat, JobStatus, Quality
from app.utils.file_manager import sanitize_output_dir

logger = logging.getLogger(__name__)

# ══════════════════════════════════════════════════════════════════════════════
# Stockage en mémoire
# Structure Redis-ready : remplacer par des appels redis.hset/hget pour scaler.
# ══════════════════════════════════════════════════════════════════════════════

# jobs[job_id] = dict avec les champs de JobStatusResponse
jobs: dict[str, dict[str, Any]] = {}

# batches[batch_id] = {"batch_id": str, "job_ids": list[str], "created_at": str}
batches: dict[str, dict[str, Any]] = {}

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

# Configurations ffmpeg pour l'extraction audio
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
    """Initialise un job en état PENDING et retourne son ID."""
    job_id = str(uuid.uuid4())
    jobs[job_id] = {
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
    }
    return job_id


def _fmt_speed(bps: Optional[float]) -> Optional[str]:
    """Formate une vitesse en bytes/s vers une chaîne lisible."""
    if bps is None:
        return None
    if bps >= 1_000_000:
        return f"{bps / 1_000_000:.1f} MB/s"
    if bps >= 1_000:
        return f"{bps / 1_000:.1f} KB/s"
    return f"{bps:.0f} B/s"


def _make_progress_hook(job_id: str):
    """
    Fabrique un hook de progression yt-dlp pour un job donné.
    Appelé depuis le thread de téléchargement → accès direct au dict partagé
    (safe en CPython pour les mutations simples de dict).
    """
    def hook(d: dict[str, Any]) -> None:
        status = d.get("status")

        if status == "downloading":
            jobs[job_id]["status"] = JobStatus.DOWNLOADING

            total = d.get("total_bytes") or d.get("total_bytes_estimate")
            downloaded = d.get("downloaded_bytes", 0)
            if total and total > 0:
                jobs[job_id]["progress"] = round(downloaded / total * 100, 1)

            jobs[job_id]["speed"] = _fmt_speed(d.get("speed"))
            eta = d.get("eta")
            if eta is not None:
                jobs[job_id]["eta"] = int(eta)

        elif status == "finished":
            # Le fichier brut est téléchargé ; ffmpeg (merge/conversion) démarre
            jobs[job_id]["status"] = JobStatus.PROCESSING
            jobs[job_id]["progress"] = 100.0
            jobs[job_id]["eta"] = 0

    return hook


def _build_ydl_opts(
    job_id: str,
    output_dir: Path,
    format_id: Optional[str],
    quality: Quality,
    extract_audio: bool,
    audio_format: AudioFormat,
) -> dict[str, Any]:
    """
    Construit le dictionnaire d'options pour YoutubeDL.
    - Sélectionne le format/qualité demandé
    - Configure le template de nom de fichier (job_id + titre)
    - Ajoute les post-processors audio si nécessaire
    - Injecte les options globales (proxy, cookies, ffmpeg…)
    """
    # Sélection du format
    if format_id:
        fmt = format_id
    elif extract_audio or quality == Quality.AUDIO_ONLY:
        fmt = _QUALITY_FORMAT[Quality.AUDIO_ONLY]
    else:
        fmt = _QUALITY_FORMAT[quality]

    # Template de sortie : job_id en préfixe pour retrouver le fichier facilement
    outtmpl = str(output_dir / f"{job_id}_%(title)s.%(ext)s")

    opts: dict[str, Any] = {
        "format": fmt,
        "outtmpl": outtmpl,
        "progress_hooks": [_make_progress_hook(job_id)],
        "noplaylist": True,
        "ignoreerrors": False,
        "no_warnings": False,
        # Limite la taille maximale du fichier
        "max_filesize": settings.MAX_FILE_SIZE_MB * 1024 * 1024,
    }

    # Fusion audio+vidéo en mp4 (sauf si extraction audio)
    if not extract_audio and quality != Quality.AUDIO_ONLY:
        opts["merge_output_format"] = "mp4"

    # Post-processing pour l'extraction audio + intégration de la pochette
    if extract_audio or quality == Quality.AUDIO_ONLY:
        opts["writethumbnail"] = True
        opts["postprocessors"] = [
            _AUDIO_POSTPROCESSORS[audio_format].copy(),
            {"key": "EmbedThumbnail"},          # intègre la pochette dans le fichier audio
            {"key": "FFmpegMetadata"},           # intègre titre, artiste, etc.
        ]

    # Options conditionnelles depuis la config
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
    """
    Exécute le téléchargement yt-dlp de manière synchrone (appelé dans un thread).
    Met à jour jobs[job_id] tout au long du processus.
    """
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(url, download=True)

        if info is None:
            raise ValueError("Impossible de récupérer les informations du média.")

        # Récupération du chemin final (après merge ffmpeg éventuel)
        filepath: Optional[str] = None
        requested = info.get("requested_downloads") or []
        if requested:
            filepath = requested[0].get("filepath")
        # Fallback sur les champs directs de l'info dict
        if not filepath:
            filepath = info.get("filepath") or info.get("_filename")

        if filepath and Path(filepath).exists():
            jobs[job_id]["file_path"] = filepath

        jobs[job_id]["title"] = info.get("title")
        jobs[job_id]["thumbnail"] = info.get("thumbnail")
        jobs[job_id]["status"] = JobStatus.DONE
        jobs[job_id]["progress"] = 100.0
        logger.info("Job %s terminé → %s", job_id, filepath)

    except yt_dlp.utils.DownloadError as exc:
        msg = str(exc)
        logger.error("Job %s — DownloadError : %s", job_id, msg)
        jobs[job_id]["status"] = JobStatus.ERROR
        jobs[job_id]["error_message"] = f"Erreur de téléchargement : {msg}"

    except Exception as exc:
        logger.exception("Job %s — erreur inattendue", job_id)
        jobs[job_id]["status"] = JobStatus.ERROR
        jobs[job_id]["error_message"] = f"Erreur inattendue : {exc}"


def _extract_info_sync(url: str, ydl_opts: dict[str, Any]) -> dict[str, Any]:
    """Extraction synchrone des métadonnées (sans téléchargement)."""
    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        return ydl.extract_info(url, download=False)  # type: ignore[return-value]


# ══════════════════════════════════════════════════════════════════════════════
# API publique (appelée depuis les routers)
# ══════════════════════════════════════════════════════════════════════════════

async def get_media_info(url: str) -> dict[str, Any]:
    """
    Extrait les métadonnées d'un média sans le télécharger.
    Exécuté dans le thread pool pour ne pas bloquer l'event loop.
    """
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
    """
    Extrait la liste des entrées d'une playlist sans téléchargement.
    Utilise extract_flat=True pour obtenir rapidement les métadonnées légères.
    """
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
    """
    Crée un job et lance le téléchargement de manière asynchrone.

    Returns:
        job_id — disponible immédiatement pour polling via /jobs/{job_id}
    """
    job_id = _new_job(url, platform, device_id=device_id, title=title, thumbnail=thumbnail)

    # Validation du répertoire (lève ValueError si path traversal)
    safe_dir = sanitize_output_dir(output_dir, job_id)

    ydl_opts = _build_ydl_opts(
        job_id=job_id,
        output_dir=safe_dir,
        format_id=format_id,
        quality=quality,
        extract_audio=extract_audio,
        audio_format=audio_format,
    )

    # Soumission au thread pool — non bloquant, les erreurs sont catchées dans _run_download
    loop = asyncio.get_running_loop()
    loop.run_in_executor(_executor, _run_download, job_id, url, ydl_opts)

    return job_id


async def start_batch_download(
    items: list,  # list[PlaylistVideoItem]
    platform: str,
    format_id: Optional[str],
    output_dir: Optional[str],
    quality: Quality,
    extract_audio: bool,
    audio_format: AudioFormat,
) -> tuple[str, list[str]]:
    """
    Lance plusieurs téléchargements en parallèle (limités par MAX_CONCURRENT_DOWNLOADS).

    Returns:
        (batch_id, [job_ids])
    """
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

    batches[batch_id] = {
        "batch_id": batch_id,
        "job_ids": job_ids,
        "created_at": datetime.utcnow().isoformat(),
    }

    return batch_id, job_ids


def get_job(job_id: str) -> Optional[dict[str, Any]]:
    """Retourne les données d'un job ou None s'il n'existe pas."""
    return jobs.get(job_id)


def get_batch(batch_id: str) -> Optional[dict[str, Any]]:
    """Retourne les données d'un batch ou None s'il n'existe pas."""
    return batches.get(batch_id)


def cleanup_old_jobs(max_age_hours: Optional[int] = None) -> int:
    """
    Purge les jobs (et batches) plus anciens que max_age_hours du store mémoire.
    Retourne le nombre de jobs supprimés.
    """
    max_age = max_age_hours or settings.CLEANUP_AFTER_HOURS
    cutoff = datetime.utcnow() - timedelta(hours=max_age)

    to_delete = [
        jid for jid, job in jobs.items()
        if datetime.fromisoformat(job["created_at"]) < cutoff
    ]
    for jid in to_delete:
        del jobs[jid]

    # Purge des batches dont tous les jobs ont été supprimés
    stale_batches = [
        bid for bid, b in batches.items()
        if all(jid not in jobs for jid in b["job_ids"])
    ]
    for bid in stale_batches:
        del batches[bid]

    return len(to_delete)
