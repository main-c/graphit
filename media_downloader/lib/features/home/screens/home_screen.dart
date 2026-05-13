import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/media_info.dart';
import '../../../shared/models/playlist_info.dart';
import '../../../shared/providers/active_download_provider.dart';
import '../../../shared/providers/active_batch_provider.dart';
import '../../../shared/providers/download_history_provider.dart';
import '../../../shared/providers/share_intent_provider.dart';
import '../providers/home_provider.dart';
import '../widgets/url_input_field.dart';
import '../widgets/recent_downloads_section.dart';
import '../../media_info/screens/media_info_sheet.dart';
import '../../playlist/screens/playlist_info_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _urlController = TextEditingController();

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(homeProvider);
    final historyAsync = ref.watch(downloadHistoryProvider);
    final hasHistory = historyAsync.maybeWhen(
      data: (entries) => entries.isNotEmpty,
      orElse: () => false,
    );

    // ── Ouvre la bottom sheet dès que les métadonnées sont prêtes ─────────
    ref.listen(homeProvider, (prev, next) {
      if (prev?.status != HomeStatus.success &&
          next.status == HomeStatus.success) {
        if (next.mediaInfo != null) {
          _showMediaInfoSheet(context, next.mediaInfo!);
        } else if (next.playlistInfo != null) {
          _showPlaylistInfoSheet(context, next.playlistInfo!);
        }
      }
    });

    // ── Reçoit une URL partagée depuis YouTube / TikTok / etc. ────────────
    ref.listen(sharedUrlProvider, (_, url) {
      if (url == null) return;
      _urlController.text = url;
      ref.read(homeProvider.notifier).analyzeUrl(url);
      // Consomme le partage pour ne pas le rejouer
      ref.read(sharedUrlProvider.notifier).state = null;
    });

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ── AppBar ──────────────────────────────────────────────────────
          SliverAppBar(
            floating: true,
            backgroundColor: AppColors.surface,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: Padding(
              padding: const EdgeInsets.only(left: 20),
              child: Icon(
                Icons.folder_special_outlined,
                color: AppColors.primary,
                size: 28,
              ),
            ),
            title: Text(
              'GRAP HIT',
              style: AppTextStyles.headlineMedium.copyWith(
                color: AppColors.primary,
                fontStyle: FontStyle.italic,
                letterSpacing: -0.5,
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.settings_outlined),
                color: AppColors.primary,
                onPressed: () => context.go('/settings'),
              ),
              const SizedBox(width: 8),
            ],
          ),

          if (hasHistory)
            // ── Avec historique : layout normal ──────────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  Text(
                    'Récupérez vos médias facilement.',
                    style: AppTextStyles.displayLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Simple. Rapide. Efficace.',
                    style: AppTextStyles.subtitleMuted,
                  ),
                  const SizedBox(height: 28),
                  UrlInputField(
                    controller: _urlController,
                    onAnalyze: (url) =>
                        ref.read(homeProvider.notifier).analyzeUrl(url),
                    onChanged: (url) =>
                        ref.read(homeProvider.notifier).onUrlChanged(url),
                    isLoading: state.isLoading,
                    errorText: state.status == HomeStatus.error
                        ? state.errorMessage
                        : null,
                  ),
                  const SizedBox(height: 28),
                  _AnalyzeButton(
                    isLoading: state.isLoading,
                    canAnalyze: state.canAnalyze,
                    onTap: () => ref
                        .read(homeProvider.notifier)
                        .analyzeUrl(state.currentUrl),
                  ),
                  const SizedBox(height: 36),
                  const RecentDownloadsSection(),
                ]),
              ),
            )
          else
            // ── Sans historique : contenu centré verticalement ────────────
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Récupérez vos médias facilement.',
                      style: AppTextStyles.displayLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Simple. Rapide. Efficace.',
                      style: AppTextStyles.subtitleMuted,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 36),
                    UrlInputField(
                      controller: _urlController,
                      onAnalyze: (url) =>
                          ref.read(homeProvider.notifier).analyzeUrl(url),
                      onChanged: (url) =>
                          ref.read(homeProvider.notifier).onUrlChanged(url),
                      isLoading: state.isLoading,
                      errorText: state.status == HomeStatus.error
                          ? state.errorMessage
                          : null,
                    ),
                    const SizedBox(height: 28),
                    _AnalyzeButton(
                      isLoading: state.isLoading,
                      canAnalyze: state.canAnalyze,
                      onTap: () => ref
                          .read(homeProvider.notifier)
                          .analyzeUrl(state.currentUrl),
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showPlaylistInfoSheet(BuildContext context, PlaylistInfo playlistInfo) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => PlaylistInfoSheet(
        playlistInfo: playlistInfo,
        onDownloadStarted: (batchId, jobIds, meta) {
          Navigator.of(context).pop();
          ref.read(homeProvider.notifier).reset();
          _urlController.clear();
          ref.read(activeBatchProvider.notifier).state = ActiveBatch(
            batchId: batchId,
            jobIds: jobIds,
            title: meta['title'] as String?,
            thumbnail: meta['thumbnail'] as String?,
            platform: meta['platform'] as String?,
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.go('/downloads');
          });
        },
      ),
    );
  }

  void _showMediaInfoSheet(BuildContext context, MediaInfo info) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => MediaInfoSheet(
        mediaInfo: info,
        onDownloadStarted: (jobId, meta) {
          Navigator.of(context).pop();
          ref.read(homeProvider.notifier).reset();
          _urlController.clear();
          ref.read(activeDownloadProvider.notifier).state = ActiveDownload(
            jobId: jobId,
            thumbnail: meta['thumbnail'] as String?,
            title: meta['title'] as String?,
            formatLabel: meta['formatLabel'] as String?,
            estimatedSize: meta['estimatedSize'] as int?,
            platform: meta['platform'] as String?,
          );
          // Defer push after sheet pop animation completes
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.push('/download/$jobId', extra: meta);
          });
        },
      ),
    );
  }
}

// ── Bouton CTA soft (même esprit que la nav bar) ─────────────────────────────

class _AnalyzeButton extends ConsumerWidget {
  const _AnalyzeButton({
    required this.isLoading,
    required this.canAnalyze,
    required this.onTap,
  });
  final bool isLoading;
  final bool canAnalyze;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = canAnalyze && !isLoading;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 56,
      decoration: BoxDecoration(
        color: active
            ? AppColors.primary.withValues(alpha: 0.12)
            : AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: active
              ? AppColors.primary.withValues(alpha: 0.25)
              : Colors.transparent,
          width: 0.5,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: active ? onTap : null,
          splashColor: AppColors.primary.withValues(alpha: 0.08),
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.primary,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.analytics_outlined,
                        color: active
                            ? AppColors.primary
                            : AppColors.onSurfaceVariant,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Analyser le lien',
                        style: AppTextStyles.labelLarge.copyWith(
                          color: active
                              ? AppColors.primary
                              : AppColors.onSurfaceVariant,
                          fontSize: 16,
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
