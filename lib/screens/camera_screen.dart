import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:provider/provider.dart';
import '../services/ocr_service.dart';
import '../services/roi_model.dart';
import '../widgets/roi_overlay.dart';
import '../widgets/result_display.dart';
import '../services/measurement_model.dart';
import '../services/saved_record.dart';
import '../services/record_storage.dart';
import 'records_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  bool _isCameraInitialized = false;
  bool _isStreaming = false;
  bool _isPaused = false;
  int _currentCameraIndex = 0;

  static const int _ocrIntervalMs = 1000;
  DateTime _lastOcrTime = DateTime.fromMillisecondsSinceEpoch(0);

  late final RoiModel _roiModel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _roiModel = RoiModel();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        _showError('사용 가능한 카메라가 없습니다.');
        return;
      }
      await _startCamera(_cameras[_currentCameraIndex]);
    } catch (e) {
      _showError('카메라 초기화 실패: $e');
    }
  }

  Future<void> _startCamera(CameraDescription camera) async {
    final controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    try {
      await controller.initialize();
      if (!mounted) return;

      setState(() {
        _controller = controller;
        _isCameraInitialized = true;
      });

      final ocr = context.read<OcrService>();
      if (!ocr.isModelLoaded) {
        await ocr.loadModel();
      }

      await _startStream();
    } catch (e) {
      _showError('카메라 시작 실패: $e');
    }
  }

  Future<void> _startStream() async {
    if (_controller == null || _isStreaming) return;
    _isStreaming = true;

    final sensorOrientation = _cameras[_currentCameraIndex].sensorOrientation;

    await _controller!.startImageStream((CameraImage image) async {
      if (_isPaused) return;

      final now = DateTime.now();
      if (now.difference(_lastOcrTime).inMilliseconds < _ocrIntervalMs) return;
      _lastOcrTime = now;

      final ocrService = context.read<OcrService>();
      if (ocrService.isProcessing) return;

      final screenSize = _getScreenSize();
      final roiRect = _roiModel.toRect(screenSize);

      await ocrService.recognizeFromCamera(
        cameraImage: image,
        roiRect: roiRect,
        sensorOrientation: sensorOrientation,
        screenSize: screenSize,
      );
    });
  }

  Size _getScreenSize() {
    final view = View.of(context);
    final logicalSize = MediaQuery.of(context).size;
    final dpr = view.devicePixelRatio;
    return Size(
      logicalSize.width * dpr,
      logicalSize.height * dpr,
    );
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    await _controller?.stopImageStream();
    await _controller?.dispose();
    setState(() {
      _isCameraInitialized = false;
      _isStreaming = false;
    });
    _currentCameraIndex = (_currentCameraIndex + 1) % _cameras.length;
    await _startCamera(_cameras[_currentCameraIndex]);
  }

  void _togglePause() {
    setState(() => _isPaused = !_isPaused);
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    if (state == AppLifecycleState.inactive) {
      ctrl.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _startCamera(_cameras[_currentCameraIndex]);
    }
  }

  void _showResultSheet(BuildContext context, MeasurementModel m) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A2E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.3,
        builder: (_, scrollController) => Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.thermostat,
                      color: Color(0xFF00E5FF), size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '측정 기록을 저장하시겠습니까?',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '총 ${m.entries.length}건',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12),
            Expanded(
              child: m.entries.isEmpty
                  ? const Center(
                      child: Text(
                        '기록된 데이터가 없습니다.',
                        style: TextStyle(color: Colors.white38),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: m.entries.length,
                      itemBuilder: (_, i) {
                        final e = m.entries[i];
                        return ListTile(
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E5FF).withOpacity(0.1),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF00E5FF).withOpacity(0.3),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  color: Color(0xFF00E5FF),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          title: Text(
                            '${e.temperature}°C',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            e.timeString,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 13,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white54,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        m.reset();
                      },
                      child: const Text('아니요', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00E5FF),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _showSaveDialog(context, m),
                      child: const Text(
                        '예, 저장',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSaveDialog(BuildContext context, MeasurementModel m) {
    final savedAt = DateTime.now();
    final controller = TextEditingController(
      text: '측정_${savedAt.month}월${savedAt.day}일',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('기록 저장', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('기록 이름',
                style: TextStyle(color: Colors.white54, fontSize: 13)),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white10,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF00E5FF)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '날짜 ${savedAt.year}.${savedAt.month.toString().padLeft(2, '0')}.${savedAt.day.toString().padLeft(2, '0')}  '
              '시간 ${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              '총 ${m.entries.length}건 저장',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00E5FF),
              foregroundColor: Colors.black,
            ),
            onPressed: () async {
              final name = controller.text.trim().isEmpty
                  ? '측정 기록'
                  : controller.text.trim();
              final record = SavedRecord(
                id: savedAt.millisecondsSinceEpoch.toString(),
                name: name,
                savedAt: savedAt,
                entries: m.entries
                    .map((e) => {
                          'time': e.timeString,
                          'temperature': e.temperature,
                        })
                    .toList(),
              );
              await RecordStorage.save(record);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) Navigator.pop(context);
              m.reset();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('기록이 저장되었습니다.')),
                );
              }
            },
            child: const Text('저장'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _roiModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: ChangeNotifierProvider.value(
          value: _roiModel,
          child: Stack(
            children: [
              _buildCameraPreview(),
              if (_isCameraInitialized)
                const Positioned.fill(child: RoiOverlay()),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _buildTopBar(),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _buildBottomPanel(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraPreview() {
    if (!_isCameraInitialized || _controller == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Color(0xFF00E5FF)),
            SizedBox(height: 16),
            Text('카메라 초기화 중...', style: TextStyle(color: Colors.white54)),
          ],
        ),
      );
    }

    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: _controller!.value.previewSize?.height ?? 1,
          height: _controller!.value.previewSize?.width ?? 1,
          child: CameraPreview(_controller!),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withOpacity(0.7), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          const Text(
            'OCR 숫자 인식',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const Spacer(),

          // 경과 시간
          Consumer<MeasurementModel>(
            builder: (context, m, _) => m.isRecording
                ? Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.circle, color: Colors.white, size: 8),
                        const SizedBox(width: 6),
                        Text(
                          m.elapsedString,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          const SizedBox(width: 8),

          // 측정 기록 버튼
          _IconBtn(
            icon: Icons.history,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecordsScreen()),
            ),
            tooltip: '측정 기록',
          ),

          const SizedBox(width: 8),

          _IconBtn(
            icon: _isPaused ? Icons.play_arrow : Icons.pause,
            onTap: _togglePause,
            tooltip: _isPaused ? '인식 재개' : '인식 일시정지',
          ),

          const SizedBox(width: 8),

          // 카메라 전환
          if (_cameras.length > 1)
            _IconBtn(
              icon: Icons.flip_camera_ios_outlined,
              onTap: _switchCamera,
              tooltip: '카메라 전환',
            ),
        ],
      ),
    );
  }

  Widget _buildBottomPanel() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black.withOpacity(0.85), Colors.transparent],
        ),
      ),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Consumer2<OcrService, MeasurementModel>(
            builder: (context, ocr, measurement, _) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                measurement.recordIfNew(ocr.lastResult?.text);
              });
              return ResultDisplay(
                result: ocr.lastResult,
                isProcessing: ocr.isProcessing,
                statusMessage: ocr.statusMessage,
                stableText: measurement.currentTemperature,
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Consumer<RoiModel>(
                builder: (context, roi, _) => _ControlBtn(
                  icon: roi.isEditing ? Icons.lock_outline : Icons.crop_free,
                  label: roi.isEditing ? 'ROI 잠금' : 'ROI 편집',
                  isActive: roi.isEditing,
                  onTap: roi.toggleEdit,
                ),
              ),
              Consumer<MeasurementModel>(
                builder: (context, m, _) => _ControlBtn(
                  icon: m.isRecording
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline,
                  label: m.isRecording ? '측정 종료' : '측정 시작',
                  isActive: m.isRecording,
                  onTap: () {
                    if (m.isRecording) {
                      m.stop();
                      _showResultSheet(context, m);
                    } else {
                      m.start();
                    }
                  },
                ),
              ),
              Consumer<RoiModel>(
                builder: (context, roi, _) => _ControlBtn(
                  icon: Icons.refresh,
                  label: 'ROI 초기화',
                  isActive: false,
                  onTap: roi.reset,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── 아이콘 버튼 (툴바) ────────────────────────────────────────
class _IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  const _IconBtn({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.5),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

// ── 컨트롤 버튼 (하단) ───────────────────────────────────────
class _ControlBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _ControlBtn({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isActive ? const Color(0xFF00E5FF) : Colors.white60;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFF00E5FF).withOpacity(0.15)
                  : Colors.white.withOpacity(0.08),
              shape: BoxShape.circle,
              border: Border.all(
                color: color.withOpacity(0.5),
                width: 1.5,
              ),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
