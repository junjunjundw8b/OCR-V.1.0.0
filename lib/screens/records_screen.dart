import 'package:flutter/material.dart';
import '../services/saved_record.dart';
import '../services/record_storage.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  List<SavedRecord> _records = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final records = await RecordStorage.loadAll();
    setState(() {
      _records = records;
      _isLoading = false;
    });
  }

  Future<void> _delete(String id) async {
    await RecordStorage.delete(id);
    _load();
  }

  Future<void> _exportToExcel(SavedRecord record) async {
    final excel = Excel.createExcel();
    final sheet = excel['측정기록'];

    // 헤더
    sheet.appendRow([
      TextCellValue('번호'),
      TextCellValue('시간'),
      TextCellValue('체온(°C)'),
    ]);

    // 데이터
    for (int i = 0; i < record.entries.length; i++) {
      final e = record.entries[i];
      sheet.appendRow([
        IntCellValue(i + 1),
        TextCellValue(e['time'] ?? ''),
        TextCellValue(e['temperature'] ?? ''),
      ]);
    }

    // 파일 저장
    final dir = await getTemporaryDirectory();
    final fileName =
        '${record.name}_${record.dateString.replaceAll('.', '').replaceAll(' ', '_').replaceAll(':', '')}.xlsx';
    final file = File('${dir.path}/$fileName');
    final bytes = excel.encode();
    if (bytes == null) return;
    await file.writeAsBytes(bytes);

    // 공유
    await Share.shareXFiles(
      [XFile(file.path)],
      subject: '${record.name} 체온 측정 기록',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('측정 기록', style: TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF00E5FF)))
          : _records.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history, color: Colors.white24, size: 64),
                      SizedBox(height: 16),
                      Text('저장된 기록이 없습니다.',
                          style:
                              TextStyle(color: Colors.white38, fontSize: 16)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _records.length,
                  itemBuilder: (_, i) {
                    final r = _records[i];
                    return Card(
                      color: const Color(0xFF1A1A2E),
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: const Color(0xFF00E5FF).withOpacity(0.2),
                        ),
                      ),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        leading: const Icon(Icons.thermostat,
                            color: Color(0xFF00E5FF)),
                        title: Text(r.name,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                        subtitle: Text(r.dateString,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${r.entries.length}건',
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 12)),
                            const SizedBox(width: 4),
                            IconButton(
                              icon: const Icon(Icons.file_download_outlined,
                                  color: Color(0xFF00E5FF), size: 20),
                              onPressed: () => _exportToExcel(r),
                              tooltip: '엑셀 내보내기',
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: Colors.red, size: 20),
                              onPressed: () =>
                                  _confirmDelete(context, r.id, r.name),
                              tooltip: '삭제',
                            ),
                          ],
                        ),
                        children: [
                          const Divider(color: Colors.white12, height: 1),
                          SizedBox(
                            height: 300,
                            child: ListView.builder(
                              itemCount: r.entries.length,
                              itemBuilder: (_, j) {
                                final e = r.entries[j];
                                return ListTile(
                                  dense: true,
                                  leading: Text('${j + 1}',
                                      style: const TextStyle(
                                          color: Colors.white38, fontSize: 12)),
                                  title: Text('${e['temperature']}°C',
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 16)),
                                  trailing: Text(e['time'] ?? '',
                                      style: const TextStyle(
                                          color: Colors.white54, fontSize: 13)),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  void _confirmDelete(BuildContext context, String id, String name) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('기록 삭제', style: TextStyle(color: Colors.white)),
        content: Text('"$name" 을 삭제하시겠습니까?',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(context);
              _delete(id);
            },
            child: const Text('삭제', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
