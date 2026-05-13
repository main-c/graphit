import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Écran d'affichage et de sélection d'une playlist.
/// TODO: implémenter la liste sélectionnable et le range picker.
class PlaylistScreen extends StatelessWidget {
  const PlaylistScreen({super.key, this.playlistData});
  final Map<String, dynamic>? playlistData;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Playlist', style: AppTextStyles.headlineLarge),
      ),
      body: Center(
        child: Text(
          'Playlist — à implémenter (Phase 1.1)',
          style: AppTextStyles.subtitleMuted,
        ),
      ),
    );
  }
}
