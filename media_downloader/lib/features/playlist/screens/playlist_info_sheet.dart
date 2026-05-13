import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/media_info.dart';
import '../../../shared/models/playlist_info.dart';
import '../../home/providers/home_provider.dart';

// Dérive l'URL thumbnail YouTube depuis l'URL de la vidéo si non fournie
String? _thumbUrl(PlaylistVideoInfo video) {
  if (video.thumbnail != null) return video.thumbnail;
  if (video.url == null) return null;
  final uri = Uri.tryParse(video.url!);
  final id = uri?.queryParameters['v'];
  if (id != null) return 'https://i.ytimg.com/vi/$id/mqdefault.jpg';
  return null;
}

// Bitrates estimés en MB/min selon la qualité (YouTube)
int _estimateMb(Quality quality, bool audioOnly, int? durationSec) {
  if (durationSec == null || durationSec == 0) return 0;
  final mins = durationSec / 60.0;
  final mbPerMin = audioOnly || quality == Quality.audioOnly
      ? 1.0   // ~128 kbps MP3
      : switch (quality) {
          Quality.best  => 35.0,
          Quality.p1080 => 35.0,
          Quality.p720  => 15.0,
          Quality.p480  => 7.0,
          Quality.audioOnly => 1.0,
        };
  return (mins * mbPerMin).round();
}

String _fmtMb(int mb) => mb >= 1024 ? '~${(mb / 1024).toStringAsFixed(1)} GB'
                                     : '~$mb MB';

class PlaylistInfoSheet extends ConsumerStatefulWidget {
  const PlaylistInfoSheet({
    super.key,
    required this.playlistInfo,
    required this.onDownloadStarted,
  });

  final PlaylistInfo playlistInfo;
  final void Function(String batchId, List<String> jobIds, Map<String, dynamic> meta)
      onDownloadStarted;

  @override
  ConsumerState<PlaylistInfoSheet> createState() => _PlaylistInfoSheetState();
}

class _PlaylistInfoSheetState extends ConsumerState<PlaylistInfoSheet> {
  Quality _quality = Quality.best;
  AudioFormat _audioFormat = AudioFormat.mp3;
  bool _extractAudio = false;
  bool _isLoading = false;

  // indices 1-based des vidéos sélectionnées
  late Set<int> _selected;

  bool get _isAudioMode => _extractAudio || _quality == Quality.audioOnly;

  @override
  void initState() {
    super.initState();
    _selected = Set.from(
      List.generate(widget.playlistInfo.videos.length, (i) => i + 1),
    );
  }

  int get _totalEstimatedMb => widget.playlistInfo.videos
      .where((v) => _selected.contains(v.index))
      .map((v) => _estimateMb(_quality, _isAudioMode, v.duration))
      .fold(0, (a, b) => a + b);

  List<Map<String, dynamic>> _selectedVideoItems() {
    return widget.playlistInfo.videos
        .where((v) => _selected.contains(v.index) && v.url != null)
        .map((v) => {
              'url': v.url!,
              'title': v.title,
              if (_thumbUrl(v) != null) 'thumbnail': _thumbUrl(v),
            })
        .toList();
  }

  Future<void> _startDownload() async {
    if (_selected.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiServiceProvider);
      final result = await api.startPlaylistDownload(
        url: widget.playlistInfo.url,
        quality: _quality.apiValue,
        extractAudio: _extractAudio,
        audioFormat: _audioFormat.apiValue,
        videoItems: _selectedVideoItems(),
      );
      final batchId = result['batch_id'] as String;
      final jobIds = List<String>.from(result['job_ids'] as List? ?? []);
      widget.onDownloadStarted(batchId, jobIds, {
        'thumbnail': widget.playlistInfo.videos.firstOrNull?.thumbnail,
        'title': widget.playlistInfo.playlistTitle,
        'platform': widget.playlistInfo.platform.name,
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
    final info = widget.playlistInfo;
    final totalMb = _totalEstimatedMb;

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            // ── Header fixe ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Badge + compteur + taille totale estimée
                  Row(
                    children: [
                      _Badge(label: 'Playlist'),
                      const SizedBox(width: 10),
                      Text('${_selected.length}/${info.videoCount} vidéos',
                          style: AppTextStyles.subtitleMuted),
                      const Spacer(),
                      if (totalMb > 0)
                        Text(
                          _fmtMb(totalMb),
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(info.playlistTitle,
                      style: AppTextStyles.headlineMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 12),

                  // Qualité
                  Text('Qualité vidéo', style: AppTextStyles.headlineSmall),
                  const SizedBox(height: 12),
                  _QualitySelector(
                    selected: _quality,
                    onSelect: (q) => setState(() {
                      _quality = q;
                      _extractAudio = false; // reset à chaque changement de qualité
                    }),
                  ),
                  const SizedBox(height: 16),

                  // Toggle audio — masqué si déjà en mode audio
                  if (!_isAudioMode)
                    _AudioToggle(
                      value: _extractAudio,
                      onChanged: (v) => setState(() => _extractAudio = v),
                    ),

                  if (_isAudioMode) ...[
                    const SizedBox(height: 16),
                    Text('Format audio', style: AppTextStyles.headlineSmall),
                    const SizedBox(height: 12),
                    _AudioFormatSelector(
                      selected: _audioFormat,
                      onSelect: (f) => setState(() => _audioFormat = f),
                    ),
                  ],

                  const SizedBox(height: 12),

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
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: AppColors.primary,
                                  ),
                                ),
                              )
                            : _DownloadButton(
                                onTap: _selected.isNotEmpty
                                    ? _startDownload
                                    : null,
                                count: _selected.length,
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Sélectionner tout / désélectionner tout
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Vidéos',
                          style: AppTextStyles.headlineSmall),
                      TextButton(
                        onPressed: () => setState(() {
                          if (_selected.length ==
                              info.videos.length) {
                            _selected.clear();
                          } else {
                            _selected = Set.from(
                              List.generate(
                                  info.videos.length, (i) => i + 1),
                            );
                          }
                        }),
                        child: Text(
                          _selected.length == info.videos.length
                              ? 'Tout désélectionner'
                              : 'Tout sélectionner',
                        ),
                      ),
                    ],
                  ),
                  Divider(
                    color: AppColors.outlineVariant.withValues(alpha: 0.2),
                    height: 1,
                  ),
                ],
              ),
            ),

            // ── Liste vidéos ─────────────────────────────────────────────────
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                itemCount: info.videos.length,
                itemBuilder: (context, i) {
                  final video = info.videos[i];
                  final isChecked = _selected.contains(video.index);
                  final estMb =
                      _estimateMb(_quality, _isAudioMode, video.duration);
                  return _VideoRow(
                    video: video,
                    index: i + 1,
                    isChecked: isChecked,
                    estimatedMb: estMb,
                    onToggle: () => setState(() {
                      if (isChecked) {
                        _selected.remove(video.index);
                      } else {
                        _selected.add(video.index);
                      }
                    }),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _Badge extends StatelessWidget {
  const _Badge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border:
              Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
        ),
        child: Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.primary,
            letterSpacing: 1.0,
          ),
        ),
      );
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
  final void Function(bool)? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.graphic_eq,
              color: onChanged != null
                  ? AppColors.secondary
                  : AppColors.onSurface.withValues(alpha: 0.3),
              size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text("Extraire l'audio uniquement",
                style: AppTextStyles.bodyMedium.copyWith(
                  color: onChanged != null
                      ? AppColors.onSurface
                      : AppColors.onSurface.withValues(alpha: 0.4),
                )),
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
                    ? AppColors.secondaryContainer
                        .withValues(alpha: 0.2)
                    : AppColors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
                border: isSelected
                    ? Border.all(
                        color:
                            AppColors.secondary.withValues(alpha: 0.5))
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

