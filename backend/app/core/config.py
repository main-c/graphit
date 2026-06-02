"""
Configuration centralisée de l'application via variables d'environnement.
Toutes les valeurs sont surchargeables via un fichier .env ou l'environnement shell.
"""

from pydantic_settings import BaseSettings
from pydantic import field_validator
from pathlib import Path
from typing import Optional


class Settings(BaseSettings):
    # ── Application ────────────────────────────────────────────────────────────
    APP_NAME: str = "MediaDownloader API"
    APP_VERSION: str = "1.0.0"
    DEBUG: bool = False

    # ── Répertoires ────────────────────────────────────────────────────────────
    # Répertoire de base pour tous les téléchargements
    BASE_DOWNLOAD_DIR: str = "/tmp/media_downloads"

    # ── Limites ────────────────────────────────────────────────────────────────
    # Nombre maximum de téléchargements simultanés (threads)
    MAX_CONCURRENT_DOWNLOADS: int = 3
    # Taille maximale d'un fichier téléchargé (en Mo)
    MAX_FILE_SIZE_MB: int = 2000

    # ── Rate limiting (format slowapi : "N/period") ────────────────────────────
    RATE_LIMIT_DOWNLOADS: str = "10/minute"
    RATE_LIMIT_INFO: str = "30/minute"

    # ── CORS ───────────────────────────────────────────────────────────────────
    # Liste des origines autorisées (JSON array ou "*")
    CORS_ORIGINS: list[str] = ["*"]

    # ── Nettoyage automatique ──────────────────────────────────────────────────
    # Âge maximum des fichiers/jobs avant suppression (en heures)
    CLEANUP_AFTER_HOURS: int = 24

    # ── yt-dlp ─────────────────────────────────────────────────────────────────
    # Fichier cookies pour les contenus authentifiés (ex: YouTube Premium)
    YTDLP_COOKIES_FILE: Optional[str] = None
    # Cookies encodés en base64 (prioritaire sur YTDLP_COOKIES_FILE)
    # Pratique pour les déploiements cloud sans accès filesystem
    YTDLP_COOKIES_B64: Optional[str] = None
    # Navigateur depuis lequel extraire les cookies automatiquement (chrome, firefox, edge…)
    YTDLP_COOKIES_FROM_BROWSER: Optional[str] = None
    # Proxy HTTP/SOCKS5 pour contourner les restrictions géographiques
    YTDLP_PROXY: Optional[str] = None
    # User-Agent personnalisé
    YTDLP_USER_AGENT: Optional[str] = None
    # PO Token YouTube (format : "visitor+TOKEN" ou "user+TOKEN")
    # Obligatoire sur les IPs datacenter depuis fin 2024
    YTDLP_PO_TOKEN: Optional[str] = None

    # ── Redis ──────────────────────────────────────────────────────────────────
    REDIS_URL: str = "redis://localhost:6379/0"

    # ── ffmpeg ─────────────────────────────────────────────────────────────────
    # Chemin vers ffmpeg si non présent dans le PATH système
    FFMPEG_LOCATION: Optional[str] = None

    @field_validator("BASE_DOWNLOAD_DIR")
    @classmethod
    def create_download_dir(cls, v: str) -> str:
        """Crée le répertoire de téléchargement au démarrage s'il n'existe pas."""
        Path(v).mkdir(parents=True, exist_ok=True)
        return v

    model_config = {
        "env_file": ".env",
        "env_file_encoding": "utf-8",
        "case_sensitive": True,
    }


# Instance singleton importée partout dans l'application
settings = Settings()
