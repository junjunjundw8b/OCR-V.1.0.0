import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

/// 카메라 프레임 처리기
/// - CameraImage (YUV420 / BGRA8888) → img.Image 변환
/// - ROI 크롭 후 OCR 서비스에 전달
class CameraProcessor {
  /// YUV420 → img.Image (안드로이드 기본 포맷)
  static img.Image? fromYUV420(CameraImage cameraImage) {
    try {
      final int width = cameraImage.width;
      final int height = cameraImage.height;

      final yPlane = cameraImage.planes[0];
      final uPlane = cameraImage.planes[1];
      final vPlane = cameraImage.planes[2];

      final Uint8List yBytes = yPlane.bytes;
      final Uint8List uBytes = uPlane.bytes;
      final Uint8List vBytes = vPlane.bytes;

      final int uvRowStride = uPlane.bytesPerRow;
      final int uvPixelStride = uPlane.bytesPerPixel ?? 2;

      final image = img.Image(width: width, height: height);

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final int uvIndex =
              uvPixelStride * (x >> 1) + uvRowStride * (y >> 1);

          final int Y = yBytes[y * yPlane.bytesPerRow + x];
          final int U = uBytes[uvIndex];
          final int V = vBytes[uvIndex];

          // YUV → RGB 변환
          int r = (Y + 1.402 * (V - 128)).round().clamp(0, 255);
          int g = (Y - 0.344136 * (U - 128) - 0.714136 * (V - 128))
              .round()
              .clamp(0, 255);
          int b = (Y + 1.772 * (U - 128)).round().clamp(0, 255);

          image.setPixelRgb(x, y, r, g, b);
        }
      }
      return image;
    } catch (_) {
      return null;
    }
  }

  /// BGRA8888 → img.Image (iOS 기본 포맷)
  static img.Image? fromBGRA8888(CameraImage cameraImage) {
    try {
      final bytes = cameraImage.planes[0].bytes;
      final width = cameraImage.width;
      final height = cameraImage.height;

      final image = img.Image(width: width, height: height);
      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final int offset = (y * width + x) * 4;
          final b = bytes[offset];
          final g = bytes[offset + 1];
          final r = bytes[offset + 2];
          // offset + 3 = alpha (무시)
          image.setPixelRgb(x, y, r, g, b);
        }
      }
      return image;
    } catch (_) {
      return null;
    }
  }

  /// CameraImage → img.Image (포맷 자동 선택)
  static img.Image? convert(CameraImage cameraImage) {
    switch (cameraImage.format.group) {
      case ImageFormatGroup.yuv420:
        return fromYUV420(cameraImage);
      case ImageFormatGroup.bgra8888:
        return fromBGRA8888(cameraImage);
      default:
        return null;
    }
  }

  /// ROI 영역 크롭
  /// roiRect: 카메라 이미지 픽셀 좌표계 기준
  static img.Image? cropRoi(img.Image source, Rect roiRect) {
    try {
      final x = roiRect.left.toInt().clamp(0, source.width - 1);
      final y = roiRect.top.toInt().clamp(0, source.height - 1);
      final w = roiRect.width.toInt().clamp(1, source.width - x);
      final h = roiRect.height.toInt().clamp(1, source.height - y);

      return img.copyCrop(source, x: x, y: y, width: w, height: h);
    } catch (_) {
      return null;
    }
  }
}
