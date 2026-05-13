import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../features/home/providers/home_provider.dart';
import '../models/download_history_entry.dart';
import '../providers/active_download_provider.dart';
import '../providers/download_history_provider.dart';

/// Shell persistant avec bottom navigation bar — design soft, sans gradient.
/// Le BackdropFilter est retiré (causait un double-tap) → fond solide.
class AppScaffoldWithNav extends ConsumerWidget {
  const AppScaffoldWithNav({super.key, required this.child});

  final Widget child;

  static const _tabs = [
    _NavTab(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Accueil',
      path: '/home',
    ),
    _NavTab(
      icon: Icons.download_for_offline_outlined,
      activeIcon: Icons.download_for_offline_rounded,
      label: 'Téléchargements',
      path: '/downloads',
    ),
    _NavTab(
      icon: Icons.tune_outlined,
      activeIcon: Icons.tune_rounded,
      label: 'Paramètres',
      path: '/settings',
    ),
  ];

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location.startsWith('/downloads')) return 1;
    if (location.startsWith('/settings')) return 2;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = _currentIndex(context);
    final activeDownload = ref.watch(activeDownloadProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      extendBody: true,
      body: child,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Bannière téléchargement actif ──────────────────────────────
          if (activeDownload != null)
            _ActiveDownloadBanner(active: activeDownload),

          // ── Nav bar ────────────────────────────────────────────────────
          _SoftNavBar(
            tabs: _tabs,
            currentIndex: currentIndex,
            onTap: (i) => context.go(_tabs[i].path),
          ),
        ],
      ),
    );
  }
}

// ── Bannière téléchargement en arrière-plan ───────────────────────────────────

class _ActiveDownloadBanner extends ConsumerStatefulWidget {
  const _ActiveDownloadBanner({required this.active});
  final ActiveDownload active;

  @override
  ConsumerState<_ActiveDownloadBanner> createState() =>
      _ActiveDownloadBannerState();
}

