# Prompt Stitch — MediaDownloader Mobile App

---

Design a complete mobile app UI for **MediaDownloader**, a media download manager for YouTube (with TikTok, Instagram, Twitter/X support coming soon). The app is built with Flutter and communicates with a REST API.

---

## Visual Identity

**Style:** Modern, clean, dark-first. Inspired by music streaming apps (YouTube Music, Spotify) mixed with a download manager aesthetic. Feel premium but not heavy.

**Color palette:**
- Background: `#0F0F0F` (near-black)
- Surface cards: `#1A1A1A`
- Primary accent: `#FF4444` (YouTube red, used for CTAs and progress)
- Secondary accent: `#FF8C00` (amber, for audio/playlist badges)
- Text primary: `#FFFFFF`
- Text secondary: `#9E9E9E`
- Success: `#4CAF50`
- Error: `#F44336`

**Typography:** Rounded sans-serif (e.g. Inter or DM Sans). Bold titles, light captions.

**Corners:** Generous border radius (16–24px on cards, 12px on buttons).

**Iconography:** Outlined icons, slightly thick stroke. No filled icons except for active states.

---

## Screens to Design (6 screens)

---

### Screen 1 — Home / URL Input

**Purpose:** The entry point. User pastes a URL and the app detects the platform.

**Layout:**
- Top: App logo + name "MediaDownloader" left-aligned. Settings icon top-right.
- Center hero area: Large rounded text field with a paste icon button inside (right side). Placeholder: *"Colle un lien YouTube, TikTok, Instagram…"*
- Below the field: A row of 4 platform pills (logos only): YouTube · TikTok · Instagram · Twitter/X. YouTube is fully colored, the others are greyed out with a small "bientôt" badge.
- A large primary CTA button below: **"Analyser le lien"** (red, full width, 56px tall, rounded-full).
- Bottom section: **"Téléchargements récents"** — horizontal scroll of 3 mini-cards showing thumbnail + title + a colored status dot (green = done, orange = in progress).
- Bottom navigation bar: 3 tabs — Accueil (home icon, active), Téléchargements (download icon), Paramètres (gear icon).

---

### Screen 2 — Media Info Sheet

**Purpose:** After URL analysis, a bottom sheet slides up showing media details and format picker.

**Layout (bottom sheet, ~85% screen height):**
- Drag handle at top center.
- Video thumbnail (16:9, rounded 12px) with duration badge bottom-right (e.g. "12:34").
- Title (2 lines max, bold 18px).
- Uploader name + view count in a subtle row below.
- Platform badge top-right of thumbnail (YouTube red pill).
- **Section "Qualité vidéo":** Horizontal scroll of quality chips: `Meilleure qualité` · `1080p` · `720p` · `480p` · `Audio seul`. Selected chip is filled red, others are outlined.
- **Section "Format audio"** (visible only if "Audio seul" is selected): 3 radio chips — MP3 · AAC · OPUS.
- Optional: Toggle switch **"Extraire l'audio uniquement"** with a waveform icon.
- Sticky bottom bar: Two buttons side by side — **"Annuler"** (outlined, grey) + **"Télécharger"** (filled red). Above the buttons: estimated file size in small grey text ("~245 MB").

---

### Screen 3 — Download Progress

**Purpose:** Shows the active download job with live progress.

**Layout:**
- Back arrow top-left. Screen title "Téléchargement en cours".
- Large card (surface color, rounded 24px):
  - Thumbnail left (64x64, rounded 8px) + title + platform badge.
  - Below: circular progress ring (large, 120px diameter) with percentage inside in bold. The ring uses the primary red accent.
  - Below the ring: status label that animates between states — *"En attente…"* / *"Téléchargement…"* / *"Fusion audio/vidéo…"* / *"Terminé !"*
  - Speed + ETA in a row: `↓ 2.3 MB/s` · `⏱ 1 min 12 s`
- Below the card: **"Annuler"** text button in muted red.
- When status = DONE: the card transforms — circular progress becomes a green checkmark ✓, speed/ETA disappears, a new button appears: **"Ouvrir le fichier"** (green, full width).

---

### Screen 4 — Playlist Info & Selection

**Purpose:** Displays playlist contents before downloading.

**Layout:**
- Header: playlist thumbnail (full-width banner, 180px tall, darkened overlay) with playlist title + video count overlaid bottom-left in white.
- Below: channel name + a **"Tout sélectionner"** checkbox.
- Scrollable list of video items:
  - Each item: thumbnail (72x40, rounded 4px) + title (2 lines) + duration badge + checkbox right.
  - Subtle divider between items.
- Range input field: **"Plage de vidéos"** — two number inputs side by side ("De" · "À") with a subtle separator, inside a rounded card.
- Sticky bottom bar: quality chip selector (compact, same as Screen 2) + **"Télécharger la sélection (N vidéos)"** button.

---

### Screen 5 — Downloads List (Active + History)

**Purpose:** Lists all ongoing and completed downloads.

**Layout:**
- Screen title "Téléchargements" + a filter row: `Tous` · `En cours` · `Terminés` · `Erreurs` (pill tabs, active = red filled).
- **Active downloads section** (if any): each item is a card with:
  - Thumbnail + title.
  - Linear progress bar (thin, red) below the title.
  - Speed + ETA right-aligned.
  - Swipe-left to cancel.
- **Completed section**: list items with thumbnail + title + file size + green checkmark. Long-press reveals: Share / Open / Delete.
- **Error items**: red left border on card + error message in small text + a "Réessayer" button.
- Empty state (no downloads yet): centered illustration of a cloud with a down arrow, text *"Aucun téléchargement pour l'instant"*.

---

### Screen 6 — Settings

**Purpose:** Configure app behavior.

**Layout:**
- Screen title "Paramètres".
- Grouped list sections with rounded cards:
  - **Téléchargements:** Default quality (dropdown) · Extract audio by default (toggle) · Default audio format (dropdown) · Download directory (path row with edit icon).
  - **Réseau:** Max concurrent downloads (stepper 1–5) · Proxy (text field).
  - **Stockage:** Auto-cleanup after N hours (slider 1–72h) · "Nettoyer maintenant" button (shows freed space).
  - **À propos:** Version · Plateformes supportées (chips with Phase badges) · GitHub link.
- Each section has a subtle header label in uppercase small caps (grey).

---

## Global UI Patterns

- **Loading state:** Skeleton screens (shimmer effect in dark grey) instead of spinners.
- **Toast notifications:** Bottom snackbar, rounded pill shape, dark surface with colored left accent.
- **Haptic feedback:** Implied on all primary actions.
- **Pull-to-refresh:** On the downloads list screen.
- **Platform detection feedback:** When a URL is pasted, the matching platform logo animates in (scale + fade) next to the input field.

---

## Deliverable

Generate all 6 screens in a single cohesive design. Show the app on a modern Android device frame (Pixel 9 Pro). Include both a light-background overview tile and the full dark-mode screens.
