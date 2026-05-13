import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/device_id_service.dart';
import '../../core/services/download_history_service.dart';
import '../models/download_history_entry.dart';

// ── Device ID ──────────────────────────────────────────────────────────────────

/// UUID unique par appareil, généré une fois et persisté.
final deviceIdProvider = FutureProvider<String>((ref) async {
  return DeviceIdService.getOrCreate();
});

// ── Historique des téléchargements ─────────────────────────────────────────────

class DownloadHistoryNotifier
    extends StateNotifier<AsyncValue<List<DownloadHistoryEntry>>> {
  DownloadHistoryNotifier() : super(const AsyncValue.loading()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = await DownloadHistoryService.getAll();
      state = AsyncValue.data(entries);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> add(DownloadHistoryEntry entry) async {
    await DownloadHistoryService.add(entry);
    await _load();
  }

  /// Supprime une entrée de l'historique et le fichier sur l'appareil.
  Future<void> remove(DownloadHistoryEntry entry) async {
    if (entry.filePath != null) {
      final file = File(entry.filePath!);
      if (file.existsSync()) await file.delete();
    }
    await DownloadHistoryService.remove(entry.jobId);
    await _load();
  }

  Future<void> clear() async {
    await DownloadHistoryService.clear();
    state = const AsyncValue.data([]);
  }

  Future<void> refresh() => _load();
}

final downloadHistoryProvider = StateNotifierProvider<DownloadHistoryNotifier,
    AsyncValue<List<DownloadHistoryEntry>>>(
  (_) => DownloadHistoryNotifier(),
);
