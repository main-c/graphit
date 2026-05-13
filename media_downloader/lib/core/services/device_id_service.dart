import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Génère et persiste un UUID unique par appareil.
/// Mis en cache en mémoire après le premier accès.
class DeviceIdService {
  static const _key = 'device_id';
  static String? _cached;

  /// Retourne le device_id persisté ou en crée un nouveau.
  static Future<String> getOrCreate() async {
    if (_cached != null) return _cached!;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_key);
    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      await prefs.setString(_key, id);
    }
    _cached = id;
    return id;
  }
}
