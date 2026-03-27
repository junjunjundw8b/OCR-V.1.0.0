import 'package:flutter/material.dart';

/// ROI (Region of Interest) 상태 모델
/// 화면 좌표계 기준 (0.0 ~ 1.0 비율로 저장 → 해상도 독립적)
class RoiModel extends ChangeNotifier {
  // 화면 비율 기준 위치 & 크기
  double _left = 0.2;
  double _top = 0.3;
  double _width = 0.6;
  double _height = 0.2;

  double get left => _left;
  double get top => _top;
  double get width => _width;
  double get height => _height;

  bool _isEditing = false;
  bool get isEditing => _isEditing;

  void toggleEdit() {
    _isEditing = !_isEditing;
    notifyListeners();
  }

  // ── 이동 ──────────────────────────────────────────────────────
  void move(double dx, double dy, Size screenSize) {
    _left = (_left + dx / screenSize.width).clamp(0.0, 1.0 - _width);
    _top = (_top + dy / screenSize.height).clamp(0.0, 1.0 - _height);
    notifyListeners();
  }

  // ── 우하단 핸들로 리사이즈 ────────────────────────────────────
  void resize(double dx, double dy, Size screenSize) {
    final newW = _width + dx / screenSize.width;
    final newH = _height + dy / screenSize.height;

    // 최소 크기 제한
    _width = newW.clamp(0.1, 1.0 - _left);
    _height = newH.clamp(0.05, 1.0 - _top);
    notifyListeners();
  }

  // ── 픽셀 좌표로 변환 ─────────────────────────────────────────
  Rect toRect(Size screenSize) {
    return Rect.fromLTWH(
      _left * screenSize.width,
      _top * screenSize.height,
      _width * screenSize.width,
      _height * screenSize.height,
    );
  }

  // ── 카메라 이미지 픽셀 좌표로 변환 ───────────────────────────
  /// previewSize: 카메라 프리뷰 실제 해상도 (e.g. 1280×720)
  /// screenSize:  화면에 표시되는 크기
  Rect toCameraRect(Size previewSize, Size screenSize) {
    final scaleX = previewSize.width / screenSize.width;
    final scaleY = previewSize.height / screenSize.height;

    return Rect.fromLTWH(
      _left * screenSize.width * scaleX,
      _top * screenSize.height * scaleY,
      _width * screenSize.width * scaleX,
      _height * screenSize.height * scaleY,
    );
  }

  // ── 리셋 ─────────────────────────────────────────────────────
  void reset() {
    _left = 0.2;
    _top = 0.3;
    _width = 0.6;
    _height = 0.2;
    notifyListeners();
  }
}
