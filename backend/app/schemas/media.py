"""
Tous les modèles Pydantic v2 de l'application :
  - Enums partagés (Platform, JobStatus, Quality…)
  - Modèles de requête (…Request)
  - Modèles de réponse (…Response)

Convention Flutter : snake_case, champs nullable explicitement null (pas absents).
"""

import re
from enum import Enum
from typing import Optional, List

from pydantic import BaseModel, field_validator


# ══════════════════════════════════════════════════════════════════════════════
# Enums
# ══════════════════════════════════════════════════════════════════════════════

class Platform(str, Enum):
    YOUTUBE = "youtube"
    TIKTOK = "tiktok"
    INSTAGRAM = "instagram"
    TWITTER = "twitter"
    WHATSAPP = "whatsapp"
    UNKNOWN = "unknown"


class MediaType(str, Enum):
    VIDEO = "video"
    AUDIO = "audio"
    PLAYLIST = "playlist"


class JobStatus(str, Enum):
    PENDING = "pending"
    DOWNLOADING = "downloading"
    PROCESSING = "processing"
    DONE = "done"
    ERROR = "error"


class AudioFormat(str, Enum):
    MP3 = "mp3"
    AAC = "aac"
    OPUS = "opus"


class Quality(str, Enum):
    BEST = "best"
    P1080 = "1080p"
    P720 = "720p"
    P480 = "480p"
    AUDIO_ONLY = "audio_only"


# ══════════════════════════════════════════════════════════════════════════════
# Validateur d'URL réutilisable
# ══════════════════════════════════════════════════════════════════════════════

def _validate_url(v: str) -> str:
    """Vérifie qu'une URL commence par http(s)://."""
    v = v.strip()
    if not v.startswith(("http://", "https://")):
        raise ValueError("L'URL doit commencer par http:// ou https://")
    return v


# ══════════════════════════════════════════════════════════════════════════════
# Modèles de requête
# ══════════════════════════════════════════════════════════════════════════════

class MediaInfoRequest(BaseModel):
    url: str

    @field_validator("url")
    @classmethod
    def validate_url(cls, v: str) -> str:
        return _validate_url(v)


class MediaDownloadRequest(BaseModel):
    url: str
    format_id: Optional[str] = None        # ID exact retourné par /media/info
    output_dir: Optional[str] = None        # Répertoire cible (relatif à BASE_DOWNLOAD_DIR)
    extract_audio: bool = False             # Extraire l'audio uniquement
    audio_format: AudioFormat = AudioFormat.MP3
    quality: Quality = Quality.BEST
    device_id: Optional[str] = None        # Identifiant unique du device appelant
    title: Optional[str] = None            # Titre pré-rempli depuis /media/info
    thumbnail: Optional[str] = None        # URL thumbnail pré-remplie depuis /media/info

    @field_validator("url")
    @classmethod
    def validate_url(cls, v: str) -> str:
        return _validate_url(v)


class PlaylistInfoRequest(BaseModel):
    url: str

    @field_validator("url")
    @classmethod
    def validate_url(cls, v: str) -> str:
        return _validate_url(v)


class PlaylistVideoItem(BaseModel):
    """URL d'une vidéo avec métadonnées pré-connues (évite un re-fetch)."""
    url: str
    title: Optional[str] = None
    thumbnail: Optional[str] = None


class PlaylistDownloadRequest(BaseModel):
    url: str
    range: Optional[str] = None            # ex: "1-10" ou "5" (ignoré si video_items fourni)
    video_items: Optional[List[PlaylistVideoItem]] = None  # vidéos exactes + metadata
    format_id: Optional[str] = None
    output_dir: Optional[str] = None
    quality: Quality = Quality.BEST
    extract_audio: bool = False
    audio_format: AudioFormat = AudioFormat.MP3
    device_id: Optional[str] = None

    @field_validator("url")
    @classmethod
    def validate_url(cls, v: str) -> str:
        return _validate_url(v)

    @field_validator("range")
    @classmethod
    def validate_range(cls, v: Optional[str]) -> Optional[str]:
        # Accepte le format yt-dlp --playlist-items : "1", "1-5", "1,3,5", "1-3,5,7-10"
        if v is not None and not re.match(r"^(\d+(-\d+)?)(,(\d+(-\d+)?))*$", v.strip()):
            raise ValueError(
                "Le range doit être au format yt-dlp : '5', '1-10', '1,3,5' ou '1-3,7-9'"
            )
        return v


# ══════════════════════════════════════════════════════════════════════════════
# Modèles de réponse — médias
# ══════════════════════════════════════════════════════════════════════════════

class FormatInfo(BaseModel):
    """Représente un format/qualité disponible pour un média."""
    format_id: str
    ext: str
    resolution: Optional[str] = None       # ex: "1920x1080" ou "1080p"
    filesize: Optional[int] = None         # taille exacte en bytes (si connue)
    filesize_approx: Optional[int] = None  # estimation en bytes
    vcodec: Optional[str] = None           # ex: "avc1.640028"
    acodec: Optional[str] = None           # ex: "mp4a.40.2"
    fps: Optional[float] = None
    tbr: Optional[float] = None            # débit total (kbps)
    note: Optional[str] = None             # note lisible yt-dlp (ex: "1080p60")


class MediaInfoResponse(BaseModel):
    url: str
    platform: Platform
    title: str
    thumbnail: Optional[str] = None
    duration: Optional[int] = None         # durée en secondes
    uploader: Optional[str] = None
    upload_date: Optional[str] = None      # format YYYYMMDD
    view_count: Optional[int] = None
    like_count: Optional[int] = None
    media_type: MediaType
    formats: List[FormatInfo]


# ══════════════════════════════════════════════════════════════════════════════
# Modèles de réponse — jobs
# ══════════════════════════════════════════════════════════════════════════════

class DownloadResponse(BaseModel):
    job_id: str
    status: JobStatus
    message: str


class JobStatusResponse(BaseModel):
    job_id: str
    status: JobStatus
    progress: Optional[float] = None       # 0.0 → 100.0
    speed: Optional[str] = None            # ex: "2.3 MB/s"
    eta: Optional[int] = None              # secondes restantes
    file_path: Optional[str] = None        # chemin absolu du fichier final
    error_message: Optional[str] = None
    created_at: str                        # ISO 8601 UTC
    url: str
    platform: Optional[str] = None
    title: Optional[str] = None
    thumbnail: Optional[str] = None
    device_id: Optional[str] = None


# ══════════════════════════════════════════════════════════════════════════════
# Modèles de réponse — playlists
# ══════════════════════════════════════════════════════════════════════════════

class PlaylistVideoInfo(BaseModel):
    index: int
    title: str
    duration: Optional[int] = None
    thumbnail: Optional[str] = None
    url: Optional[str] = None
    uploader: Optional[str] = None


class PlaylistInfoResponse(BaseModel):
    url: str
    platform: Platform
    playlist_title: str
    video_count: int
    videos: List[PlaylistVideoInfo]


# ══════════════════════════════════════════════════════════════════════════════
# Modèles de réponse — batch
# ══════════════════════════════════════════════════════════════════════════════

class BatchDownloadResponse(BaseModel):
    batch_id: str
    job_ids: List[str]
    total: int
    message: str


class BatchStatusResponse(BaseModel):
    batch_id: str
    total: int
    completed: int
    failed: int
    in_progress: int
    pending: int
    progress_percent: float
    job_ids: List[str]
    jobs: List[JobStatusResponse]
