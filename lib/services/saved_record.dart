import 'dart:convert';

class SavedRecord {
  final String id;
  final String name;
  final DateTime savedAt;
  final List<Map<String, String>> entries; // [{time, temperature}, ...]

  SavedRecord({
    required this.id,
    required this.name,
    required this.savedAt,
    required this.entries,
  });

  String get dateString {
    final y = savedAt.year;
    final mo = savedAt.month.toString().padLeft(2, '0');
    final d = savedAt.day.toString().padLeft(2, '0');
    final h = savedAt.hour.toString().padLeft(2, '0');
    final mi = savedAt.minute.toString().padLeft(2, '0');
    return '$y.$mo.$d $h:$mi';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'savedAt': savedAt.toIso8601String(),
    'entries': entries,
  };

  factory SavedRecord.fromJson(Map<String, dynamic> json) => SavedRecord(
    id: json['id'],
    name: json['name'],
    savedAt: DateTime.parse(json['savedAt']),
    entries: List<Map<String, String>>.from(
      (json['entries'] as List).map((e) => Map<String, String>.from(e)),
    ),
  );

  static String encode(List<SavedRecord> records) =>
      jsonEncode(records.map((r) => r.toJson()).toList());

  static List<SavedRecord> decode(String source) =>
      (jsonDecode(source) as List)
          .map((e) => SavedRecord.fromJson(e))
          .toList();
}