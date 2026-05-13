"""
Détection automatique de la plateforme à partir d'une URL.

Design extensible : ajouter une nouvelle plateforme = ajouter 1-2 lignes
dans PLATFORM_PATTERNS (et éventuellement PLAYLIST_PATTERNS).
Aucune autre modification requise dans le reste du code.
"""

from __future__ import annotations

import re
from app.schemas.media import Platform


# ══════════════════════════════════════════════════════════════════════════════
# Registre des plateformes
# Format : (regex_pattern, Platform_enum)
# ══════════════════════════════════════════════════════════════════════════════
PLATFORM_PATTERNS: list[tuple[str, Platform]] = [
    # ── Phase 1 ────────────────────────────────────────────────────────────────
    (r"(?:https?://)?(?:www\.)?(?:youtube\.com|youtu\.be)", Platform.YOUTUBE),

    # ── Phase 2 (décommenter au fur et à mesure) ───────────────────────────────
    (r"(?:https?://)?(?:www\.)?(?:vm\.)?tiktok\.com",        Platform.TIKTOK),
    (r"(?:https?://)?(?:www\.)?instagram\.com",              Platform.INSTAGRAM),
    (r"(?:https?://)?(?:www\.)?(?:twitter\.com|x\.com)",     Platform.TWITTER),
    (r"(?:https?://)?(?:web\.)?whatsapp\.com",               Platform.WHATSAPP),

    # ── Ajouter ici pour Phase 3+ ──────────────────────────────────────────────
    # (r"(?:https?://)?(?:www\.)?dailymotion\.com", Platform.DAILYMOTION),
]

# Plateformes activement supportées pour le téléchargement.
# Les autres sont détectées (pour le message d'erreur) mais rejetées.
SUPPORTED_PLATFORMS: set[Platform] = {
    Platform.YOUTUBE,
    # Phase 2 : décommenter au déploiement
    # Platform.TIKTOK,
    # Platform.INSTAGRAM,
    # Platform.TWITTER,
}

# ── Patterns de détection de playlists ────────────────────────────────────────
# Seule une URL "playlist?list=" est une vraie playlist.
# Les URLs "watch?v=ID&list=..." ou "youtu.be/ID?list=..." sont des vidéos
# dans une liste de lecture — yt-dlp (noplaylist=True) extrait la vidéo seule.
# Les radios auto-générées (list=RD...) sont dans cette même catégorie.
PLAYLIST_PATTERNS: list[tuple[str, Platform]] = [
    (r"youtube\.com/playlist\?list=",          Platform.YOUTUBE),
    # Phase 2 :
    # (r"tiktok\.com/@[\w.]+/?(?:\?|$)",        Platform.TIKTOK),
]

# ── Messages d'erreur localisés ───────────────────────────────────────────────
_UNSUPPORTED_MESSAGES: dict[Platform, str] = {
    Platform.TIKTOK:    "TikTok sera supporté dans la phase 2 de l'application.",
    Platform.INSTAGRAM: "Instagram sera supporté dans la phase 2 de l'application.",
    Platform.TWITTER:   "Twitter/X sera supporté dans la phase 2 de l'application.",
    Platform.WHATSAPP:  "WhatsApp Status sera supporté dans une prochaine version.",
    Platform.UNKNOWN:   "Cette plateforme n'est pas reconnue ou n'est pas supportée.",
}


# ══════════════════════════════════════════════════════════════════════════════
# API publique
# ══════════════════════════════════════════════════════════════════════════════

def detect_platform(url: str) -> Platform:
    """
    Détecte la plateforme à partir de l'URL.
    Retourne Platform.UNKNOWN si aucun pattern ne correspond.
    """
    for pattern, platform in PLATFORM_PATTERNS:
        if re.search(pattern, url, re.IGNORECASE):
            return platform
    return Platform.UNKNOWN


def is_supported(platform: Platform) -> bool:
    """Indique si la plateforme est actuellement activée pour le téléchargement."""
    return platform in SUPPORTED_PLATFORMS


def is_playlist_url(url: str) -> bool:
    """Détecte si l'URL pointe vers une playlist ou une collection."""
    return any(
        re.search(pattern, url, re.IGNORECASE)
        for pattern, _ in PLAYLIST_PATTERNS
    )


def get_unsupported_message(platform: Platform) -> str:
    """Retourne un message d'erreur localisé pour une plateforme non supportée."""
    return _UNSUPPORTED_MESSAGES.get(platform, "Plateforme non supportée.")
