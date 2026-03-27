import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/roi_model.dart';

/// 카메라 프리뷰 위에 오버레이되는 ROI 박스
/// - 중앙 드래그: 이동
/// - 우하단 핸들 드래그: 리사이즈
/// - isEditing == true 일 때만 조작 가능
class RoiOverlay extends StatelessWidget {
  const RoiOverlay({super.key});

  static const double _handleSize = 28.0;
  static const double _borderWidth = 2.5;
  static const Color _roiColor = Color(0xFF00E5FF);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final screenSize = Size(constraints.maxWidth, constraints.maxHeight);

      return Consumer<RoiModel>(builder: (context, roi, _) {
        final rect = roi.toRect(screenSize);

        return Stack(
          children: [
            // ── 반투명 마스크 (ROI 밖을 어둡게) ──────────────────
            _buildMask(rect, screenSize),

            // ── ROI 박스 테두리 ───────────────────────────────────
            Positioned(
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              child: _RoiBox(roi: roi, screenSize: screenSize, rect: rect),
            ),

            // ── 리사이즈 핸들 (우하단) ───────────────────────────
            if (roi.isEditing)
              Positioned(
                left: rect.right - _handleSize / 2,
                top: rect.bottom - _handleSize / 2,
                child: _ResizeHandle(roi: roi, screenSize: screenSize),
              ),

            // ── 편집 힌트 레이블 ─────────────────────────────────
            if (roi.isEditing)
              Positioned(
                left: rect.left,
                top: rect.top - 26,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _roiColor.withOpacity(0.85),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    '드래그: 이동  •  ↘ 핸들: 크기조절',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        );
      });
    });
  }

  Widget _buildMask(Rect roi, Size screenSize) {
    return CustomPaint(
      size: screenSize,
      painter: _MaskPainter(roi),
    );
  }
}

// ── ROI 박스 (드래그 이동) ─────────────────────────────────────
class _RoiBox extends StatelessWidget {
  final RoiModel roi;
  final Size screenSize;
  final Rect rect;

  const _RoiBox({
    required this.roi,
    required this.screenSize,
    required this.rect,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanUpdate: roi.isEditing
          ? (details) => roi.move(details.delta.dx, details.delta.dy, screenSize)
          : null,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: roi.isEditing
                ? const Color(0xFF00E5FF)
                : const Color(0xFF00E5FF).withOpacity(0.7),
            width: RoiOverlay._borderWidth,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Stack(
          children: [
            // 코너 마커 4개
            ..._corners(roi.isEditing),
          ],
        ),
      ),
    );
  }

  List<Widget> _corners(bool active) {
    const size = 14.0;
    const color = Color(0xFF00E5FF);
    final opacity = active ? 1.0 : 0.6;

    Widget corner(Alignment align) => Align(
          alignment: align,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color.withOpacity(opacity),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );

    return [
      corner(Alignment.topLeft),
      corner(Alignment.topRight),
      corner(Alignment.bottomLeft),
      // 우하단은 리사이즈 핸들이 대신함
    ];
  }
}

// ── 리사이즈 핸들 ─────────────────────────────────────────────
class _ResizeHandle extends StatelessWidget {
  final RoiModel roi;
  final Size screenSize;

  const _ResizeHandle({required this.roi, required this.screenSize});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanUpdate: (details) =>
          roi.resize(details.delta.dx, details.delta.dy, screenSize),
      child: Container(
        width: RoiOverlay._handleSize,
        height: RoiOverlay._handleSize,
        decoration: BoxDecoration(
          color: const Color(0xFF00E5FF),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00E5FF).withOpacity(0.5),
              blurRadius: 8,
              spreadRadius: 2,
            ),
          ],
        ),
        child: const Icon(Icons.open_in_full, size: 14, color: Colors.black),
      ),
    );
  }
}

// ── 마스크 페인터 (ROI 외부 어둡게) ──────────────────────────
class _MaskPainter extends CustomPainter {
  final Rect roi;
  _MaskPainter(this.roi);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withOpacity(0.45);

    // 전체 화면 - ROI 영역 = 4개 사각형
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, roi.top), paint);
    canvas.drawRect(
        Rect.fromLTWH(0, roi.bottom, size.width, size.height - roi.bottom),
        paint);
    canvas.drawRect(Rect.fromLTWH(0, roi.top, roi.left, roi.height), paint);
    canvas.drawRect(
        Rect.fromLTWH(roi.right, roi.top, size.width - roi.right, roi.height),
        paint);
  }

  @override
  bool shouldRepaint(_MaskPainter old) => old.roi != roi;
}
