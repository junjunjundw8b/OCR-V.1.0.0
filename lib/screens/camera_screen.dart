import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:provider/provider.dart';
import '../services/ocr_service.dart';
import '../services/roi_model.dart';
import '../services/camera_processor.dart';
import '../widgets/roi_overlay.dart';
import '../widgets/result_display.dart';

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

  // OCR 처리 주기 (밀리초)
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

  // ── 카메라 초기화 ────────────────────────────────────────────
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
      ResolutionPreset.high,       // 720p – 성능과 화질 균형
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

      // 모델 로드 (처음 한 번)
      final ocr = context.read<OcrService>();
      if (!ocr.isModelLoaded) {
        await ocr.loadModel();
      }

      // 이미지 스트림 시작
      await _startStream();
    } catch (e) {
      _showError('카메라 시작 실패: $e');
    }
  }

  // ── 이미지 스트림 ────────────────────────────────────────────
  Future<void> _startStream() async {
    if (_controller == null || _isStreaming) return;
    _isStreaming = true;

    await _controller!.startImageStream((CameraImage image) async {
      if (_isPaused) return;

      final now = DateTime.now();
      final elapsed = now.difference(_lastOcrTime).inMilliseconds;
      if (elapsed < _ocrIntervalMs) return; // 주기 제한
      _lastOcrTime = now;

      final ocrService = context.read<OcrService>();
      if (ocrService.isProcessing) return;

      // 프레임 변환
      final frame = CameraProcessor.convert(image);
      if (frame == null) return;

      // ROI 크롭
      final screenSize = _getScreenSize();
      final cameraSize = Size(
        image.width.toDouble(),
        image.height.toDouble(),
      );
      final roiRect = _roiModel.toCameraRect(cameraSize, screenSize);
      final cropped = CameraProcessor.cropRoi(frame, roiRect);
      if (cropped == null) return;

      // OCR 추론
      await ocrService.recognize(cropped);
    });
  }

  Size _getScreenSize() {
    final size = MediaQuery.of(context).size;
    return size;
  }

  // ── 카메라 전/후면 전환 ──────────────────────────────────────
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

  // ── 일시정지 / 재개 ──────────────────────────────────────────
  void _togglePause() {
    setState(() => _isPaused = !_isPaused);
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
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

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _roiModel.dispose();
    super.dispose();
  }

  // ── UI ───────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: ChangeNotifierProvider.value(
          value: _roiModel,
          child: Stack(
            children: [
              // 1) 카메라 프리뷰
              _buildCameraPreview(),

              // 2) ROI 오버레이
              if (_isCameraInitialized)
                const Positioned.fill(child: RoiOverlay()),

              // 3) 상단 툴바
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _buildTopBar(),
              ),

              // 4) 하단 결과 + 컨트롤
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
          // 앱 타이틀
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
          // OCR 결과 표시
          Consumer<OcrService>(
            builder: (context, ocr, _) => ResultDisplay(
              result: ocr.lastResult,
              isProcessing: ocr.isProcessing,
              statusMessage: ocr.statusMessage,
            ),
          ),

          const SizedBox(height: 8),

          // 컨트롤 버튼 행
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // ROI 편집 토글
              Consumer<RoiModel>(
                builder: (context, roi, _) => _ControlBtn(
                  icon: roi.isEditing ? Icons.lock_outline : Icons.crop_free,
                  label: roi.isEditing ? 'ROI 잠금' : 'ROI 편집',
                  isActive: roi.isEditing,
                  onTap: roi.toggleEdit,
                ),
              ),

              // 일시정지 / 재개
              _ControlBtn(
                icon: _isPaused ? Icons.play_arrow : Icons.pause,
                label: _isPaused ? '재개' : '일시정지',
                isActive: _isPaused,
                onTap: _togglePause,
              ),

              // ROI 초기화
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
    final color =
        isActive ? const Color(0xFF00E5FF) : Colors.white60;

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
