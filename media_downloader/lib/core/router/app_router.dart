import 'package:go_router/go_router.dart';

import '../../features/home/screens/home_screen.dart';
import '../../features/downloads/screens/downloads_list_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/download_progress/screens/download_progress_screen.dart';
import '../../features/playlist/screens/playlist_screen.dart';
import '../../shared/widgets/app_scaffold_with_nav.dart';

final appRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    // ── Shell avec bottom nav ─────────────────────────────────────────────
    ShellRoute(
      builder: (context, state, child) => AppScaffoldWithNav(child: child),
      routes: [
        GoRoute(
          path: '/home',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: const HomeScreen(),
          ),
        ),
        GoRoute(
          path: '/downloads',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: const DownloadsListScreen(),
          ),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: const SettingsScreen(),
          ),
        ),
      ],
    ),

    // ── Écrans hors shell ─────────────────────────────────────────────────
    GoRoute(
      path: '/download/:jobId',
      builder: (context, state) {
        final meta = state.extra as Map<String, dynamic>?;
        return DownloadProgressScreen(
          jobId: state.pathParameters['jobId']!,
          thumbnail: meta?['thumbnail'] as String?,
          formatLabel: meta?['formatLabel'] as String?,
          estimatedSize: meta?['estimatedSize'] as int?,
          initialTitle: meta?['title'] as String?,
          platform: meta?['platform'] as String?,
        );
      },
    ),
    GoRoute(
      path: '/playlist',
      builder: (context, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return PlaylistScreen(playlistData: extra);
      },
    ),
  ],
);