class _VideoRow extends StatelessWidget {
  const _VideoRow({
    required this.video,
    required this.index,
    required this.isChecked,
    required this.estimatedMb,
    required this.onToggle,
  });

  final PlaylistVideoInfo video;
  final int index;
  final bool isChecked;
  final int estimatedMb;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            // Checkbox
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: isChecked
                    ? AppColors.primary.withValues(alpha: 0.15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: isChecked
                      ? AppColors.primary.withValues(alpha: 0.7)
                      : AppColors.onSurface.withValues(alpha: 0.2),
                  width: 1.5,
                ),
              ),
              child: isChecked
                  ? Icon(Icons.check,
                      size: 13, color: AppColors.primary)
                  : null,
            ),
            const SizedBox(width: 10),

            // Thumbnail
            Opacity(
              opacity: isChecked ? 1.0 : 0.35,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 80,
                  height: 45,
                  child: _thumbUrl(video) != null
                      ? CachedNetworkImage(
                          imageUrl: _thumbUrl(video)!,
                          fit: BoxFit.cover,
                          fadeInDuration:
                              const Duration(milliseconds: 200),
                          placeholder: (context, url) => _shimmer(),
                          errorWidget: (context, url, err) =>
                              _placeholder(),
                        )
                      : _placeholder(),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Titre + meta
            Expanded(
              child: Opacity(
                opacity: isChecked ? 1.0 : 0.4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      style: AppTextStyles.labelMedium
                          .copyWith(fontWeight: FontWeight.w500),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (video.durationLabel.isNotEmpty) ...[
                          Text(video.durationLabel,
                              style: AppTextStyles.metaLabel),
                          if (estimatedMb > 0)
                            Text(' · ',
                                style: AppTextStyles.metaLabel),
                        ],
                        if (estimatedMb > 0)
                          Text(
                            _fmtMb(estimatedMb),
                            style: AppTextStyles.metaLabel.copyWith(
                              color: AppColors.primary
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shimmer() => Container(
        color: AppColors.surfaceContainerHigh,
        child: const Center(
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: AppColors.surfaceBright,
            ),
          ),
        ),
      );

  Widget _placeholder() => Container(
        color: AppColors.surfaceContainerHigh,
        child: const Icon(Icons.play_circle_outline,
            color: AppColors.surfaceBright, size: 20),
      );
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({required this.onTap, required this.count});
  final VoidCallback? onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final active = onTap != null;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        splashColor: AppColors.primary.withValues(alpha: 0.1),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 48,
          decoration: BoxDecoration(
            color: active
                ? AppColors.primary.withValues(alpha: 0.12)
                : AppColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: active
                  ? AppColors.primary.withValues(alpha: 0.35)
                  : Colors.transparent,
            ),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.download_outlined,
                    color: active
                        ? AppColors.primary
                        : AppColors.onSurface.withValues(alpha: 0.3),
                    size: 20),
                const SizedBox(width: 8),
                Text(
                  count > 0
                      ? 'Télécharger ($count)'
                      : 'Aucune sélection',
                  style: AppTextStyles.labelLarge.copyWith(
                    color: active
                        ? AppColors.primary
                        : AppColors.onSurface.withValues(alpha: 0.3),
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
