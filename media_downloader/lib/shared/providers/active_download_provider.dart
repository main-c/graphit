import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Téléchargement actif visible depuis n'importe quel écran.
/// Effacé quand le job passe à DONE ou ERROR.
class ActiveDownload {
  const ActiveDownload({
    required this.jobId,
    this.thumbnail,
    this.title,
    this.formatLabel,
    this.estimatedSize,
    this.platform,
  });

  final String jobId;
  final String? thumbnail;
  final String? title;
  final String? formatLabel;
  final int? estimatedSize;
  final String? platform;

  Map<String, dynamic> toMeta() => {
        if (thumbnail != null) 'thumbnail': thumbnail,
        if (title != null) 'title': title,
        if (formatLabel != null) 'formatLabel': formatLabel,
        if (estimatedSize != null) 'estimatedSize': estimatedSize,
        if (platform != null) 'platform': platform,
      };
}

final activeDownloadProvider = StateProvider<ActiveDownload?>((ref) => null);
