import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:camera/camera.dart';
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

class OcrService extends ChangeNotifier {
  final TextRecognizer _recognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  bool _isModelLoaded = false;
  bool _isProcessing = false;
  OcrResult? _lastResult;
  String _statusMessage = '준비 중...';

  bool get isModelLoaded => _isModelLoaded;
  bool get isProcessing => _isProcessing;
  OcrResult? get lastResult => _lastResult;
  String get statusMessage => _statusMessage;

  Future<void> loadModel() async {
    _isModelLoaded = true;
    _statusMessage = '준비 완료';
    notifyListeners();
  }

  Future<OcrResult?> recognizeFromCamera({
    required CameraImage cameraImage,
    required Rect roiRect,
    required int sensorOrientation,
    required Size screenSize,
  }) async {
    if (_isProcessing) return _lastResult;
    _isProcessing = true;

    try {
      final full = _yuv420toImage(cameraImage);
      if (full == null) return null;

      final rotated = _applyRotation(full, sensorOrientation);
      final cropped = _cropRoi(rotated, roiRect, screenSize);
      if (cropped == null) return null;

      debugPrint('크롭 크기: ${cropped.width}x${cropped.height}');

      final inputImage = _imageToInputImage(cropped);
      if (inputImage == null) return null;

      final recognizedText = await _recognizer.processImage(inputImage);

      debugPrint('=== ML Kit 인식 결과 ===');
      debugPrint('전체: ${recognizedText.text}');

      final extracted = _extractNumbers(recognizedText.text);

      if (extracted.isNotEmpty) {
        _lastResult = OcrResult(
          text: extracted,
          confidence: 0.9,
          timestamp: DateTime.now(),
        );
        _statusMessage = '인식: $extracted';
      } else {
        _statusMessage =
            _lastResult != null ? '유지 중: ${_lastResult!.text}' : '인식 대기 중...';
      }
      return _lastResult;
    } catch (e) {
      _statusMessage = '추론 오류: $e';
      debugPrint('OCR 오류: $e');
      return null;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  // YUV420 → img.Image
  img.Image? _yuv420toImage(CameraImage image) {
    try {
      final yPlane = image.planes[0];
      final uPlane = image.planes[1];
      final vPlane = image.planes[2];
      final width = image.width;
      final height = image.height;
      final result = img.Image(width: width, height: height);
      final uvPixelStride = uPlane.bytesPerPixel ?? 2;

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final uvIdx =
              (y ~/ 2) * uPlane.bytesPerRow + (x ~/ 2) * uvPixelStride;
          final Y = yPlane.bytes[y * yPlane.bytesPerRow + x];
          final U = uPlane.bytes[uvIdx];
          final V = vPlane.bytes[uvIdx];
          final r = (Y + 1.402 * (V - 128)).round().clamp(0, 255);
          final g = (Y - 0.344136 * (U - 128) - 0.714136 * (V - 128))
              .round()
              .clamp(0, 255);
          final b = (Y + 1.772 * (U - 128)).round().clamp(0, 255);
          result.setPixelRgb(x, y, r, g, b);
        }
      }
      return result;
    } catch (e) {
      debugPrint('YUV 변환 오류: $e');
      return null;
    }
  }

  img.Image _applyRotation(img.Image src, int sensorOrientation) {
    return src;
  }

