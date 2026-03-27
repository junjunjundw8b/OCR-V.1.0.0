import 'dart:typed_data';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class OcrResult {
  final String text;
  final double confidence;
  final DateTime timestamp;

  const OcrResult({
    required this.text,
    required this.confidence,
    required this.timestamp,
  });
}

/// - 모델: keras_ocr_float16.tflite  (_ctc 없는 버전 → Flex op 불필요)
/// - 입력: RGB 3채널, 200x31 (WxH), ImageNet 정규화
/// - 출력: [1, timesteps, num_classes] → Dart에서 CTC Greedy 디코딩
class OcrService extends ChangeNotifier {
  Interpreter? _interpreter;
  bool _isModelLoaded = false;
  bool _isProcessing = false;
  OcrResult? _lastResult;
  String _statusMessage = '모델 로딩 중...';

  bool get isModelLoaded => _isModelLoaded;
  bool get isProcessing => _isProcessing;
  OcrResult? get lastResult => _lastResult;
  String get statusMessage => _statusMessage;

  static const int modelInputW = 200;
  static const int modelInputH = 31;
  static const int modelInputC = 3;

  static const String _charset =
      ' !"#\$%&\'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ'
      '[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~';

  Future<void> loadModel() async {
    try {
      _statusMessage = '모델 로딩 중...';
      notifyListeners();

      final options = InterpreterOptions()..threads = 2;
      _interpreter = await Interpreter.fromAsset(
        'assets/models/keras_ocr_float16.tflite', // ← 파일명 변경
        options: options,
      );

      _isModelLoaded = true;
      _statusMessage = '준비 완료';
    } catch (e, stackTrace) {
      _statusMessage = '추론 오류: $e';
      debugPrint('=== 추론 오류 상세 ===');
      debugPrint('error: $e');
      debugPrint('stack: $stackTrace');
      // 모델 입출력 shape 확인
      debugPrint('input shape: ${_interpreter!.getInputTensor(0).shape}');
      debugPrint('output shape: ${_interpreter!.getOutputTensor(0).shape}');
      return null;
    }
    notifyListeners();
  }

  Future<OcrResult?> recognize(img.Image roiImage) async {
    if (!_isModelLoaded || _interpreter == null) return null;
    if (_isProcessing) return _lastResult;

    _isProcessing = true;

    try {
      // ── 수정: Float32List → [1][H][W][C] 중첩 List로 변환 ──
      final flat = _preprocess(roiImage);
      final input = List.generate(1, (_) =>
          List.generate(modelInputH, (y) =>
              List.generate(modelInputW, (x) =>
                  List.generate(modelInputC, (c) =>
                  flat[y * modelInputW * modelInputC + x * modelInputC + c]
                  )
              )
          )
      );

      final outputShape = _interpreter!.getOutputTensor(0).shape;
      final outputBuffer = List.generate(
        outputShape[0],
            (_) => List.generate(
          outputShape[1],
              (_) => List<double>.filled(outputShape[2], 0.0),
        ),
      );

      _interpreter!.run(input, outputBuffer); // ← input으로 교체

      final decoded = _ctcGreedyDecode(outputBuffer[0]);
      final confidence = _calcConfidence(outputBuffer[0]);

      final result = OcrResult(
        text: decoded,
        confidence: confidence,
        timestamp: DateTime.now(),
      );

      _lastResult = result;
      _statusMessage = decoded.isEmpty ? '인식 실패' : '인식: $decoded';
      return result;
    } catch (e, stackTrace) {
      _statusMessage = '추론 오류: $e';
      debugPrint('추론 오류: $e');
      debugPrint('input shape: ${_interpreter!.getInputTensor(0).shape}');
      debugPrint('output shape: ${_interpreter!.getOutputTensor(0).shape}');
      debugPrint('$stackTrace');
      return null;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  Float32List _preprocess(img.Image src) {
    final resized = img.copyResize(
      src,
      width: modelInputW,
      height: modelInputH,
      interpolation: img.Interpolation.linear,
    );

    const mean = [0.485, 0.456, 0.406];
    const std  = [0.229, 0.224, 0.225];

    final buffer = Float32List(1 * modelInputH * modelInputW * modelInputC);
    int idx = 0;

    for (int y = 0; y < modelInputH; y++) {
      for (int x = 0; x < modelInputW; x++) {
        final pixel = resized.getPixel(x, y);
        buffer[idx++] = (pixel.r / 255.0 - mean[0]) / std[0];
        buffer[idx++] = (pixel.g / 255.0 - mean[1]) / std[1];
        buffer[idx++] = (pixel.b / 255.0 - mean[2]) / std[2];
      }
    }
    return buffer;
  }

  // blank = 마지막 인덱스, 직전과 같은 문자는 무시 (CTC 규칙)
  String _ctcGreedyDecode(List<List<double>> logits) {
    final blankIdx = logits.first.length - 1;
    final sb = StringBuffer();
    int prev = -1;

    for (final frame in logits) {
      int best = 0;
      double bestVal = frame[0];
      for (int i = 1; i < frame.length; i++) {
        if (frame[i] > bestVal) {
          bestVal = frame[i];
          best = i;
        }
      }

      if (best != blankIdx && best != prev) {
        final charIdx = best - 1; // 1-based → 0-based
        if (charIdx >= 0 && charIdx < _charset.length) {
          sb.write(_charset[charIdx]);
        }
      }
      prev = best;
    }

    return sb.toString().trim();
  }

  double _calcConfidence(List<List<double>> logits) {
    if (logits.isEmpty) return 0.0;
    double sum = 0;
    for (final frame in logits) {
      sum += frame.reduce(max);
    }
    return (sum / logits.length).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _interpreter?.close();
    super.dispose();
  }
}