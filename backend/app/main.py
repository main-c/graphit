"""
Point d'entrée de l'application FastAPI.

Responsabilités :
  - Création de l'instance FastAPI avec lifespan
  - Configuration du middleware CORS
  - Wiring du rate limiter (slowapi)
  - Inclusion des routers
  - Tâche de nettoyage automatique en arrière-plan
"""

from __future__ import annotations

import asyncio
import base64
import gzip
import logging
import tempfile
from contextlib import asynccontextmanager
from pathlib import Path
from typing import AsyncGenerator

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from slowapi.errors import RateLimitExceeded
from slowapi.middleware import SlowAPIMiddleware
from slowapi import _rate_limit_exceeded_handler

from app.core.config import settings
from app.core.limiter import limiter
from app.routers import jobs, media, playlist
from app.services.downloader import cleanup_old_jobs
from app.utils.file_manager import cleanup_old_files

logging.basicConfig(
    level=logging.DEBUG if settings.DEBUG else logging.INFO,
    format="%(asctime)s | %(levelname)-8s | %(name)s — %(message)s",
)
logger = logging.getLogger(__name__)


# ══════════════════════════════════════════════════════════════════════════════
# Tâche de nettoyage périodique
# ══════════════════════════════════════════════════════════════════════════════

async def _periodic_cleanup() -> None:
    """
    Tourne en arrière-plan toutes les heures.
    Supprime les jobs expirés du store mémoire et les fichiers anciens du disque.
    """
    while True:
        await asyncio.sleep(3600)
        try:
            deleted_jobs = cleanup_old_jobs()
            deleted_files = await cleanup_old_files()
            logger.info(
                "Nettoyage automatique : %d job(s) et %d fichier(s) supprimés.",
                deleted_jobs,
                deleted_files,
            )
        except Exception:
            logger.exception("Erreur lors du nettoyage automatique.")


# ══════════════════════════════════════════════════════════════════════════════
# Lifespan (startup / shutdown)
# ══════════════════════════════════════════════════════════════════════════════

def _setup_cookies() -> None:
    """Décode YTDLP_COOKIES_B64 et écrit le fichier cookies si fourni."""
    b64_val = settings.YTDLP_COOKIES_B64
    file_val = settings.YTDLP_COOKIES_FILE
    logger.info("[cookies] YTDLP_COOKIES_B64 présent : %s (longueur=%d)",
                bool(b64_val), len(b64_val) if b64_val else 0)
    logger.info("[cookies] YTDLP_COOKIES_FILE actuel : %r", file_val or "(vide)")

    if not b64_val:
        logger.warning("[cookies] YTDLP_COOKIES_B64 non défini — aucun cookie ne sera passé à yt-dlp")
        return
    try:
        b64 = ''.join(b64_val.split())  # supprime espaces/newlines
        b64 += '=' * (-len(b64) % 4)
        raw = base64.b64decode(b64)
        logger.info("[cookies] Décodé base64 : %d bytes bruts, magic=%s",
                    len(raw), raw[:4].hex())
        # Supporte gzip (base64(gzip(cookies))) pour contourner les limites de dashboard
        content = gzip.decompress(raw) if raw[:2] == b'\x1f\x8b' else raw
        path = Path(tempfile.gettempdir()) / "yt_cookies.txt"
        path.write_bytes(content)
        settings.YTDLP_COOKIES_FILE = str(path)
        logger.info("[cookies] Fichier écrit → %s (%d bytes)", path, len(content))
        logger.info("[cookies] settings.YTDLP_COOKIES_FILE = %r", settings.YTDLP_COOKIES_FILE)
        # Aperçu des 3 premières lignes pour valider le format Netscape
        lines = content.decode("utf-8", errors="replace").splitlines()
        for i, line in enumerate(lines[:3]):
            logger.info("[cookies] ligne %d : %s", i + 1, line[:120])
    except Exception:
        logger.exception("[cookies] Échec du décodage des cookies base64.")


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
    """Gère le démarrage et l'arrêt propre de l'application."""
    logger.info("Démarrage de %s v%s", settings.APP_NAME, settings.APP_VERSION)
    logger.info("Répertoire de téléchargement : %s", settings.BASE_DOWNLOAD_DIR)

    _setup_cookies()

    logger.info("[proxy] YTDLP_PROXY = %r", settings.YTDLP_PROXY or "(non défini)")
    logger.info("[po_token] YTDLP_PO_TOKEN présent : %s", bool(settings.YTDLP_PO_TOKEN))

    cleanup_task = asyncio.create_task(_periodic_cleanup())

    yield  # ← l'application tourne ici

    cleanup_task.cancel()
    try:
        await cleanup_task
    except asyncio.CancelledError:
        pass
    logger.info("Arrêt propre de l'application.")


# ══════════════════════════════════════════════════════════════════════════════
# Application
# ══════════════════════════════════════════════════════════════════════════════

app = FastAPI(
    title=settings.APP_NAME,
    version=settings.APP_VERSION,
    description=(
        "API REST de téléchargement de médias multi-plateformes. "
        "Phase 1 : YouTube. Phase 2 : TikTok, Instagram, Twitter/X, WhatsApp."
    ),
    docs_url="/docs",
    redoc_url="/redoc",
    lifespan=lifespan,
)

# ── Rate limiter ───────────────────────────────────────────────────────────────
app.state.limiter = limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)  # type: ignore[arg-type]
app.add_middleware(SlowAPIMiddleware)

# ── CORS (mobile Flutter + web) ────────────────────────────────────────────────
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ── Routers ────────────────────────────────────────────────────────────────────
API_PREFIX = "/api/v1"
app.include_router(media.router,    prefix=API_PREFIX)
app.include_router(playlist.router, prefix=API_PREFIX)
app.include_router(jobs.router,     prefix=API_PREFIX)


# ── Health check ──────────────────────────────────────────────────────────────
@app.get("/health", tags=["Health"], summary="Vérification de l'état du service")
async def health_check() -> dict[str, str]:
    return {"status": "ok", "version": settings.APP_VERSION}
