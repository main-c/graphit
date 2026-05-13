import 'dart:io' as io;

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../constants/api_constants.dart';
import '../../shared/models/media_info.dart';
import '../../shared/models/playlist_info.dart';
import '../../shared/models/job.dart';

/// Service réseau — wrapper Dio autour de l'API FastAPI.
/// Injecté via Riverpod (voir providers).
class ApiService {
  ApiService() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: ApiConstants.connectTimeout,
        receiveTimeout: ApiConstants.receiveTimeout,
        headers: {'Content-Type': 'application/json'},
      ),
    );
    _dio.interceptors.add(LogInterceptor(responseBody: true));
  }

  late final Dio _dio;

  // ── Média individuel ──────────────────────────────────────────────────────

  /// Récupère les métadonnées et formats disponibles pour une URL.
  Future<MediaInfo> getMediaInfo(String url) async {
    final response = await _dio.post<Map<String, dynamic>>(
      ApiConstants.mediaInfo,
      data: {'url': url},
    );
    return MediaInfo.fromJson(response.data!);
  }

  /// Lance un téléchargement et retourne le job_id immédiatement.
  Future<String> startDownload({
    required String url,
    String? formatId,
    String? outputDir,
    bool extractAudio = false,
    String audioFormat = 'mp3',
    String quality = 'best',
    String? deviceId,
    String? title,
    String? thumbnail,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      ApiConstants.mediaDownload,
      data: {
        'url': url,
        'format_id': ?formatId,
        'output_dir': ?outputDir,
        'extract_audio': extractAudio,
        'audio_format': audioFormat,
        'quality': quality,
        'device_id': ?deviceId,
        'title': ?title,
        'thumbnail': ?thumbnail,
      },
    );
    return response.data!['job_id'] as String;
  }

  // ── Jobs ──────────────────────────────────────────────────────────────────

  /// Récupère l'état actuel d'un job de téléchargement.
  Future<Job> getJobStatus(String jobId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      ApiConstants.jobStatus(jobId),
    );
    return Job.fromJson(response.data!);
  }

  /// Récupère la progression globale d'un batch.
  Future<Batch> getBatchStatus(String batchId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      ApiConstants.batchStatus(batchId),
    );
    return Batch.fromJson(response.data!);
  }

  // ── Transfert vers le device ─────────────────────────────────────────────

  /// Télécharge le fichier d'un job DONE et le sauvegarde dans
  /// /storage/emulated/0/Download/GrapHit/ (visible dans l'app Fichiers).
  /// Android 10+ : aucune permission requise.
  Future<String> downloadToDevice(
    String jobId,
    String filename, {
    void Function(int received, int total)? onProgress,
  }) async {
    // Dossier public Downloads/GrapHit — visible dans l'app Fichiers du Pixel
    io.Directory dir;
    if (io.Platform.isAndroid) {
      dir = io.Directory('/storage/emulated/0/Download/GrapHit');
    } else {
      dir = io.Directory((await getApplicationDocumentsDirectory()).path);
    }
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final savePath = '${dir.path}/$filename';

    final dlDio = Dio(BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: ApiConstants.connectTimeout,
      receiveTimeout: const Duration(minutes: 10),
    ));

    await dlDio.download(
      ApiConstants.jobFile(jobId),
      savePath,
      onReceiveProgress: onProgress,
    );

    return savePath;
  }

  // ── Playlists ─────────────────────────────────────────────────────────────

  /// Récupère les informations d'une playlist.
  Future<PlaylistInfo> getPlaylistInfo(String url) async {
    final response = await _dio.post<Map<String, dynamic>>(
      ApiConstants.playlistInfo,
      data: {'url': url},
      options: Options(receiveTimeout: const Duration(minutes: 3)),
    );
    return PlaylistInfo.fromJson(response.data!);
  }

  /// Lance le téléchargement d'une playlist.
  Future<Map<String, dynamic>> startPlaylistDownload({
    required String url,
    List<Map<String, dynamic>>? videoItems,
    String? range,
    String quality = 'best',
    String? outputDir,
    bool extractAudio = false,
    String audioFormat = 'mp3',
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      ApiConstants.playlistDownload,
      data: {
        'url': url,
        'video_items': ?videoItems,
        'range': ?range,
        'quality': quality,
        'output_dir': ?outputDir,
        'extract_audio': extractAudio,
        'audio_format': audioFormat,
      },
    );
    return response.data!;
  }
}
