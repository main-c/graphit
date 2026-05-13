"""
Utilitaires de gestion des fichiers :
  - Validation et assainissement des chemins (protection path traversal)
  - Nettoyage automatique des fichiers anciens
  - Formatage des tailles
"""

from __future__ import annotations

import asyncio
import re
import shutil
import unicodedata
from datetime import datetime, timedelta
from pathlib import Path
from typing import Optional

import aiofiles.os

from app.core.config import settings


def sanitize_filename(name: str, max_length: int = 200) -> str:
    """
    Nettoie un nom de fichier pour le rendre compatible avec tous les OS.
    - Normalise l'unicode (NFKC)
    - Remplace les caractères interdits par '_'
    - Supprime les points/espaces en début et fin
    - Tronque à max_length caractères
    """
    name = unicodedata.normalize("NFKC", name)
    # Caractères interdits sur Windows/Linux/macOS
    name = re.sub(r'[<>:"/\\|?*\x00-\x1f]', "_", name)
    name = name.strip(". ")
    return (name[:max_length] if len(name) > max_length else name) or "media"


def sanitize_output_dir(requested_dir: Optional[str], job_id: str) -> Path:
    """
    Valide le répertoire de sortie et le crée si nécessaire.

    Règles de sécurité (anti path traversal) :
      - Le chemin résolu doit être à l'intérieur de BASE_DOWNLOAD_DIR
      - Les chemins relatifs sont interprétés depuis BASE_DOWNLOAD_DIR
      - Si None, utilise BASE_DOWNLOAD_DIR/<job_id>

    Args:
        requested_dir: Répertoire demandé par le client (ou None).
        job_id:        Identifiant du job, utilisé comme sous-répertoire par défaut.

    Returns:
        Path absolu et sûr, déjà créé sur le disque.

    Raises:
        ValueError: Si le chemin tente une sortie de BASE_DOWNLOAD_DIR.
    """
    base = Path(settings.BASE_DOWNLOAD_DIR).resolve()

    if requested_dir is None:
        target = base / job_id
    else:
        candidate = Path(requested_dir)
        # Chemin relatif → ancré dans la base
        if not candidate.is_absolute():
            candidate = base / candidate
        candidate = candidate.resolve()

        # Vérification stricte : le chemin doit rester sous la base
        try:
            candidate.relative_to(base)
        except ValueError:
            raise ValueError(
                f"Répertoire de sortie non autorisé : '{requested_dir}'. "
                f"Le chemin doit être à l'intérieur de {base}."
            )
        target = candidate

    target.mkdir(parents=True, exist_ok=True)
    return target


async def cleanup_old_files(max_age_hours: Optional[int] = None) -> int:
    """
    Supprime les fichiers et répertoires plus anciens que max_age_hours
    dans BASE_DOWNLOAD_DIR.

    Args:
        max_age_hours: Âge maximum en heures (défaut : CLEANUP_AFTER_HOURS).

    Returns:
        Nombre d'entrées supprimées.
    """
    max_age = max_age_hours or settings.CLEANUP_AFTER_HOURS
    cutoff = datetime.now() - timedelta(hours=max_age)
    base = Path(settings.BASE_DOWNLOAD_DIR)
    deleted = 0

    if not base.exists():
        return 0

    for item in base.iterdir():
        try:
            stat = await aiofiles.os.stat(item)
            modified = datetime.fromtimestamp(stat.st_mtime)
            if modified < cutoff:
                if item.is_file():
                    await aiofiles.os.remove(item)
                    deleted += 1
                elif item.is_dir():
                    # Suppression récursive dans un thread pour ne pas bloquer
                    await asyncio.to_thread(shutil.rmtree, item, True)
                    deleted += 1
        except Exception:
            # On continue même si un fichier est verrouillé
            pass

    return deleted


def format_file_size(size_bytes: Optional[int]) -> Optional[str]:
    """
    Convertit une taille en bytes en chaîne lisible.
    Ex: 1_572_864 → "1.5 MB"
    """
    if size_bytes is None:
        return None
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if abs(size_bytes) < 1024.0:
            return f"{size_bytes:.1f} {unit}"
        size_bytes /= 1024.0  # type: ignore[assignment]
    return f"{size_bytes:.1f} PB"
