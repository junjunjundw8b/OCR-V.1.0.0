import 'dart:async';
import 'package:flutter/material.dart';

class MeasurementEntry {
  final DateTime time;
  final String temperature;

  MeasurementEntry({required this.time, required this.temperature});

  String get timeString {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    final s = time.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class TemperatureStabilizer {
  static const double minTemperature = 28.0;
  static const double maxTemperature = 45.0;
  static const double normalStepLimit = 0.5;
  static const double pendingTolerance = 0.15;
  static const int pendingConfirmCount = 2;

  double? _lastAccepted;
  double? _pending;
  int _pendingCount = 0;

  double? get current => _lastAccepted;

  void reset() {
    _lastAccepted = null;
    _pending = null;
    _pendingCount = 0;
  }

  double? update(String? rawText) {
    final parsed = _parse(rawText);
    if (parsed == null) return _lastAccepted;

    if (_lastAccepted == null) {
      _accept(parsed);
      return _lastAccepted;
    }

    final diff = (parsed - _lastAccepted!).abs();
    if (diff <= normalStepLimit) {
      _accept(parsed);
      return _lastAccepted;
    }

    if (_pending != null && (parsed - _pending!).abs() <= pendingTolerance) {
      _pendingCount++;
    } else {
      _pending = parsed;
      _pendingCount = 1;
    }

    if (_pendingCount >= pendingConfirmCount) {
      _accept(parsed);
    }

    return _lastAccepted;
  }

  String format(double value) => value.toStringAsFixed(1);

  void _accept(double value) {
    _lastAccepted = value;
    _pending = null;
    _pendingCount = 0;
  }

  double? _parse(String? rawText) {
    if (rawText == null || rawText.trim().isEmpty) return null;

    final normalized = rawText
        .replaceAll('O', '0')
        .replaceAll('o', '0')
        .replaceAll('I', '1')
        .replaceAll('l', '1')
        .replaceAll(',', '.')
        .replaceAll(RegExp(r'\s+'), '');

    final candidates = <double>[];

    for (final match in RegExp(r'\d{1,2}\.\d').allMatches(normalized)) {
      final value = double.tryParse(match.group(0)!);
      if (value != null) candidates.add(value);
    }

    for (final match in RegExp(r'\d{3}').allMatches(normalized)) {
      final digits = match.group(0)!;
      final value = double.tryParse('${digits.substring(0, 2)}.${digits[2]}');
      if (value != null) candidates.add(value);
    }

    for (final value in candidates) {
      final repaired = _repairMissingTens(value);
      if (_isPlausible(repaired)) return repaired;
    }

    return null;
  }

  double _repairMissingTens(double value) {
    if (value >= 10 || _lastAccepted == null) return value;
    final tens = (_lastAccepted! ~/ 10) * 10;
    return tens + value;
  }

  bool _isPlausible(double value) {
    return value >= minTemperature && value <= maxTemperature;
  }
}

class MeasurementModel extends ChangeNotifier {
  bool _isRecording = false;
  bool _isFinished = false;
  final List<MeasurementEntry> _entries = [];
  Timer? _timer;
  int _elapsedSeconds = 0;
  final TemperatureStabilizer _stabilizer = TemperatureStabilizer();
  double? _currentTemp;

  bool get isRecording => _isRecording;
  bool get isFinished => _isFinished;
  List<MeasurementEntry> get entries => List.unmodifiable(_entries);
  int get elapsedSeconds => _elapsedSeconds;
  String get currentTemperature =>
      _currentTemp == null ? '' : _stabilizer.format(_currentTemp!);

  String get elapsedString {
    final m = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void start() {
    _isRecording = true;
    _isFinished = false;
    _entries.clear();
    _elapsedSeconds = 0;
    _currentTemp = null;
    _stabilizer.reset();

    // 매 초마다 안정화된 현재 온도 기록
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSeconds++;
      if (_currentTemp != null) {
        _entries.add(MeasurementEntry(
          time: DateTime.now(),
          temperature: _stabilizer.format(_currentTemp!),
        ));
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void stop() {
    _timer?.cancel();
    _isRecording = false;
    _isFinished = true;
    notifyListeners();
  }

  void reset() {
    _timer?.cancel();
    _isRecording = false;
    _isFinished = false;
    _entries.clear();
    _elapsedSeconds = 0;
    _currentTemp = null;
    _stabilizer.reset();
    notifyListeners();
  }

  // OCR 결과가 들어올 때 현재 온도만 업데이트한다. 기록은 1초 타이머가 한다.
  void recordIfNew(String? temp) {
    if (!_isRecording) return;
    final stabilized = _stabilizer.update(temp);
    if (stabilized != null && stabilized != _currentTemp) {
      _currentTemp = stabilized;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
