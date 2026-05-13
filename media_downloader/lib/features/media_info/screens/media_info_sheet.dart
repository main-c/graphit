import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/device_id_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/media_info.dart';
import '../../home/providers/home_provider.dart';

/// Bottom sheet affichant les métadonnées d'un média et permettant
/// de sélectionner la qualité avant de lancer le téléchargement.
class MediaInfoSheet extends ConsumerStatefulWidget {
  const MediaInfoSheet({
    super.key,
    required this.mediaInfo,
    required this.onDownloadStarted,
  });

  final MediaInfo mediaInfo;
  final void Function(String jobId, Map<String, dynamic> meta) onDownloadStarted;

  @override
  ConsumerState<MediaInfoSheet> createState() => _MediaInfoSheetState();
}

class _MediaInfoSheetState extends ConsumerState<MediaInfoSheet> {
  Quality _selectedQuality = Quality.best;
  AudioFormat _selectedAudioFormat = AudioFormat.mp3;
  bool _extractAudio = false;
  bool _isLoading = false;

  bool get _isAudioMode =>
      _extractAudio || _selectedQuality == Quality.audioOnly;

  /// Calcule la taille estimée du format sélectionné (en octets).
  int? get _estimatedSize {
    final formats = widget.mediaInfo.formats;
    if (formats.isEmpty) return null;
    if (_isAudioMode) {
      return formats
          .where((f) => f.vcodec == 'none' || f.vcodec == null)
          .map((f) => f.effectiveSize)
          .whereType<int>()
          .fold<int?>(null, (best, s) => best == null || s > best ? s : best);
    }
    if (_selectedQuality == Quality.best) {
      return formats
          .map((f) => f.effectiveSize)
          .whereType<int>()
          .fold<int?>(null, (best, s) => best == null || s > best ? s : best);
    }
    final label = _selectedQuality.label.replaceAll('p', '');
    return formats
        .where((f) => f.note?.contains(label) == true)
        .map((f) => f.effectiveSize)
        .whereType<int>()
        .firstOrNull;
  }

  String get _formatLabel {
    if (_isAudioMode) return _selectedAudioFormat.label;
    if (_selectedQuality == Quality.best) return 'MP4';
    return 'MP4 / ${_selectedQuality.label}';
  }

  Future<void> _startDownload() async {
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiServiceProvider);
      final deviceId = await DeviceIdService.getOrCreate();
      final jobId = await api.startDownload(
        url: widget.mediaInfo.url,
        quality: _selectedQuality.apiValue,
        extractAudio: _extractAudio,
        audioFormat: _selectedAudioFormat.apiValue,
        deviceId: deviceId,
        title: widget.mediaInfo.title,
        thumbnail: widget.mediaInfo.thumbnail,
      );
      widget.onDownloadStarted(jobId, {
        'thumbnail': widget.mediaInfo.thumbnail,
        'formatLabel': _formatLabel,
        'estimatedSize': _estimatedSize,
        'title': widget.mediaInfo.title,
        'platform': widget.mediaInfo.platform.name,
      });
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
    final info = widget.mediaInfo;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail + titre
              _MediaHeader(info: info),
              const SizedBox(height: 24),

              // Sélecteur qualité vidéo
              Text('Qualité vidéo', style: AppTextStyles.headlineSmall),
              const SizedBox(height: 12),
              _QualitySelector(
                selected: _selectedQuality,
                onSelect: (q) => setState(() {
                  _selectedQuality = q;
                  if (q == Quality.audioOnly) _extractAudio = false;
                }),
              ),
              const SizedBox(height: 20),

              if(_isAudioMode)   // Toggle audio
              _AudioToggle(
                value: _extractAudio,
                onChanged: (v) => setState(() => _extractAudio = v),
              ),  
            

              // Format audio (si mode audio)
              if (_isAudioMode) ...[
                const SizedBox(height: 16),
                Text('Format audio', style: AppTextStyles.headlineSmall),
                const SizedBox(height: 12),
                _AudioFormatSelector(
                  selected: _selectedAudioFormat,
                  onSelect: (f) =>
                      setState(() => _selectedAudioFormat = f),
                ),
              ],

              const SizedBox(height: 32),

              // Taille estimée du fichier
              _EstimatedSizeRow(bytes: _estimatedSize),
              const SizedBox(height: 4),
               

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
                        ? const Center(child: CircularProgressIndicator())
                        : _GradientButton(
                            onTap: _startDownload,
                            label: 'Télécharger',
                            icon: Icons.download_outlined,
                          ),
                  ),
                ],
              )
            ],
          ),
        );
      },
    );
  }
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _MediaHeader extends StatelessWidget {
  const _MediaHeader({required this.info});
  final MediaInfo info;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Thumbnail
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 120,
            height: 68,
            color: AppColors.surfaceContainerHigh,
            child: info.thumbnail != null
                ? Image.network(info.thumbnail!, fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                          Icons.play_circle_outline,
                          color: AppColors.surfaceBright,
                        ))
                : const Icon(Icons.play_circle_outline,
                    color: AppColors.surfaceBright),
          ),
        ),
        const SizedBox(width: 14),
        // Titre + meta
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(info.title,
                  style: AppTextStyles.headlineSmall, maxLines: 3,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              if (info.uploader != null)
                Text(info.uploader!, style: AppTextStyles.subtitleMuted),
              if (info.duration != null)
                Text(info.durationLabel,
                    style: AppTextStyles.metaLabel.copyWith(
                      color: AppColors.secondary,
                    )),
            ],
          ),
        ),
      ],
    );
  }
}

class _QualitySelector extends StatelessWidget {
  const _QualitySelector(
      {required this.selected, required this.onSelect});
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
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                          colors: AppColors.primaryGradient)
                      : null,
                  color: isSelected
                      ? null
                      : AppColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  q.label,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: isSelected
                        ? Colors.white
                        : AppColors.onSurface.withValues(alpha: 0.7),
                    fontWeight: isSelected
                        ? FontWeight.w700
                        : FontWeight.w500,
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
  const _AudioToggle(
      {required this.value, required this.onChanged});
  final bool value;
  final void Function(bool) onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.graphic_eq, color: AppColors.secondary, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Extraire l\'audio uniquement',
                style: AppTextStyles.bodyMedium),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.primaryContainer,
            activeTrackColor: AppColors.primaryContainer.withValues(alpha: 0.3),
          ),
        ],
      ),
    );
  }
}

class _AudioFormatSelector extends StatelessWidget {
  const _AudioFormatSelector(
      {required this.selected, required this.onSelect});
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
              padding: const EdgeInsets.symmetric(
                  horizontal: 20, vertical: 10),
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

class _EstimatedSizeRow extends StatelessWidget {
  const _EstimatedSizeRow({required this.bytes});
  final int? bytes;

  String _label(int b) {
    if (b >= 1024 * 1024 * 1024) {
      return '~${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
    }
    return '~${(b / 1024 / 1024).toStringAsFixed(0)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Taille estimée du fichier',
          style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.onSurfaceVariant),
        ),
        Text(
          bytes != null ? _label(bytes!) : '—',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _GradientButton extends StatelessWidget {
  const _GradientButton(
      {required this.onTap, required this.label, required this.icon});
  final VoidCallback onTap;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        splashColor: AppColors.primaryContainer.withValues(alpha: 0.2),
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
                Icon(icon, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Text(label,
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
