import 'package:flutter_riverpod/flutter_riverpod.dart';

class ActiveBatch {
  const ActiveBatch({
    required this.batchId,
    required this.jobIds,
    this.title,
    this.thumbnail,
    this.platform,
  });

  final String batchId;
  final List<String> jobIds;
  final String? title;
  final String? thumbnail;
  final String? platform;
}

final activeBatchProvider = StateProvider<ActiveBatch?>((ref) => null);
