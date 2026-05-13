"""
Router /api/v1/playlist

Endpoints :
  POST /playlist/info      → métadonnées d'une playlist (titre, liste des vidéos)
  POST /playlist/download  → télécharge une playlist (ou une tranche) en batch
"""


from fastapi import APIRouter, HTTPException, Request

from app.core.config import settings
from app.core.limiter import limiter
from app.schemas.media import (
    BatchDownloadResponse,
    PlaylistDownloadRequest,
    PlaylistInfoRequest,
    PlaylistInfoResponse,
    PlaylistVideoInfo,
    PlaylistVideoItem,
)
from app.services import downloader
from app.services import platform_detector

router = APIRouter(prefix="/playlist", tags=["Playlists"])


def _parse_range(range_str: str, total: int) -> list[int]:
    """
    Convertit une chaîne yt-dlp --playlist-items en liste d'indices 1-based.
    Exemples : "3" → [3], "1-5" → [1,2,3,4,5], "1,3,5-7" → [1,3,5,6,7]
    """
    indices: list[int] = []
    for token in range_str.split(","):
        token = token.strip()
        if "-" in token:
            parts = token.split("-", 1)
            start = max(1, int(parts[0]))
            end = min(total, int(parts[1]))
            indices.extend(range(start, end + 1))
        else:
            idx = int(token)
            if 1 <= idx <= total:
                indices.append(idx)
    return sorted(set(indices))


@router.post(
    "/info",
    response_model=PlaylistInfoResponse,
    summary="Informations sur une playlist",
    description="Retourne le titre de la playlist et la liste des vidéos (titre, durée, miniature).",
)
@limiter.limit(settings.RATE_LIMIT_INFO)
async def get_playlist_info(request: Request, body: PlaylistInfoRequest) -> PlaylistInfoResponse:
    # ── Vérification de la plateforme ──────────────────────────────────────────
    platform = platform_detector.detect_platform(body.url)
    if not platform_detector.is_supported(platform):
        raise HTTPException(
            status_code=400,
            detail=platform_detector.get_unsupported_message(platform),
        )

    if not platform_detector.is_playlist_url(body.url):
        raise HTTPException(
            status_code=400,
            detail=(
                "Cette URL ne correspond pas à une playlist. "
                "Utilisez POST /api/v1/media/info pour les vidéos individuelles."
            ),
        )

    # ── Récupération des métadonnées ───────────────────────────────────────────
    try:
        info = await downloader.get_playlist_info(body.url)
    except Exception as exc:
        raise HTTPException(
            status_code=400,
            detail=f"Impossible de récupérer la playlist : {exc}",
        )

    if not info:
        raise HTTPException(status_code=400, detail="URL de playlist invalide ou inaccessible.")

    # ── Extraction des entrées ─────────────────────────────────────────────────
    entries = [e for e in (info.get("entries") or []) if e is not None]

    videos = [
        PlaylistVideoInfo(
            index=i,
            title=entry.get("title") or f"Vidéo {i}",
            duration=entry.get("duration"),
            thumbnail=entry.get("thumbnail"),
            url=entry.get("webpage_url") or entry.get("url"),
            uploader=entry.get("uploader"),
        )
        for i, entry in enumerate(entries, start=1)
    ]

    return PlaylistInfoResponse(
        url=body.url,
        platform=platform,
        playlist_title=info.get("title") or "Playlist sans titre",
        video_count=len(videos),
        videos=videos,
    )


@router.post(
    "/download",
    response_model=BatchDownloadResponse,
    status_code=202,
    summary="Télécharger une playlist",
    description=(
        "Télécharge toute la playlist ou une tranche (range='1-10'). "
        "Les téléchargements sont lancés en parallèle (limités par MAX_CONCURRENT_DOWNLOADS). "
        "Retourne un batch_id pour suivre la progression globale."
    ),
)
@limiter.limit(settings.RATE_LIMIT_DOWNLOADS)
async def download_playlist(
    request: Request, body: PlaylistDownloadRequest
) -> BatchDownloadResponse:
    # ── Vérification de la plateforme ──────────────────────────────────────────
    platform = platform_detector.detect_platform(body.url)
    if not platform_detector.is_supported(platform):
        raise HTTPException(
            status_code=400,
            detail=platform_detector.get_unsupported_message(platform),
        )

    # ── Résolution des vidéos à télécharger ───────────────────────────────────
    items: list[PlaylistVideoItem]

    if body.video_items:
        # Métadonnées fournies par le client → pas de re-fetch (playlists dynamiques)
        items = body.video_items
    else:
        # Fallback : re-fetch de la playlist + application du range
        try:
            info = await downloader.get_playlist_info(body.url)
        except Exception as exc:
            raise HTTPException(
                status_code=400,
                detail=f"Impossible de récupérer la playlist : {exc}",
            )

        entries = [e for e in (info.get("entries") or []) if e is not None]
        if not entries:
            raise HTTPException(status_code=400, detail="Playlist vide ou inaccessible.")

        if body.range:
            selected = _parse_range(body.range, len(entries))
            entries = [entries[i - 1] for i in selected if i - 1 < len(entries)]

        items = [
            PlaylistVideoItem(
                url=entry.get("webpage_url") or entry.get("url") or "",
                title=entry.get("title"),
                thumbnail=entry.get("thumbnail"),
            )
            for entry in entries
            if entry.get("webpage_url") or entry.get("url")
        ]

    if not items:
        raise HTTPException(
            status_code=400,
            detail="Aucune URL de vidéo valide trouvée dans la playlist.",
        )

    # ── Lancement du batch ─────────────────────────────────────────────────────
    try:
        batch_id, job_ids = await downloader.start_batch_download(
            items=items,
            platform=platform.value,
            format_id=body.format_id,
            output_dir=body.output_dir,
            quality=body.quality,
            extract_audio=body.extract_audio,
            audio_format=body.audio_format,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))

    return BatchDownloadResponse(
        batch_id=batch_id,
        job_ids=job_ids,
        total=len(job_ids),
        message=(
            f"Batch démarré : {len(job_ids)} téléchargement(s). "
            f"Suivez via GET /api/v1/jobs/batch/{batch_id}"
        ),
    )