class _ActiveDownloadBannerState
    extends ConsumerState<_ActiveDownloadBanner> {
  Timer? _timer;
  double _progress = 0;
  String? _speed;
  bool _isDone = false;

  @override
  void initState() {
    super.initState();
    _startPolling();
  }

  @override
  void didUpdateWidget(_ActiveDownloadBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active.jobId != widget.active.jobId) {
      _stopPolling();
      _progress = 0;
      _speed = null;
      _isDone = false;
      _startPolling();
    }
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  void _startPolling() {
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    // Defer first poll — GoRouter inherited widgets aren't available in initState
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _poll();
    });
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _poll() async {
    if (!mounted) return;
    // Le progress screen gère déjà le polling pour ce job — éviter les doublons.
    // GoRouter.of() donne l'URI complète du router (y compris les routes pushées
    // au-dessus du shell), contrairement à GoRouterState.of() qui retourne
    // l'URI du shell lui-même.
    final location =
        GoRouter.of(context).routerDelegate.currentConfiguration.uri.toString();
    if (location.startsWith('/download/${widget.active.jobId}')) return;
    try {
      final api = ref.read(apiServiceProvider);
      final job = await api.getJobStatus(widget.active.jobId);
      if (!mounted) return;

      if (job.isDone || job.isError) {
        _stopPolling();
        setState(() => _isDone = true);

        // Capturer les références AVANT de toucher au provider.
        final active = widget.active;
        final historyNotifier = ref.read(downloadHistoryProvider.notifier);

        // Effacer le provider tout de suite → empêche le progress screen
        // (si réouvert) de tenter une double sauvegarde.
        ref.read(activeDownloadProvider.notifier).state = null;

        if (job.isDone) {
          await _saveFileAndRecord(api, job, active, historyNotifier);
        } else {
          await historyNotifier.add(DownloadHistoryEntry(
            jobId: active.jobId,
            title: job.title ?? active.title ?? 'Sans titre',
            platform: active.platform ?? job.platform ?? 'unknown',
            completedAt: DateTime.now().toIso8601String(),
            thumbnail: active.thumbnail ?? job.thumbnail,
            formatLabel: active.formatLabel,
            fileSize: active.estimatedSize,
            isError: true,
            errorMessage: job.errorMessage,
          ));
        }
        return;
      }

      setState(() {
        _progress = (job.progress ?? 0) / 100;
        _speed = job.speed;
      });
    } catch (_) {
      // Silently ignore poll errors
    }
  }

  /// Transfert + enregistrement historique quand l'écran de progression n'est
  /// plus actif (l'utilisateur a navigué ailleurs pendant le téléchargement).
  Future<void> _saveFileAndRecord(
    ApiService api,
    dynamic job,
    ActiveDownload active,
    DownloadHistoryNotifier historyNotifier,
  ) async {
    try {
      final rawTitle = (job.title as String?) ?? active.title ?? 'media';
      final safeTitle =
          rawTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
      final filePath = (job.filePath as String?) ?? '';
      final dot = filePath.lastIndexOf('.');
      final ext =
          (dot != -1 && dot < filePath.length - 1)
              ? filePath.substring(dot + 1)
              : 'mp4';

      final savedPath = await api.downloadToDevice(
        active.jobId,
        '$safeTitle.$ext',
      );

      await historyNotifier.add(DownloadHistoryEntry(
        jobId: active.jobId,
        title: rawTitle,
        platform: active.platform ?? (job.platform as String?) ?? 'unknown',
        completedAt: DateTime.now().toIso8601String(),
        thumbnail: active.thumbnail ?? (job.thumbnail as String?),
        filePath: savedPath,
        formatLabel: active.formatLabel,
        fileSize: active.estimatedSize,
        isError: false,
      ));
    } catch (e) {
      await historyNotifier.add(DownloadHistoryEntry(
        jobId: active.jobId,
        title: (job.title as String?) ?? active.title ?? 'Sans titre',
        platform: active.platform ?? (job.platform as String?) ?? 'unknown',
        completedAt: DateTime.now().toIso8601String(),
        thumbnail: active.thumbnail ?? (job.thumbnail as String?),
        formatLabel: active.formatLabel,
        fileSize: active.estimatedSize,
        isError: true,
        errorMessage: 'Échec du transfert : $e',
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final title = active.title ?? 'Téléchargement en cours…';

    return GestureDetector(
      onTap: () => context.push(
        '/download/${active.jobId}',
        extra: active.toMeta(),
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.2),
            width: 0.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 12,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
              child: Row(
                children: [
                  // Thumbnail
                  if (active.thumbnail != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: active.thumbnail!,
                        width: 40,
                        height: 28,
                        fit: BoxFit.cover,
                        placeholder: (_, a) => _ThumbBox(),
                        errorWidget: (_, a, b) => _ThumbBox(),
                      ),
                    )
                  else
                    _ThumbBox(),
                  const SizedBox(width: 10),

                  // Titre + speed
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: AppTextStyles.labelMedium.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (_speed != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            _speed!,
                            style: AppTextStyles.metaLabel.copyWith(
                              color: AppColors.secondary,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Indicateur + chevron
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!_isDone)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            value: _progress > 0 ? _progress : null,
                            strokeWidth: 2,
                            color: AppColors.primary,
                            backgroundColor:
                                AppColors.primary.withValues(alpha: 0.15),
                          ),
                        )
                      else
                        const Icon(Icons.check_circle,
                            color: AppColors.statusDone, size: 16),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: AppColors.onSurfaceVariant
                            .withValues(alpha: 0.5),
                      ),
                    ],
                  ),

                  // Bouton fermer (masque la bannière sans annuler)
                  GestureDetector(
                    onTap: () =>
                        ref.read(activeDownloadProvider.notifier).state = null,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color:
                            AppColors.onSurfaceVariant.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Barre de progression
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(14)),
              child: LinearProgressIndicator(
                value: _progress > 0 ? _progress : null,
                minHeight: 3,
                backgroundColor: AppColors.surfaceContainerHigh,
                valueColor:
                    AlwaysStoppedAnimation<Color>(AppColors.primaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThumbBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 40,
          height: 28,
          color: AppColors.surfaceContainerHigh,
          child: const Icon(Icons.play_circle_outline,
              color: AppColors.surfaceBright, size: 16),
        ),
      );
}

// ── NavTab ────────────────────────────────────────────────────────────────────

class _NavTab {
  const _NavTab({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.path,
  });
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String path;
}

// ── Nav bar ───────────────────────────────────────────────────────────────────

class _SoftNavBar extends StatelessWidget {
  const _SoftNavBar({
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
  });

  final List<_NavTab> tabs;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        border: Border(
          top: BorderSide(
            color: AppColors.outlineVariant.withValues(alpha: 0.3),
            width: 0.5,
          ),
        ),
      ),
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        top: 10,
        bottom: 10 + bottomPadding,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(
          tabs.length,
          (i) => _NavItem(
            tab: tabs[i],
            isActive: i == currentIndex,
            onTap: () => onTap(i),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.isActive,
    required this.onTap,
  });

  final _NavTab tab;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = AppColors.primary;
    final inactiveColor = AppColors.onSurface.withValues(alpha: 0.35);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        splashColor: AppColors.primary.withValues(alpha: 0.08),
        highlightColor: AppColors.primary.withValues(alpha: 0.05),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
          decoration: isActive
              ? BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                )
              : const BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: Icon(
                  isActive ? tab.activeIcon : tab.icon,
                  key: ValueKey(isActive),
                  color: isActive ? activeColor : inactiveColor,
                  size: 24,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                tab.label,
                style: AppTextStyles.metaLabel.copyWith(
                  color: isActive ? activeColor : inactiveColor,
                  letterSpacing: 0.4,
                  fontWeight:
                      isActive ? FontWeight.w600 : FontWeight.w400,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
