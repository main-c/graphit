# MediaDownloader API

API REST FastAPI de téléchargement de médias multi-plateformes, consommée par une app mobile Flutter.

## Règles de collaboration

- **Ne jamais lancer le backend** (`uvicorn`, `gunicorn`) — demander à l'utilisateur de le faire.
- **Ne jamais lancer `flutter run`, `flutter analyze` ou `flutter pub get`** — demander à l'utilisateur de le faire et attendre son retour.

## Commandes essentielles

```bash
# Installation (toujours dans le venv)
source venv/bin/activate
pip install -r requirements.txt

# Backend — développement
source venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# Swagger UI (navigateur)
# http://localhost:8000/docs

# Production
gunicorn app.main:app --worker-class uvicorn.workers.UvicornWorker --workers 2 --bind 0.0.0.0:8000 --timeout 300

# Vérification syntaxe
python3 -c "import ast, pathlib; [ast.parse(f.read_text()) for f in pathlib.Path('app').rglob('*.py')]"
```

## Accès mobile (Flutter)

IP réseau de la machine de dev : **`192.168.1.114`**

```
Backend accessible sur le réseau local : http://192.168.1.114:8000
```

Configurer dans `media_downloader/lib/core/constants/api_constants.dart` :
```dart
static const String baseUrl = 'http://192.168.1.114:8000';
```

> Si l'IP change (DHCP), relancer `hostname -I | awk '{print $1}'` et mettre à jour `api_constants.dart`.
> Pour fixer l'IP : assigner une IP statique à cette machine dans la box/routeur (DHCP reservation par adresse MAC).

## Architecture

```
app/
├── main.py                    # FastAPI app, CORS, lifespan, cleanup background task
├── core/
│   ├── config.py              # Settings Pydantic lus depuis .env
│   └── limiter.py             # Instance slowapi partagée entre tous les routers
├── routers/
│   ├── media.py               # POST /api/v1/media/info  · POST /api/v1/media/download
│   ├── playlist.py            # POST /api/v1/playlist/info · POST /api/v1/playlist/download
│   └── jobs.py                # GET /api/v1/jobs/{job_id} · GET /api/v1/jobs/batch/{batch_id}
├── services/
│   ├── downloader.py          # Logique yt-dlp, ThreadPoolExecutor, store jobs/batches en mémoire
│   └── platform_detector.py  # Registre regex des plateformes (extensible)
├── schemas/
│   └── media.py               # Tous les modèles Pydantic v2 (requêtes + réponses)
└── utils/
    └── file_manager.py        # Sanitize chemins, cleanup async des fichiers anciens
```

## Endpoints

| Méthode | Route | Description |
|---------|-------|-------------|
| POST | `/api/v1/media/info` | Métadonnées + formats disponibles |
| POST | `/api/v1/media/download` | Lance un téléchargement → retourne `job_id` |
| GET | `/api/v1/jobs/{job_id}` | État d'un job (progress, speed, eta, file_path) |
| POST | `/api/v1/playlist/info` | Infos playlist (titre, liste des vidéos) |
| POST | `/api/v1/playlist/download` | Télécharge une playlist en batch → `batch_id` |
| GET | `/api/v1/jobs/batch/{batch_id}` | Progression globale d'un lot |
| GET | `/health` | Health check |

## Ajouter une plateforme (Phase 2+)

Deux fichiers à modifier, aucun autre :

**1. `app/services/platform_detector.py`** — ajouter dans `PLATFORM_PATTERNS` :
```python
(r"(?:https?://)?(?:www\.)?(?:vm\.)?tiktok\.com", Platform.TIKTOK),
```

**2. `app/services/platform_detector.py`** — décommenter dans `SUPPORTED_PLATFORMS` :
```python
SUPPORTED_PLATFORMS: set[Platform] = {
    Platform.YOUTUBE,
    Platform.TIKTOK,  # ← décommenter
}
```

Si la plateforme a un format de playlist spécifique, ajouter aussi dans `PLAYLIST_PATTERNS`.

## État des jobs

```
PENDING → DOWNLOADING → PROCESSING → DONE
                                   → ERROR
```

Le store en mémoire (`services/downloader.py : jobs / batches`) est conçu pour être remplacé par Redis : chaque lecture/écriture est isolée dans `get_job()`, `get_batch()`, `_new_job()`.

## Sécurité

- **Path traversal** : `utils/file_manager.py : sanitize_output_dir()` résout le chemin absolu et vérifie `relative_to(BASE_DOWNLOAD_DIR)` avant toute création.
- **Rate limiting** : slowapi par IP — `RATE_LIMIT_DOWNLOADS=10/minute`, `RATE_LIMIT_INFO=30/minute`.
- **Taille fichier** : `MAX_FILE_SIZE_MB` passé à yt-dlp via `max_filesize`.

## Variables d'environnement clés

| Variable | Défaut | Description |
|----------|--------|-------------|
| `BASE_DOWNLOAD_DIR` | `/tmp/media_downloads` | Répertoire racine des téléchargements |
| `MAX_CONCURRENT_DOWNLOADS` | `3` | Taille du ThreadPoolExecutor |
| `MAX_FILE_SIZE_MB` | `2000` | Limite par fichier (Mo) |
| `CLEANUP_AFTER_HOURS` | `24` | Âge avant nettoyage automatique |
| `YTDLP_COOKIES_FILE` | *(vide)* | Cookies pour contenus authentifiés |
| `YTDLP_PROXY` | *(vide)* | Proxy HTTP/SOCKS5 |
| `FFMPEG_LOCATION` | *(vide)* | Chemin ffmpeg si absent du PATH |

Copier `.env.example` → `.env` avant le premier lancement.

## Design Flutter — Principes validés

- **Nav bar soft (validé) :** fond solide `surfaceContainerLow` + fine bordure top `0.5px`. Tab actif : fond `primary` à 10% d'opacité + icône/label en couleur `primary` + `fontWeight.w600`. Tab inactif : opacité 35%. Pas de gradient, pas de `BackdropFilter` (cause double-tap). Utiliser `Material` + `InkWell` (jamais `GestureDetector` seul sur une nav bar).
- **Boutons CTA :** gradient `primaryGradient` (salmon → rouge), `borderRadius: 28`, `boxShadow` avec `primaryContainer` à 30%.
- **Cards :** `surfaceContainerLow`, `borderRadius: 16`, pas de bordure — élévation implicite par la couleur.
- **Palette "Cinematic Collector" :** dark-first, `surface: #131313`, `primary: #FFB3AD`, `primaryContainer: #FF5450`.
