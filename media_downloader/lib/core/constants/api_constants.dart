/// Constantes pour appeler l'API FastAPI MediaDownloader.
/// Modifier BASE_URL pour pointer vers l'hôte de production.
abstract final class ApiConstants {
  // static const String baseUrl = 'http://192.168.100.29:8000'; // IP réseau local — Pixel 7 Pro
  static const String baseUrl = 'https://grap-hit-322deda4.fastapicloud.dev';
  static const String apiPrefix = '/api/v1';

  // ── Endpoints ─────────────────────────────────────────────────────────────
  static const String mediaInfo = '$apiPrefix/media/info';
  static const String mediaDownload = '$apiPrefix/media/download';
  static const String playlistInfo = '$apiPrefix/playlist/info';
  static const String playlistDownload = '$apiPrefix/playlist/download';

  static String jobStatus(String jobId) => '$apiPrefix/jobs/$jobId';
  static String jobFile(String jobId) => '$apiPrefix/jobs/$jobId/file';
  static String batchStatus(String batchId) => '$apiPrefix/jobs/batch/$batchId';

  // ── Timeouts ──────────────────────────────────────────────────────────────
  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);

  // ── Polling ───────────────────────────────────────────────────────────────
  static const Duration pollInterval = Duration(seconds: 2);
}
 