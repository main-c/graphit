import 'dart:async';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../../shared/models/job.dart';
import '../../../shared/models/media_info.dart';
import '../../../shared/models/download_history_entry.dart';
import '../../../shared/providers/active_download_provider.dart';
import '../../../shared/providers/download_history_provider.dart';
import '../../home/providers/home_provider.dart';

/// Provider de polling d'un job individuel.
final jobPollingProvider =
    StreamProvider.autoDispose.family<Job, String>((ref, jobId) async* {
  final api = ref.watch(apiServiceProvider);
  while (true) {
    try {
      final job = await api.getJobStatus(jobId);
      yield job;
      if (job.isDone || job.isError) break;
    } catch (_) {}
    await Future.delayed(ApiConstants.pollInterval);
  }
});

/// Écran de suivi d'un téléchargement en temps réel.
class DownloadProgressScreen extends ConsumerWidget {
  const DownloadProgressScreen({
    super.key,
    required this.jobId,
    this.thumbnail,
    this.formatLabel,
    this.estimatedSize,
    this.initialTitle,
    this.platform,
  });
  final String jobId;
  final String? thumbnail;
  final String? formatLabel;
  final int? estimatedSize;
  final String? initialTitle;
  final String? platform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobAsync = ref.watch(jobPollingProvider(jobId));

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: const Text('Téléchargement'),
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_outlined),
            color: AppColors.onSurfaceVariant,
            tooltip: 'Historique',
            onPressed: () => context.go('/downloads'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: jobAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorBody(message: e.toString()),
        data: (job) => _JobBody(
          job: job,
          thumbnail: thumbnail,
          formatLabel: formatLabel,
          estimatedSize: estimatedSize,
          initialTitle: initialTitle,
          platform: platform,
        ),
      ),
    );
  }
}

class _JobBody extends ConsumerStatefulWidget {
  const _JobBody({
    required this.job,
    this.thumbnail,
    this.formatLabel,
    this.estimatedSize,
    this.initialTitle,
    this.platform,
  });
  final Job job;
  final String? thumbnail;
  final String? formatLabel;
  final int? estimatedSize;
  final String? initialTitle;
  final String? platform;

  @override
  ConsumerState<_JobBody> createState() => _JobBodyState();
}

class _JobBodyState extends ConsumerState<_JobBody> {
  bool _isSaving = false;
  bool _saved = false;
  String? _savedPath;
  String? _saveError;
  double _saveProgress = 0;
  bool _historySaved = false; // évite d'ajouter l'entrée deux fois

