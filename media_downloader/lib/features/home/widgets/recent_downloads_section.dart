import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:open_filex/open_filex.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/download_history_entry.dart';
import '../../../shared/providers/active_download_provider.dart';
import '../../../shared/providers/download_history_provider.dart';

/// Section "Téléchargements récents" avec scroll horizontal de mini-cards.
/// Masquée si l'historique est vide.
class RecentDownloadsSection extends ConsumerWidget {
  const RecentDownloadsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(downloadHistoryProvider);
    final activeDownload = ref.watch(activeDownloadProvider);

    return historyAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (entries) {
        final recent = entries.take(5).toList();
        final hasContent = activeDownload != null || recent.isNotEmpty;
        if (!hasContent) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Téléchargements récents',
                    style: AppTextStyles.headlineSmall),
                TextButton(
                  onPressed: () => context.go('/downloads'),
                  child: Text(
                    'Tout voir',
                    style: AppTextStyles.metaLabel.copyWith(
                      color: AppColors.primary,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Carousel horizontal
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: recent.length + (activeDownload != null ? 1 : 0),
                separatorBuilder: (_, a) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  // Card "En cours" en premier
                  if (activeDownload != null && i == 0) {
                    return _ActiveDownloadCard(active: activeDownload);
                  }
                  final idx = activeDownload != null ? i - 1 : i;
                  return _RecentDownloadCard(entry: recent[idx]);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

// ── Card téléchargement en cours ──────────────────────────────────────────────

class _ActiveDownloadCard extends StatelessWidget {
  const _ActiveDownloadCard({required this.active});
  final ActiveDownload active;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push(
        '/download/${active.jobId}',
        extra: active.toMeta(),
      ),
      child: Container(
        width: 200,
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.25),
            width: 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail avec overlay animé
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                    child: active.thumbnail != null
                        ? Image.network(
                            active.thumbnail!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, a, b) => Container(
                              color: AppColors.surfaceContainerHigh,
                            ),
                          )
                        : Container(color: AppColors.surfaceContainerHigh),
                  ),
                  // Gradient overlay
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.7),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Badge "En cours"
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 8,
                            height: 8,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: AppColors.statusInProgress,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'En cours',
                            style: AppTextStyles.metaLabel.copyWith(
                              color: AppColors.statusInProgress,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Métadonnées
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active.title ?? 'Téléchargement en cours…',
                    style: AppTextStyles.labelLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    active.formatLabel ?? active.platform ?? '',
                    style: AppTextStyles.metaLabel,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentDownloadCard extends StatelessWidget {
  const _RecentDownloadCard({required this.entry});
  final DownloadHistoryEntry entry;

  Future<void> _openFile(BuildContext context) async {
    final path = entry.filePath;
    if (path == null || !File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Fichier introuvable — peut-être supprimé.')),
      );
      return;
    }
    await OpenFilex.open(path);
  }

  @override
  Widget build(BuildContext context) {
    final canOpen = entry.filePath != null && !entry.isError;

    return GestureDetector(
      onTap: canOpen ? () => _openFile(context) : null,
      child: Container(
      width: 200,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thumbnail
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(16)),
                  child: entry.thumbnail != null
                      ? CachedNetworkImage(
                          imageUrl: entry.thumbnail!,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(
                            color: AppColors.surfaceContainerHigh,
                            child: const Icon(Icons.play_circle_outline,
                                color: AppColors.surfaceBright, size: 40),
                          ),
                          errorWidget: (_, _, _) => Container(
                            color: AppColors.surfaceContainerHigh,
                            child: const Icon(Icons.play_circle_outline,
                                color: AppColors.surfaceBright, size: 40),
                          ),
                        )
                      : Container(
                          color: AppColors.surfaceContainerHigh,
                          child: const Icon(Icons.play_circle_outline,
                              color: AppColors.surfaceBright, size: 40),
                        ),
                ),
                // Gradient overlay
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(16)),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.6),
                        ],
                      ),
                    ),
                  ),
                ),
                // Badge statut
                Positioned(
                  bottom: 8,
                  left: 8,
                  child: _StatusBadge(isError: entry.isError),
                ),
              ],
            ),
          ),

          // Métadonnées
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: AppTextStyles.labelLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  _metaLabel(entry),
                  style: AppTextStyles.metaLabel,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }

  String _metaLabel(DownloadHistoryEntry e) {
    final parts = <String>[];
    final platform = e.platform;
    if (platform.isNotEmpty && platform != 'unknown') {
      parts.add(_capitalize(platform));
    }
    if (e.fileSize != null) {
      parts.add(_formatSize(e.fileSize!));
    } else if (e.formatLabel != null) {
      parts.add(e.formatLabel!);
    }
    return parts.join(' · ');
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _formatSize(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1)} GB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(0)} MB';
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.isError});
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.statusError : AppColors.statusDone;
    final label = isError ? 'Erreur' : 'Terminé';

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: Colors.black.withValues(alpha: 0.5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: color.withValues(alpha: 0.6), blurRadius: 6),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppTextStyles.metaLabel.copyWith(
                color: Colors.white,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
