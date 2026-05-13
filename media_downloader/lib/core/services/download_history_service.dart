import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/download_history_entry.dart';

/// Persiste la liste des téléchargements dans SharedPreferences.
class DownloadHistoryService {
  static const _key = 'download_history_v1';
  static const _maxEntries = 100;

  static Future<List<DownloadHistoryEntry>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    return raw.map((s) {
      try {
        return DownloadHistoryEntry.fromJson(
          jsonDecode(s) as Map<String, dynamic>,
        );
      } catch (_) {
        return null;
      }
    }).whereType<DownloadHistoryEntry>().toList();
  }

  /// Ajoute une entrée (déduplique par jobId, tri décroissant par date).
  static Future<void> add(DownloadHistoryEntry entry) async {
    final entries = await getAll();
    entries.removeWhere((e) => e.jobId == entry.jobId);
    entries.insert(0, entry);
    await _save(entries.take(_maxEntries).toList());
  }

  static Future<void> remove(String jobId) async {
    final entries = await getAll();
    entries.removeWhere((e) => e.jobId == jobId);
    await _save(entries);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static Future<void> _save(List<DownloadHistoryEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      entries.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }
}
