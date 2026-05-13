import 'media_info.dart';

class PlaylistVideoInfo {
  const PlaylistVideoInfo({
    required this.index,
    required this.title,
    this.duration,
    this.thumbnail,
    this.url,
    this.uploader,
  });

  final int index;
  final String title;
  final int? duration;
  final String? thumbnail;
  final String? url;
  final String? uploader;

  String get durationLabel {
    if (duration == null) return '';
    final m = duration! ~/ 60;
    final s = duration! % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  factory PlaylistVideoInfo.fromJson(Map<String, dynamic> json) =>
      PlaylistVideoInfo(
        index: json['index'] as int,
        title: json['title'] as String,
        duration: json['duration'] as int?,
        thumbnail: json['thumbnail'] as String?,
        url: json['url'] as String?,
        uploader: json['uploader'] as String?,
      );
}

class PlaylistInfo {
  const PlaylistInfo({
    required this.url,
    required this.platform,
    required this.playlistTitle,
    required this.videoCount,
    required this.videos,
  });

  final String url;
  final Platform platform;
  final String playlistTitle;
  final int videoCount;
  final List<PlaylistVideoInfo> videos;

  factory PlaylistInfo.fromJson(Map<String, dynamic> json) => PlaylistInfo(
        url: json['url'] as String,
        platform: Platform.values.firstWhere(
          (p) => p.name == json['platform'],
          orElse: () => Platform.unknown,
        ),
        playlistTitle: json['playlist_title'] as String,
        videoCount: json['video_count'] as int,
        videos: (json['videos'] as List<dynamic>)
            .map((v) => PlaylistVideoInfo.fromJson(v as Map<String, dynamic>))
            .toList(),
      );
}
