import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/roi_model.dart';

class RoiOverlay extends StatelessWidget {
  const RoiOverlay({super.key});

  static const double _handleSize = 28.0;
  static const double _borderWidth = 2.5;
  static const Color _roiColor = Color(0xFF00E5FF);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final dpr = View.of(context).devicePixelRatio;
      final screenSize = Size(
        constraints.maxWidth * dpr,
        constraints.maxHeight * dpr,
      );

      return Consumer<RoiModel>(builder: (context, roi, _) {
        final rect = roi.toRect(screenSize);
        final displayRect = Rect.fromLTWH(
          rect.left / dpr,
          rect.top / dpr,
          rect.width / dpr,
          rect.height / dpr,
        );

        return Stack(
          children: [
            _buildMask(
                displayRect, Size(constraints.maxWidth, constraints.maxHeight)),
            Positioned(
              left: displayRect.left,
              top: displayRect.top,
              width: displayRect.width,
              height: displayRect.height,
              child:
                  _RoiBox(roi: roi, screenSize: screenSize, rect: displayRect),
            ),
            if (roi.isEditing)
              Positioned(
                left: displayRect.right - _handleSize / 2,
                top: displayRect.bottom - _handleSize / 2,
                child: _ResizeHandle(roi: roi, screenSize: screenSize),
              ),
            if (roi.isEditing)
              Positioned(
                left: displayRect.left,
                top: displayRect.top - 26,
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
          ? (details) =>
              roi.move(details.delta.dx, details.delta.dy, screenSize)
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
    ];
  }
}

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

class _MaskPainter extends CustomPainter {
  final Rect roi;
  _MaskPainter(this.roi);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withOpacity(0.45);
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