  @override
  void didUpdateWidget(_JobBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Déclenche l'auto-save dès que le job passe à DONE
    if (!oldWidget.job.isDone && widget.job.isDone && !_isSaving && !_saved) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _saveToDevice();
        ref.read(activeDownloadProvider.notifier).state = null;
      });
    }
    // Enregistre dans l'historique si le backend signale une erreur
    if (!oldWidget.job.isError && widget.job.isError && !_historySaved) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _saveErrorToHistory(widget.job.errorMessage ?? 'Erreur inconnue');
        ref.read(activeDownloadProvider.notifier).state = null;
      });
    }
  }

  Future<void> _saveToDevice() async {
    // Capturer le notifier AVANT tout await — ref devient invalide si le widget
    // est disposé pendant le transfert (navigation arrière).
    final historyNotifier = ref.read(downloadHistoryProvider.notifier);

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      final api = ApiService();
      final rawTitle = widget.job.title ?? 'media';
      final safeTitle =
          rawTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
      final filename = '$safeTitle.${_guessExt(widget.job)}';

      final path = await api.downloadToDevice(
        widget.job.jobId,
        filename,
        onProgress: (received, total) {
          if (total > 0 && mounted) {
            setState(() => _saveProgress = received / total);
          }
        },
      );

      if (mounted) {
        setState(() {
          _isSaving = false;
          _saved = true;
          _savedPath = path;
        });
      }

      // Sauvegarde dans l'historique (succès)
      if (!_historySaved) {
        _historySaved = true;
        historyNotifier.add(
          DownloadHistoryEntry(
            jobId: widget.job.jobId,
            title: widget.job.title ?? 'Sans titre',
            platform: widget.platform ?? widget.job.platform ?? 'unknown',
            completedAt: DateTime.now().toIso8601String(),
            thumbnail: widget.thumbnail ?? widget.job.thumbnail,
            filePath: path,
            formatLabel: widget.formatLabel,
            fileSize: widget.estimatedSize,
            isError: false,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _saveError = e.toString();
        });
      }
      // Sauvegarde dans l'historique (échec du transfert)
      if (!_historySaved) {
        _historySaved = true;
        historyNotifier.add(
          DownloadHistoryEntry(
            jobId: widget.job.jobId,
            title: widget.job.title ?? 'Sans titre',
            platform: widget.platform ?? widget.job.platform ?? 'unknown',
            completedAt: DateTime.now().toIso8601String(),
            thumbnail: widget.thumbnail ?? widget.job.thumbnail,
            formatLabel: widget.formatLabel,
            fileSize: widget.estimatedSize,
            isError: true,
            errorMessage: 'Échec du transfert : $e',
          ),
        );
      }
    }
  }

  void _saveErrorToHistory(String errorMessage) {
    _historySaved = true;
    ref.read(downloadHistoryProvider.notifier).add(
          DownloadHistoryEntry(
            jobId: widget.job.jobId,
            title: widget.job.title ?? widget.initialTitle ?? 'Sans titre',
            platform: widget.platform ?? widget.job.platform ?? 'unknown',
            completedAt: DateTime.now().toIso8601String(),
            thumbnail: widget.thumbnail ?? widget.job.thumbnail,
            formatLabel: widget.formatLabel,
            fileSize: widget.estimatedSize,
            isError: true,
            errorMessage: errorMessage,
          ),
        );
  }

  String _guessExt(Job job) {
    final path = job.filePath ?? '';
    final dot = path.lastIndexOf('.');
    if (dot != -1 && dot < path.length - 1) return path.substring(dot + 1);
    return 'mp4';
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final thumb = widget.thumbnail ?? job.thumbnail;
    final title = widget.initialTitle ?? job.title ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        children: [
          // ── Header : thumbnail + titre + taille/format ─────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (thumb != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedNetworkImage(
                      imageUrl: thumb,
                      width: 80,
                      height: 56,
                      fit: BoxFit.cover,
                      placeholder: (_, a) => Container(
                        width: 80,
                        height: 56,
                        color: AppColors.surfaceContainerHigh,
                      ),
                      errorWidget: (_, a, b) => Container(
                        width: 80,
                        height: 56,
                        color: AppColors.surfaceContainerHigh,
                        child: const Icon(Icons.play_circle_outline,
                            color: AppColors.onSurfaceVariant, size: 20),
                      ),
                    ),
                  ),
                if (thumb != null) const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title.isNotEmpty)
                        Text(
                          title,
                          style: AppTextStyles.bodyMedium
                              .copyWith(fontWeight: FontWeight.w600),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (widget.estimatedSize != null ||
                          widget.formatLabel != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (widget.estimatedSize != null) ...[
                              const Icon(Icons.storage_outlined,
                                  size: 13,
                                  color: AppColors.onSurfaceVariant),
                              const SizedBox(width: 4),
                              Text(
                                _formatSize(widget.estimatedSize!),
                                style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.onSurfaceVariant),
                              ),
                            ],
                            if (widget.estimatedSize != null &&
                                widget.formatLabel != null)
                              const SizedBox(width: 12),
                            if (widget.formatLabel != null) ...[
                              const Icon(Icons.video_file_outlined,
                                  size: 13,
                                  color: AppColors.onSurfaceVariant),
                              const SizedBox(width: 4),
                              Text(
                                widget.formatLabel!,
                                style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.onSurfaceVariant),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

          // ── Ring ──────────────────────────────────────────────────────
          job.isDone
              ? _DoneRing()
              : job.isError
                  ? _ErrorRing()
                  : _ProgressRing(progress: job.progress ?? 0),
          const SizedBox(height: 20),

          // ── Statut ────────────────────────────────────────────────────
          _StatusLabel(status: job.status),
          const SizedBox(height: 12),

          // ── Speed + ETA ───────────────────────────────────────────────
          if (job.isActive)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (job.speed != null) ...[
                  const Icon(Icons.south, size: 14, color: AppColors.secondary),
                  const SizedBox(width: 4),
                  Text(job.speed!,
                      style: AppTextStyles.bodySmall
                          .copyWith(color: AppColors.secondary)),
                  const SizedBox(width: 16),
                ],
                if (job.eta != null && job.eta! > 0) ...[
                  const Icon(Icons.timer_outlined,
                      size: 14, color: AppColors.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text(_formatEta(job.eta!), style: AppTextStyles.bodySmall),
                ],
              ],
            ),
          const SizedBox(height: 32),

          // ── ANNULER (pendant download) ────────────────────────────────
          if (!job.isDone && !job.isError)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'ANNULER',
                style: AppTextStyles.labelLarge.copyWith(
                  color: AppColors.onSurfaceVariant,
                  letterSpacing: 1.2,
                ),
              ),
            ),

          // ── Auto-save feedback ────────────────────────────────────────
          if (job.isDone) ...[
            if (_saved)
              _SavedCard(path: _savedPath!)
            else if (_saveError != null)
              _SaveErrorCard(error: _saveError!, onRetry: _saveToDevice)
            else if (_isSaving)
              _SavingProgress(progress: _saveProgress),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Retour',
                  style: AppTextStyles.bodyMedium
                      .copyWith(color: AppColors.onSurfaceVariant)),
            ),
          ],

          if (job.isError) ...[
            const SizedBox(height: 16),
            _GradientButton(
              label: 'Fermer',
              icon: Icons.close,
              color: AppColors.statusError,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],

          // ── Dossier de sauvegarde ─────────────────────────────────────
          const SizedBox(height: 20),
          Text(
            "Enregistrement dans le dossier 'Downloads/GrapHit'",
            style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.onSurfaceVariant.withValues(alpha: 0.5)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(0)} MB';
  }

  String _formatEta(int seconds) {
    if (seconds >= 3600) {
      return '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}min';
    } else if (seconds >= 60) {
      return '${seconds ~/ 60} min ${seconds % 60} s';
    }
    return '$seconds s';
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(180, 180),
            painter: _GradientArcPainter(progress: progress / 100),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${progress.toInt()}%',
                style: AppTextStyles.progressPercent,
              ),
              Text(
                'EN COURS',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GradientArcPainter extends CustomPainter {
  const _GradientArcPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 16) / 2;
    const strokeWidth = 12.0;
    const startAngle = -math.pi / 2;

    // Track
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF2A2A2A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    if (progress <= 0) return;

    // Gradient arc
    final rect = Rect.fromCircle(center: center, radius: radius);
    final gradient = SweepGradient(
      startAngle: startAngle,
      endAngle: startAngle + 2 * math.pi,
      colors: const [
        Color(0xFF3A3A3A),
        AppColors.primary,
        AppColors.primaryContainer,
      ],
      stops: const [0.0, 0.5, 1.0],
      transform: const GradientRotation(-math.pi / 2),
    );

    canvas.drawArc(
      rect,
      startAngle,
      2 * math.pi * progress,
      false,
      Paint()
        ..shader = gradient.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GradientArcPainter old) => old.progress != progress;
}

