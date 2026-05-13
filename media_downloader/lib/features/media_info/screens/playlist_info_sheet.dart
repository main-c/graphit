import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/media_info.dart';
import '../../../shared/models/playlist_info.dart';
import '../../home/providers/home_provider.dart';

class PlaylistInfoSheet extends ConsumerStatefulWidget {
  const PlaylistInfoSheet({
    super.key,
    required this.playlistInfo,
    required this.onDownloadStarted,
  });

  final PlaylistInfo playlistInfo;
  final void Function(String batchId) onDownloadStarted;

  @override
  ConsumerState<PlaylistInfoSheet> createState() => _PlaylistInfoSheetState();
}

class _PlaylistInfoSheetState extends ConsumerState<PlaylistInfoSheet> {
  Quality _selectedQuality = Quality.best;
  AudioFormat _selectedAudioFormat = AudioFormat.mp3;
  bool _extractAudio = false;
  bool _isLoading = false;

  Future<void> _startDownload() async {
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiServiceProvider);
      final result = await api.startPlaylistDownload(
        url: widget.playlistInfo.url,
        quality: _selectedQuality.apiValue,
        extractAudio: _extractAudio,
        audioFormat: _selectedAudioFormat.apiValue,
      );
      final batchId = result['batch_id'] as String?;
      if (batchId != null) {
        widget.onDownloadStarted(batchId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.playlistInfo;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            // ── Header fixe ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.queue_music_rounded,
                          color: AppColors.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          info.playlistTitle,
                          style: AppTextStyles.headlineSmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${info.videoCount} vidéo${info.videoCount > 1 ? 's' : ''}',
                    style: AppTextStyles.subtitleMuted,
                  ),
                  const SizedBox(height: 16),

                  // Qualité
                  Text('Qualité', style: AppTextStyles.headlineSmall),
                  const SizedBox(height: 10),
                  _QualityRow(
                    selected: _selectedQuality,
                    onSelect: (q) => setState(() {
                      _selectedQuality = q;
                      if (q == Quality.audioOnly) _extractAudio = false;
                    }),
                  ),
                  const SizedBox(height: 12),

                  // Toggle audio
                  _AudioToggle(
                    value: _extractAudio,
                    onChanged: (v) => setState(() => _extractAudio = v),
                  ),

                  if (_extractAudio ||
                      _selectedQuality == Quality.audioOnly) ...[
                    const SizedBox(height: 12),
                    _AudioFormatRow(
                      selected: _selectedAudioFormat,
                      onSelect: (f) =>
                          setState(() => _selectedAudioFormat = f),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Boutons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Annuler'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: _isLoading
                            ? const Center(
                                child: CircularProgressIndicator())
                            : _DownloadButton(onTap: _startDownload),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 4),
                ],
              ),
            ),

            // ── Liste des vidéos scrollable ──────────────────────────────────
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                itemCount: info.videos.length,
                itemBuilder: (context, i) =>
                    _VideoRow(video: info.videos[i]),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ── Widgets internes ──────────────────────────────────────────────────────────

class _QualityRow extends StatelessWidget {
  const _QualityRow({required this.selected, required this.onSelect});
  final Quality selected;
  final void Function(Quality) onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: Quality.values.map((q) {
          final isSelected = q == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => onSelect(q),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                          colors: AppColors.primaryGradient)
                      : null,
                  color: isSelected ? null : AppColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  q.label,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: isSelected
                        ? Colors.white
                        : AppColors.onSurface.withValues(alpha: 0.7),
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _AudioToggle extends StatelessWidget {
  const _AudioToggle({required this.value, required this.onChanged});
  final bool value;
  final void Function(bool) onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.graphic_eq, color: AppColors.secondary, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Audio uniquement', style: AppTextStyles.bodyMedium),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.primaryContainer,
            activeTrackColor:
                AppColors.primaryContainer.withValues(alpha: 0.3),
          ),
        ],
      ),
    );
  }
}

class _AudioFormatRow extends StatelessWidget {
  const _AudioFormatRow({required this.selected, required this.onSelect});
  final AudioFormat selected;
  final void Function(AudioFormat) onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: AudioFormat.values.map((f) {
        final isSelected = f == selected;
        return Padding(
          padding: const EdgeInsets.only(right: 10),
          child: GestureDetector(
            onTap: () => onSelect(f),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.secondaryContainer.withValues(alpha: 0.2)
                    : AppColors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
                border: isSelected
                    ? Border.all(
                        color: AppColors.secondary.withValues(alpha: 0.5))
                    : null,
              ),
              child: Text(
                f.label,
                style: AppTextStyles.labelMedium.copyWith(
                  color: isSelected
                      ? AppColors.secondary
                      : AppColors.onSurface.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.download_outlined,
                    color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Tout télécharger',
                  style: AppTextStyles.labelLarge.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VideoRow extends StatelessWidget {
  const _VideoRow({required this.video});
  final PlaylistVideoInfo video;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          // Index
          SizedBox(
            width: 24,
            child: Text(
              '${video.index}',
              style: AppTextStyles.metaLabel,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 10),

          // Thumbnail
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 80,
              height: 46,
              color: AppColors.surfaceContainerHigh,
              child: video.thumbnail != null
                  ? CachedNetworkImage(
                      imageUrl: video.thumbnail!,
                      fit: BoxFit.cover,
                      errorWidget: (context, error, stack) => const Icon(
                        Icons.play_circle_outline,
                        color: AppColors.surfaceBright,
                        size: 20,
                      ),
                    )
                  : const Icon(
                      Icons.play_circle_outline,
                      color: AppColors.surfaceBright,
                      size: 20,
                    ),
            ),
          ),
          const SizedBox(width: 12),

          // Titre + durée
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  video.title,
                  style: AppTextStyles.labelMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (video.durationLabel.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    video.durationLabel,
                    style: AppTextStyles.metaLabel,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