  img.Image? _cropRoi(img.Image src, Rect roiRect, Size screenSize) {
    try {
      final double camW = src.width.toDouble();
      final double camH = src.height.toDouble();
      final double scrW = screenSize.width;
      final double scrH = screenSize.height;

      final double camAspect = camH / camW;
      final double scrAspect = scrW / scrH;

      double visibleRatioX, visibleRatioY;
      double offsetRatioX, offsetRatioY;

      if (camAspect > scrAspect) {
        visibleRatioY = 1.0;
        visibleRatioX = scrAspect / camAspect;
        offsetRatioX = (1.0 - visibleRatioX) / 2;
        offsetRatioY = 0.0;
      } else {
        visibleRatioX = 1.0;
        visibleRatioY = camAspect / scrAspect;
        offsetRatioY = (1.0 - visibleRatioY) / 2;
        offsetRatioX = 0.0;
      }

      final double rL = roiRect.left / scrW;
      final double rT = roiRect.top / scrH;
      final double rR = roiRect.right / scrW;
      final double rB = roiRect.bottom / scrH;

      final double camRatioX1 = offsetRatioY + rT * visibleRatioY;
      final double camRatioX2 = offsetRatioY + rB * visibleRatioY;
      final double camRatioY1 = 1.0 - (offsetRatioX + rR * visibleRatioX);
      final double camRatioY2 = 1.0 - (offsetRatioX + rL * visibleRatioX);

      final int x = (camRatioX1 * camW).round().clamp(0, src.width - 1);
      final int y = (camRatioY1 * camH).round().clamp(0, src.height - 1);
      final int w =
          ((camRatioX2 - camRatioX1) * camW).round().clamp(1, src.width - x);
      final int h =
          ((camRatioY2 - camRatioY1) * camH).round().clamp(1, src.height - y);

      final cropped = img.copyCrop(src, x: x, y: y, width: w, height: h);
      return img.copyRotate(cropped, angle: 90);
    } catch (e) {
      debugPrint('크롭 오류: $e');
      return null;
    }
  }

  InputImage? _imageToInputImage(img.Image image) {
    try {
      final int width = image.width;
      final int height = image.height;
      final int uvW = width ~/ 2;
      final int uvH = height ~/ 2;

      final nv21 = Uint8List(width * height + uvW * uvH * 2);
      int idx = 0;

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final p = image.getPixel(x, y);
          final r = p.r.toInt();
          final g = p.g.toInt();
          final b = p.b.toInt();
          final yVal = ((66 * r + 129 * g + 25 * b + 128) >> 8) + 16;
          nv21[idx] = yVal.clamp(0, 255);
          idx++;
        }
      }

      for (int y = 0; y < uvH; y++) {
        for (int x = 0; x < uvW; x++) {
          final p = image.getPixel(x * 2, y * 2);
          final r = p.r.toInt();
          final g = p.g.toInt();
          final b = p.b.toInt();
          final vVal = ((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128;
          final uVal = ((112 * r - 94 * g - 18 * b + 128) >> 8) + 128;
          nv21[idx] = vVal.clamp(0, 255);
          idx++;
          nv21[idx] = uVal.clamp(0, 255);
          idx++;
        }
      }

      return InputImage.fromBytes(
        bytes: nv21,
        metadata: InputImageMetadata(
          size: Size(width.toDouble(), height.toDouble()),
          rotation: InputImageRotation.rotation0deg,
          format: InputImageFormat.nv21,
          bytesPerRow: width,
        ),
      );
    } catch (e) {
      debugPrint('InputImage 변환 오류: $e');
      return null;
    }
  }

  String _extractNumbers(String raw) {
    if (raw.isEmpty) return '';

    final text = raw
        .replaceAll('O', '0')
        .replaceAll('o', '0')
        .replaceAll('I', '1')
        .replaceAll('l', '1')
        .replaceAll(',', '.')
        .replaceAll(RegExp(r'\s+'), '');

    for (final match in RegExp(r'\d{2}\.\d').allMatches(text)) {
      final candidate = match.group(0)!;
      final value = double.tryParse(candidate);
      if (_isPlausibleTemperature(value)) {
        return double.parse(candidate).toStringAsFixed(1);
      }
    }

    for (final match in RegExp(r'\d{3}').allMatches(text)) {
      final digits = match.group(0)!;
      final candidate = '${digits.substring(0, 2)}.${digits[2]}';
      final value = double.tryParse(candidate);
      if (_isPlausibleTemperature(value)) {
        return value!.toStringAsFixed(1);
      }
    }

    return '';
  }

  bool _isPlausibleTemperature(double? value) {
    return value != null && value >= 28.0 && value <= 45.0;
  }

  Future<OcrResult?> recognize(img.Image roiImage) async => null;

  @override
  void dispose() {
    _recognizer.close();
    super.dispose();
  }
}
