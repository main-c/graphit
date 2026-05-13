import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/api_service.dart';
import '../../../shared/models/media_info.dart';
import '../../../shared/models/playlist_info.dart';

// ── Provider du service API ───────────────────────────────────────────────────

final apiServiceProvider = Provider<ApiService>((ref) => ApiService());

// ── État de l'écran Home ──────────────────────────────────────────────────────

enum HomeStatus { idle, loading, success, error }

class HomeState {
  const HomeState({
    this.status = HomeStatus.idle,
    this.mediaInfo,
    this.playlistInfo,
    this.errorMessage,
    this.detectedPlatform,
    this.currentUrl = '',
  });

  final HomeStatus status;
  final MediaInfo? mediaInfo;
  final PlaylistInfo? playlistInfo;
  final String? errorMessage;
  final Platform? detectedPlatform;
  final String currentUrl;

  bool get isLoading => status == HomeStatus.loading;
  bool get canAnalyze => currentUrl.trim().isNotEmpty && !isLoading;

  HomeState copyWith({
    HomeStatus? status,
    MediaInfo? mediaInfo,
    PlaylistInfo? playlistInfo,
    String? errorMessage,
    Platform? detectedPlatform,
    String? currentUrl,
  }) =>
      HomeState(
        status: status ?? this.status,
        mediaInfo: mediaInfo ?? this.mediaInfo,
        playlistInfo: playlistInfo ?? this.playlistInfo,
        errorMessage: errorMessage ?? this.errorMessage,
        detectedPlatform: detectedPlatform ?? this.detectedPlatform,
        currentUrl: currentUrl ?? this.currentUrl,
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class HomeNotifier extends StateNotifier<HomeState> {
  HomeNotifier(this._api) : super(const HomeState());

  final ApiService _api;

  /// Détection locale de la plateforme depuis l'URL (sans appel API)
  Platform? detectPlatform(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return Platform.youtube;
    }
    if (lower.contains('tiktok.com')) return Platform.tiktok;
    if (lower.contains('instagram.com')) return Platform.instagram;
    if (lower.contains('twitter.com') || lower.contains('x.com')) {
      return Platform.twitter;
    }
    return null;
  }

  /// Met à jour la plateforme détectée au fur et à mesure de la saisie
  void onUrlChanged(String url) {
    final platform = detectPlatform(url);
    state = state.copyWith(
      currentUrl: url,
      detectedPlatform: platform,
      status: HomeStatus.idle,
      errorMessage: null,
    );
  }

  /// Appel API — le backend décide si c'est une playlist ou un média simple.
  Future<void> analyzeUrl(String url) async {
    if (url.trim().isEmpty) return;

    state = HomeState(
      status: HomeStatus.loading,
      currentUrl: url.trim(),
      detectedPlatform: state.detectedPlatform,
    );

    try {
      final info = await _api.getMediaInfo(url.trim());

      if (info.mediaType == MediaType.playlist) {
        // Le backend a reconnu une vraie playlist → récupérer les détails
        final playlistInfo = await _api.getPlaylistInfo(url.trim());
        state = state.copyWith(
            status: HomeStatus.success, playlistInfo: playlistInfo);
      } else {
        state = state.copyWith(status: HomeStatus.success, mediaInfo: info);
      }
    } on Exception catch (e) {
      state = state.copyWith(
        status: HomeStatus.error,
        errorMessage: _friendlyError(e.toString()),
      );
    }
  }

  void reset() => state = const HomeState();

  String _friendlyError(String raw) {
    if (raw.contains('400')) return 'URL invalide ou plateforme non supportée.';
    if (raw.contains('SocketException') || raw.contains('connection')) {
      return 'Impossible de joindre le serveur. Vérifiez votre connexion.';
    }
    return 'Une erreur est survenue. Réessayez.';
  }
}

final homeProvider =
    StateNotifierProvider.autoDispose<HomeNotifier, HomeState>(
  (ref) => HomeNotifier(ref.watch(apiServiceProvider)),
);
