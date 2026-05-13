import 'package:flutter/material.dart';

/// Tokens de couleur extraits fidèlement depuis les HTML Stitch.
/// Concept "Cinematic Collector" — palette "Depth of Noir".
abstract final class AppColors {
  // ── Surfaces (hiérarchie d'élévation tonal) ──────────────────────────────
  /// Fond principal de l'application
  static const surface = Color(0xFF131313);
  static const surfaceDim = Color(0xFF131313);
  static const surfaceContainerLowest = Color(0xFF0E0E0E);
  static const surfaceContainerLow = Color(0xFF1C1B1B);
  static const surfaceContainer = Color(0xFF201F1F);
  static const surfaceContainerHigh = Color(0xFF2A2A2A);
  static const surfaceContainerHighest = Color(0xFF353534);
  static const surfaceBright = Color(0xFF3A3939);

  // ── Couleur primaire (salmon → rouge CTA) ─────────────────────────────────
  static const primary = Color(0xFFFFB3AD);
  static const primaryContainer = Color(0xFFFF5450);
  static const primaryFixedDim = Color(0xFFFFB3AD);
  static const onPrimary = Color(0xFF680009);
  static const onPrimaryContainer = Color(0xFF5C0007);
  static const inversePrimary = Color(0xFFBE0B1D);

  /// Gradient signature des boutons CTA (135°)
  static const List<Color> primaryGradient = [primary, primaryContainer];

  // ── Couleur secondaire (amber / audio) ────────────────────────────────────
  static const secondary = Color(0xFFFFB77D);
  static const secondaryContainer = Color(0xFFFD8B00);
  static const onSecondary = Color(0xFF4D2600);

  // ── Couleur tertiaire (teal / actions spéciales) ──────────────────────────
  static const tertiary = Color(0xFF63D9CF);
  static const tertiaryContainer = Color(0xFF15A298);

  // ── Texte ─────────────────────────────────────────────────────────────────
  static const onSurface = Color(0xFFE5E2E1);
  static const onSurfaceVariant = Color(0xFFE5BDB9);
  static const onBackground = Color(0xFFE5E2E1);

  // ── Contours ──────────────────────────────────────────────────────────────
  static const outline = Color(0xFFAC8885);
  static const outlineVariant = Color(0xFF5C403D);

  // ── Erreurs ───────────────────────────────────────────────────────────────
  static const error = Color(0xFFFFB4AB);
  static const errorContainer = Color(0xFF93000A);
  static const onError = Color(0xFF690005);

  // ── Statuts de téléchargement ─────────────────────────────────────────────
  static const statusDone = Color(0xFF63D9CF);
  static const statusInProgress = Color(0xFFF97316);
  static const statusError = Color(0xFFF44336);
  static const statusPending = Color(0xFF9E9E9E);

  // ── Divers ────────────────────────────────────────────────────────────────
  static const inverseOnSurface = Color(0xFF313030);
  static const inverseSurface = Color(0xFFE5E2E1);
  static const surfaceTint = Color(0xFFFFB3AD);
}