class _DoneRing extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.statusDone.withValues(alpha: 0.15),
        // boxShadow: [
        //   BoxShadow(
        //       color: Colors.white.withValues(alpha: 0.6),
        //       blurRadius: 24),
        // ],
      ),
      child: const Icon(Icons.check_circle_outline,
          color: AppColors.statusDone, size: 56),
    );
  }
}

class _ErrorRing extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.error.withValues(alpha: 0.15),
      ),
      child:
          const Icon(Icons.error_outline, color: AppColors.error, size: 56),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.status});
  final JobStatus status;

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      JobStatus.pending => 'En attente…',
      JobStatus.downloading => 'Téléchargement…',
      JobStatus.processing => 'Fusion audio/vidéo…',
      JobStatus.done => 'Terminé !',
      JobStatus.error => 'Erreur',
    };
    final color = switch (status) {
      JobStatus.done => AppColors.statusDone,
      JobStatus.error => AppColors.error,
      _ => AppColors.onSurfaceVariant,
    };
    return Text(label,
        style: AppTextStyles.bodyMedium.copyWith(color: color));
  }
}

class _GradientButton extends StatelessWidget {
  const _GradientButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 56,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Text(label,
                  style: AppTextStyles.labelLarge.copyWith(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 64),
            const SizedBox(height: 16),
            Text('Impossible de récupérer le job',
                style: AppTextStyles.headlineSmall),
            const SizedBox(height: 8),
            Text(message,
                style: AppTextStyles.subtitleMuted,
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// ── Widgets transfert device ─────────────────────────────────────────────────

class _SavingProgress extends StatelessWidget {
  const _SavingProgress({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    final pct = (progress * 100).toInt();
    return Column(
      children: [
        LinearProgressIndicator(
          value: progress > 0 ? progress : null,
          backgroundColor: AppColors.surfaceContainerHigh,
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          borderRadius: BorderRadius.circular(4),
          minHeight: 6,
        ),
        const SizedBox(height: 8),
        Text(
          progress > 0 ? 'Transfert sur l\'appareil… $pct%' : 'Connexion…',
          style:
              AppTextStyles.bodySmall.copyWith(color: AppColors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _SavedCard extends StatelessWidget {
  const _SavedCard({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) {
    final filename = path.split('/').last;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.statusDone.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: AppColors.statusDone.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle,
              color: AppColors.statusDone, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Fichier sauvegardé',
                    style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.statusDone,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(filename,
                    style: AppTextStyles.bodySmall
                        .copyWith(color: AppColors.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SaveErrorCard extends StatelessWidget {
  const _SaveErrorCard({required this.error, required this.onRetry});
  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Échec du transfert',
              style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.error, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text('Réessayer',
                style:
                    AppTextStyles.bodySmall.copyWith(color: AppColors.primary)),
          ),
        ],
      ),
    );
  }
}
