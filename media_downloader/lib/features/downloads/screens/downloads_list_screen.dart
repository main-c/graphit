import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/download_history_entry.dart';
import '../../../shared/models/job.dart';
import '../../../shared/models/media_info.dart';
import '../../../shared/providers/active_batch_provider.dart';
import '../../../shared/providers/download_history_provider.dart';
import '../../home/providers/home_provider.dart';

enum _Filter { all, done, error }

/// Écran liste des téléchargements (historique persisté localement).
class DownloadsListScreen extends ConsumerStatefulWidget {
  const DownloadsListScreen({super.key});

  @override
  ConsumerState<DownloadsListScreen> createState() =>
      _DownloadsListScreenState();
}

class _DownloadsListScreenState extends ConsumerState<DownloadsListScreen> {
  _Filter _filter = _Filter.all;

  List<DownloadHistoryEntry> _apply(List<DownloadHistoryEntry> entries) {
    return switch (_filter) {
      _Filter.all => entries,
      _Filter.done => entries.where((e) => !e.isError).toList(),
      _Filter.error => entries.where((e) => e.isError).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(downloadHistoryProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Téléchargements', style: AppTextStyles.headlineLarge),
        automaticallyImplyLeading: false,
        actions: [
          historyAsync.maybeWhen(
            data: (entries) => entries.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.delete_sweep_outlined),
                    color: AppColors.onSurfaceVariant,
                    tooltip: 'Effacer l\'historique',
                    onPressed: () => _confirmClear(context),
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: historyAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorState(message: e.toString()),
        data: (entries) {
          final filtered = _apply(entries);
          return Column(
            children: [
              // ── Batch en cours ─────────────────────────────────────────
              const _BatchProgressSection(),

              // ── Onglets filtre ─────────────────────────────────────────
              _FilterTabBar(
                current: _filter,
                counts: (
                  all: entries.length,
                  done: entries.where((e) => !e.isError).length,
                  error: entries.where((e) => e.isError).length,
                ),
                onSelect: (f) => setState(() => _filter = f),
              ),

              // ── Liste ──────────────────────────────────────────────────
              Expanded(
                child: filtered.isEmpty
                    ? _EmptyState(filter: _filter)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                        itemCount: filtered.length,
                        separatorBuilder: (_, i) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final entry = filtered[i];
                          return Dismissible(
                            key: ValueKey(entry.jobId),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) => ref
                                .read(downloadHistoryProvider.notifier)
                                .remove(entry),
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Icon(Icons.delete_outline,
                                  color: AppColors.error, size: 24),
                            ),
                            child: _HistoryCard(entry: entry),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _confirmClear(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainerLow,
        title: Text('Effacer l\'historique',
            style: AppTextStyles.headlineSmall),
        content: Text(
          'Supprimer tous les téléchargements de la liste ? '
          'Les fichiers sur l\'appareil ne seront pas effacés.',
          style: AppTextStyles.subtitleMuted,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(downloadHistoryProvider.notifier).clear();
            },
            child: Text('Effacer',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
  }
}

// ── Batch progress ────────────────────────────────────────────────────────────

class _BatchProgressSection extends ConsumerStatefulWidget {
  const _BatchProgressSection();

  @override
  ConsumerState<_BatchProgressSection> createState() =>
      _BatchProgressSectionState();
}

class _BatchProgressSectionState extends ConsumerState<_BatchProgressSection> {
  Timer? _timer;
  Batch? _batch;
  final Set<String> _savedJobs = {};

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    final active = ref.read(activeBatchProvider);
    if (active == null) return;
    try {
      final api = ref.read(apiServiceProvider);
      final batch = await api.getBatchStatus(active.batchId);
      if (!mounted) return;
      setState(() => _batch = batch);

      // Auto-save chaque job DONE sur l'appareil
      for (final job in batch.jobs) {
        if (job.isDone && !_savedJobs.contains(job.jobId) && job.filePath != null) {
          _savedJobs.add(job.jobId);
          final filename = job.filePath!.split('/').last;
          try {
            final localPath = await api.downloadToDevice(job.jobId, filename);
            ref.read(downloadHistoryProvider.notifier).add(
              DownloadHistoryEntry(
                jobId: job.jobId,
                title: job.title ?? filename,
                platform: job.platform ?? 'unknown',
                completedAt: DateTime.now().toIso8601String(),
                thumbnail: job.thumbnail,
                filePath: localPath,
                formatLabel: null,
                fileSize: null,
                isError: false,
              ),
            );
          } catch (_) {}
        }
        if (job.isError && !_savedJobs.contains(job.jobId)) {
          _savedJobs.add(job.jobId);
          ref.read(downloadHistoryProvider.notifier).add(
            DownloadHistoryEntry(
              jobId: job.jobId,
              title: job.title ?? 'Vidéo',
              platform: job.platform ?? 'unknown',
              completedAt: DateTime.now().toIso8601String(),
              thumbnail: job.thumbnail,
              filePath: null,
              formatLabel: null,
              fileSize: null,
              isError: true,
              errorMessage: job.errorMessage,
            ),
          );
        }
      }

      // Batch terminé → effacer le provider
      if (batch.inProgress == 0 && batch.pending == 0) {
        _timer?.cancel();
        await Future.delayed(const Duration(seconds: 1));
        if (mounted) ref.read(activeBatchProvider.notifier).state = null;
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeBatchProvider);
    if (active == null || _batch == null) return const SizedBox.shrink();

    final batch = _batch!;
    final done = batch.completed + batch.failed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Text('Playlist en cours', style: AppTextStyles.headlineSmall),
              const Spacer(),
              Text(
                '$done / ${batch.total}',
                style: AppTextStyles.labelMedium.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        // Barre de progression globale
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: batch.total > 0 ? done / batch.total : null,
              minHeight: 3,
              backgroundColor: AppColors.surfaceContainerHigh,
              valueColor: AlwaysStoppedAnimation(AppColors.primary),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Lignes par vidéo
        ...batch.jobs.map((job) => _BatchJobRow(job: job)),
        Divider(
          color: AppColors.outlineVariant.withValues(alpha: 0.2),
          height: 16,
          indent: 16,
          endIndent: 16,
        ),
      ],
    );
  }
}

class _BatchJobRow extends StatelessWidget {
  const _BatchJobRow({required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final isDone = job.isDone;
    final isError = job.isError;
    final isActive = job.isActive;
    final isPending = job.status == JobStatus.pending;

    Color statusColor = AppColors.onSurface.withValues(alpha: 0.3);
    if (isDone) statusColor = AppColors.statusDone;
    if (isError) statusColor = AppColors.statusError;
    if (isActive) statusColor = AppColors.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Row(
        children: [
          // Thumbnail ou icône
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 56,
              height: 32,
              child: job.thumbnail != null
                  ? Image.network(job.thumbnail!, fit: BoxFit.cover,
                      errorBuilder: (context, err, st) => _thumb())
                  : _thumb(),
            ),
          ),
          const SizedBox(width: 10),
          // Titre + progress
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.title ?? 'Vidéo',
                  style: AppTextStyles.labelMedium
                      .copyWith(fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (isActive && job.progress != null) ...[
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: job.progress! / 100,
                      minHeight: 2,
                      backgroundColor:
                          AppColors.surfaceContainerHigh,
                      valueColor:
                          AlwaysStoppedAnimation(AppColors.primary),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Statut
          SizedBox(
            width: 18,
            height: 18,
            child: isPending
                ? Icon(Icons.schedule,
                    size: 14,
                    color: AppColors.onSurface.withValues(alpha: 0.3))
                : isActive
                    ? CircularProgressIndicator(
                        strokeWidth: 2,
                        value: job.progress != null
                            ? job.progress! / 100
                            : null,
                        color: AppColors.primary,
                        backgroundColor:
                            AppColors.primary.withValues(alpha: 0.15),
                      )
                    : Icon(
                        isDone ? Icons.check_circle : Icons.error_outline,
                        size: 16,
                        color: statusColor,
                      ),
          ),
        ],
      ),
    );
  }

  Widget _thumb() => Container(
        color: AppColors.surfaceContainerHigh,
        child: const Icon(Icons.music_note,
            color: AppColors.surfaceBright, size: 14),
      );
}

// ── Onglets ───────────────────────────────────────────────────────────────────

class _FilterTabBar extends StatelessWidget {
  const _FilterTabBar({
    required this.current,
    required this.counts,
    required this.onSelect,
  });
  final _Filter current;
  final ({int all, int done, int error}) counts;
  final void Function(_Filter) onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _Tab(
              label: 'Tous',
              count: counts.all,
              selected: current == _Filter.all,
              onTap: () => onSelect(_Filter.all)),
          _Tab(
              label: 'Terminés',
              count: counts.done,
              selected: current == _Filter.done,
              onTap: () => onSelect(_Filter.done)),
          _Tab(
              label: 'Erreurs',
              count: counts.error,
              selected: current == _Filter.error,
              onTap: () => onSelect(_Filter.error)),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceContainerLow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 4,
                        offset: const Offset(0, 1))
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTextStyles.labelMedium.copyWith(
                  color: selected
                      ? AppColors.onSurface
                      : AppColors.onSurfaceVariant,
                  fontWeight:
                      selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(height: 2),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : AppColors.onSurfaceVariant.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: AppTextStyles.metaLabel.copyWith(
                      color: selected ? Colors.white : AppColors.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Carte historique ──────────────────────────────────────────────────────────

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry});
  final DownloadHistoryEntry entry;

  Future<void> _openFile(BuildContext context) async {
    final path = entry.filePath;
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chemin du fichier introuvable.')),
      );
      return;
    }
    if (!File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Fichier introuvable — il a peut-être été supprimé.')),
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
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          // Thumbnail
          ClipRRect(
            borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(16)),
            child: SizedBox(
              width: 90,
              height: 72,
              child: entry.thumbnail != null
                  ? CachedNetworkImage(
                      imageUrl: entry.thumbnail!,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => _ThumbPlaceholder(),
                      errorWidget: (context, url, err) => _ThumbPlaceholder(),
                    )
                  : _ThumbPlaceholder(),
            ),
          ),

          // Infos
          Expanded(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    style: AppTextStyles.bodyMedium
                        .copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _metaLine(entry),
                    style: AppTextStyles.metaLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _StatusPill(isError: entry.isError),
                      const Spacer(),
                      Text(
                        _relativeDate(entry.completedAt),
                        style: AppTextStyles.metaLabel.copyWith(fontSize: 10),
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

  String _metaLine(DownloadHistoryEntry e) {
    final parts = <String>[];
    final p = e.platform;
    if (p.isNotEmpty && p != 'unknown') {
      parts.add(p[0].toUpperCase() + p.substring(1));
    }
    if (e.formatLabel != null) parts.add(e.formatLabel!);
    if (e.fileSize != null) parts.add(_fmtSize(e.fileSize!));
    return parts.join(' · ');
  }

  String _fmtSize(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1)} GB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(0)} MB';
  }

  String _relativeDate(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return 'À l\'instant';
      if (diff.inHours < 1) return 'Il y a ${diff.inMinutes} min';
      if (diff.inDays < 1) return 'Il y a ${diff.inHours} h';
      if (diff.inDays == 1) return 'Hier';
      if (diff.inDays < 7) return 'Il y a ${diff.inDays} j';
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return '';
    }
  }
}

class _ThumbPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceContainerHigh,
      child: const Center(
        child: Icon(Icons.play_circle_outline,
            color: AppColors.surfaceBright, size: 28),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.isError});
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.statusError : AppColors.statusDone;
    final label = isError ? 'Erreur' : 'Terminé';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(label,
              style:
                  AppTextStyles.metaLabel.copyWith(color: color, fontSize: 10)),
        ],
      ),
    );
  }
}

// ── États vides / erreur ──────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.filter});
  final _Filter filter;

  @override
  Widget build(BuildContext context) {
    final icon = switch (filter) {
      _Filter.error => Icons.error_outline,
      _ => Icons.cloud_download_outlined,
    };
    final title = switch (filter) {
      _Filter.error => 'Aucune erreur',
      _Filter.done => 'Aucun téléchargement terminé',
      _Filter.all => 'Aucun téléchargement\npour l\'instant',
    };
    final subtitle = switch (filter) {
      _Filter.all =>
        'Collez une URL dans l\'onglet Accueil\npour commencer.',
      _ => '',
    };

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primary, size: 48),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: AppTextStyles.headlineSmall.copyWith(
              color: AppColors.onSurface.withValues(alpha: 0.6),
            ),
            textAlign: TextAlign.center,
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(subtitle,
                style: AppTextStyles.subtitleMuted,
                textAlign: TextAlign.center),
          ],
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(message, style: AppTextStyles.subtitleMuted),
    );
  }
}
