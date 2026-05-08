import 'package:flutter/material.dart';
import '../services/ocr_service.dart';

class ResultDisplay extends StatelessWidget {
  final OcrResult? result;
  final bool isProcessing;
  final String statusMessage;
  final String stableText;

  const ResultDisplay({
    super.key,
    required this.result,
    required this.isProcessing,
    required this.statusMessage,
    this.stableText = '',
  });

  @override
  Widget build(BuildContext context) {
    final displayText = stableText.isNotEmpty ? stableText : result?.text ?? '';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF00E5FF).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // 인식 상태 아이콘
          _StatusIcon(isProcessing: isProcessing, result: result),
          const SizedBox(width: 14),

          // 텍스트 영역
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // 인식된 숫자
                Text(
                  displayText.isEmpty ? '—' : displayText,
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    color: displayText.isNotEmpty
                        ? const Color(0xFF00E5FF)
                        : Colors.white38,
                    letterSpacing: 3,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),

                const SizedBox(height: 2),

                // 신뢰도 + 상태
                Row(
                  children: [
                    if (result != null) ...[
                      _ConfidenceBar(confidence: result!.confidence),
                      const SizedBox(width: 8),
                      Text(
                        '${(result!.confidence * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      statusMessage,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final bool isProcessing;
  final OcrResult? result;

  const _StatusIcon({required this.isProcessing, required this.result});

  @override
  Widget build(BuildContext context) {
    if (isProcessing) {
      return const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Color(0xFF00E5FF),
        ),
      );
    }

    final hasResult = result != null && result!.text.isNotEmpty;
    return Icon(
      hasResult ? Icons.check_circle_outline : Icons.radio_button_unchecked,
      color: hasResult ? const Color(0xFF00E5FF) : Colors.white24,
      size: 24,
    );
  }
}

class _ConfidenceBar extends StatelessWidget {
  final double confidence;
  const _ConfidenceBar({required this.confidence});

  @override
  Widget build(BuildContext context) {
    Color barColor;
    if (confidence >= 0.8) {
      barColor = const Color(0xFF00E5FF);
    } else if (confidence >= 0.5) {
      barColor = Colors.orange;
    } else {
      barColor = Colors.red;
    }

    return SizedBox(
      width: 48,
      height: 4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(
          value: confidence,
          backgroundColor: Colors.white12,
          valueColor: AlwaysStoppedAnimation<Color>(barColor),
        ),
      ),
    );
  }
}
