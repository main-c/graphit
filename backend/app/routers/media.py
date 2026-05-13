"""
Router /api/v1/media

Endpoints :
  POST /media/info      → métadonnées + formats disponibles
  POST /media/download  → lance un téléchargement asynchrone
"""


from fastapi import APIRouter, HTTPException, Request

from app.core.config import settings
from app.core.limiter import limiter
from app.schemas.media import (
    DownloadResponse,
    FormatInfo,
    JobStatus,
    MediaDownloadRequest,
    MediaInfoRequest,
    MediaInfoResponse,
    MediaType,
)
from app.services import downloader
from app.services import platform_detector

router = APIRouter(prefix="/media", tags=["Médias"])


@router.post(
    "/info",
    response_model=MediaInfoResponse,
    summary="Informations sur un média",
    description=(
        "Détecte la plateforme à partir de l'URL et retourne le titre, "
        "la miniature, la durée et la liste des formats disponibles."
    ),
)
@limiter.limit(settings.RATE_LIMIT_INFO)
async def get_media_info(request: Request, body: MediaInfoRequest) -> MediaInfoResponse:
    # ── Vérification de la plateforme ──────────────────────────────────────────
    platform = platform_detector.detect_platform(body.url)
    if not platform_detector.is_supported(platform):
        raise HTTPException(
            status_code=400,
            detail=platform_detector.get_unsupported_message(platform),
        )

    if platform_detector.is_playlist_url(body.url):
        return MediaInfoResponse(
            url=body.url,
            platform=platform,
            title="Playlist",
            media_type=MediaType.PLAYLIST,
            formats=[],
        )

    # ── Extraction via yt-dlp ──────────────────────────────────────────────────
    try:
        info = await downloader.get_media_info(body.url)
    except Exception as exc:
        raise HTTPException(
            status_code=400,
            detail=f"Impossible de récupérer les informations : {exc}",
        )

    if not info:
        raise HTTPException(
            status_code=400,
            detail="URL invalide ou média inaccessible.",
        )

    # ── Détermination du type de média ─────────────────────────────────────────
    if info.get("_type") == "playlist":
        media_type = MediaType.PLAYLIST
    elif not info.get("vcodec") or info.get("vcodec") == "none":
        media_type = MediaType.AUDIO
    else:
        media_type = MediaType.VIDEO

    # ── Construction de la liste des formats ───────────────────────────────────
    formats: list[FormatInfo] = []
    seen: set[str] = set()

    for f in info.get("formats", []):
        fmt_id = f.get("format_id", "")
        if not fmt_id or fmt_id in seen:
            continue
        seen.add(fmt_id)

        width, height = f.get("width"), f.get("height")
        resolution = f"{width}x{height}" if width and height else f.get("format_note")

        formats.append(
            FormatInfo(
                format_id=fmt_id,
                ext=f.get("ext", "?"),
                resolution=resolution,
                filesize=f.get("filesize"),
                filesize_approx=f.get("filesize_approx"),
                vcodec=f.get("vcodec"),
                acodec=f.get("acodec"),
                fps=f.get("fps"),
                tbr=f.get("tbr"),
                note=f.get("format_note"),
            )
        )

    return MediaInfoResponse(
        url=body.url,
        platform=platform,
        title=info.get("title") or "Sans titre",
        thumbnail=info.get("thumbnail"),
        duration=info.get("duration"),
        uploader=info.get("uploader"),
        upload_date=info.get("upload_date"),
        view_count=info.get("view_count"),
        like_count=info.get("like_count"),
        media_type=media_type,
        formats=formats,
    )


@router.post(
    "/download",
    response_model=DownloadResponse,
    status_code=202,
    summary="Lancer un téléchargement",
    description=(
        "Démarre un téléchargement asynchrone. "
        "Retourne immédiatement un job_id à utiliser avec GET /jobs/{job_id}."
    ),
)
@limiter.limit(settings.RATE_LIMIT_DOWNLOADS)
async def download_media(request: Request, body: MediaDownloadRequest) -> DownloadResponse:
    # ── Vérification de la plateforme ──────────────────────────────────────────
    platform = platform_detector.detect_platform(body.url)
    if not platform_detector.is_supported(platform):
        raise HTTPException(
            status_code=400,
            detail=platform_detector.get_unsupported_message(platform),
        )

    # ── Lancement du job ───────────────────────────────────────────────────────
    try:
        job_id = await downloader.start_download(
            url=body.url,
            platform=platform.value,
            format_id=body.format_id,
            output_dir=body.output_dir,
            quality=body.quality,
            extract_audio=body.extract_audio,
            audio_format=body.audio_format,
            device_id=body.device_id,
            title=body.title,
            thumbnail=body.thumbnail,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))

    return DownloadResponse(
        job_id=job_id,
        status=JobStatus.PENDING,
        message=(
            f"Téléchargement démarré. "
            f"Suivez la progression via GET /api/v1/jobs/{job_id}"
        ),
    )
