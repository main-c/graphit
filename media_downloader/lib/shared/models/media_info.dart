// Modèles de données correspondant aux schémas Pydantic de l'API.

enum Platform { youtube, tiktok, instagram, twitter, whatsapp, unknown }

enum MediaType { video, audio, playlist }

enum JobStatus { pending, downloading, processing, done, error }

enum Quality { best, p1080, p720, p480, audioOnly }

enum AudioFormat { mp3, aac, opus }

extension QualityLabel on Quality {
  String get label => switch (this) {
        Quality.best => 'Meilleure qualité',
        Quality.p1080 => '1080p',
        Quality.p720 => '720p',
        Quality.p480 => '480p',
        Quality.audioOnly => 'Audio seul',
      };

  String get apiValue => switch (this) {
        Quality.best => 'best',
        Quality.p1080 => '1080p',
        Quality.p720 => '720p',
        Quality.p480 => '480p',
        Quality.audioOnly => 'audio_only',
      };
}

extension AudioFormatLabel on AudioFormat {
  String get label => name.toUpperCase();
  String get apiValue => name;
}

// ── FormatInfo ───────────────────────────────────────────────────────────────

class FormatInfo {
  const FormatInfo({
    required this.formatId,
    required this.ext,
    this.resolution,
    this.filesize,
    this.filesizeApprox,
    this.vcodec,
    this.acodec,
    this.fps,
    this.note,
  });

  final String formatId;
  final String ext;
  final String? resolution;
  final int? filesize;
  final int? filesizeApprox;
  final String? vcodec;
  final String? acodec;
  final double? fps;
  final String? note;

  int? get effectiveSize => filesize ?? filesizeApprox;

  factory FormatInfo.fromJson(Map<String, dynamic> json) => FormatInfo(
        formatId: json['format_id'] as String,
        ext: json['ext'] as String,
        resolution: json['resolution'] as String?,
        filesize: json['filesize'] as int?,
        filesizeApprox: json['filesize_approx'] as int?,
        vcodec: json['vcodec'] as String?,
        acodec: json['acodec'] as String?,
        fps: (json['fps'] as num?)?.toDouble(),
        note: json['note'] as String?,
      );
}

// ── MediaInfo ────────────────────────────────────────────────────────────────

class MediaInfo {
  const MediaInfo({
    required this.url,
    required this.platform,
    required this.title,
    required this.mediaType,
    required this.formats,
    this.thumbnail,
    this.duration,
    this.uploader,
    this.uploadDate,
    this.viewCount,
  });

  final String url;
  final Platform platform;
  final String title;
  final MediaType mediaType;
  final List<FormatInfo> formats;
  final String? thumbnail;
  final int? duration; // secondes
  final String? uploader;
  final String? uploadDate;
  final int? viewCount;

  String get durationLabel {
    if (duration == null) return '';
    final m = duration! ~/ 60;
    final s = duration! % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  factory MediaInfo.fromJson(Map<String, dynamic> json) => MediaInfo(
        url: json['url'] as String,
        platform: Platform.values.firstWhere(
          (p) => p.name == json['platform'],
          orElse: () => Platform.unknown,
        ),
        title: json['title'] as String,
        mediaType: MediaType.values.firstWhere(
          (t) => t.name == json['media_type'],
          orElse: () => MediaType.video,
        ),
        formats: (json['formats'] as List<dynamic>)
            .map((f) => FormatInfo.fromJson(f as Map<String, dynamic>))
            .toList(),
        thumbnail: json['thumbnail'] as String?,
        duration: json['duration'] as int?,
        uploader: json['uploader'] as String?,
        uploadDate: json['upload_date'] as String?,
        viewCount: json['view_count'] as int?,
      );
}
