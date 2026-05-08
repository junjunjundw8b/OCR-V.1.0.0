import 'package:shared_preferences/shared_preferences.dart';
import 'saved_record.dart';

class RecordStorage {
  static const _key = 'saved_records';

  static Future<List<SavedRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    return SavedRecord.decode(raw);
  }

  static Future<void> save(SavedRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final records = await loadAll();
    records.insert(0, record); // 최신순
    await prefs.setString(_key, SavedRecord.encode(records));
  }

  static Future<void> delete(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final records = await loadAll();
    records.removeWhere((r) => r.id == id);
    await prefs.setString(_key, SavedRecord.encode(records));
  }
}