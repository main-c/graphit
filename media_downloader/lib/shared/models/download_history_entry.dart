/// Entrée dans l'historique local des téléchargements.
/// Sérialisée en JSON dans SharedPreferences.
class DownloadHistoryEntry {
  const DownloadHistoryEntry({
    required this.jobId,
    required this.title,
    required this.platform,
    required this.completedAt,
    this.thumbnail,
    this.filePath,
    this.formatLabel,
    this.fileSize,
    this.isError = false,
    this.errorMessage,
  });

  final String jobId;
  final String title;
  final String platform; // "youtube", "tiktok"…
  final String completedAt; // ISO 8601
  final String? thumbnail;
  final String? filePath; // chemin local sur l'appareil
  final String? formatLabel; // "MP3", "MP4 / 720p"…
  final int? fileSize; // octets (estimation)
  final bool isError;
  final String? errorMessage;

  Map<String, dynamic> toJson() => {
        'job_id': jobId,
        'title': title,
        'platform': platform,
        'completed_at': completedAt,
        if (thumbnail != null) 'thumbnail': thumbnail,
        if (filePath != null) 'file_path': filePath,
        if (formatLabel != null) 'format_label': formatLabel,
        if (fileSize != null) 'file_size': fileSize,
        'is_error': isError,
        if (errorMessage != null) 'error_message': errorMessage,
      };

  factory DownloadHistoryEntry.fromJson(Map<String, dynamic> json) =>
      DownloadHistoryEntry(
        jobId: json['job_id'] as String,
        title: json['title'] as String,
        platform: json['platform'] as String,
        completedAt: json['completed_at'] as String,
        thumbnail: json['thumbnail'] as String?,
        filePath: json['file_path'] as String?,
        formatLabel: json['format_label'] as String?,
        fileSize: json['file_size'] as int?,
        isError: json['is_error'] as bool? ?? false,
        errorMessage: json['error_message'] as String?,
      );
}
