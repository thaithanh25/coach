import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'exercise.dart';
import 'pose_painter.dart';
import 'pushup_analyzer.dart';
import 'squat_analyzer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const CoachApp());
}

class CoachApp extends StatelessWidget {
  const CoachApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Coach Tips',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2D6BFF)),
        useMaterial3: true,
      ),
      home: const CoachScreen(),
    );
  }
}

class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  static const _blue = Color(0xFF2D6BFF);
  static const _ink = Color(0xFF1B2333);
  static const _sheet = Color(0xFFF1F2F4);
  static const _red = Color(0xFFFF4D4D);
  static const _levelColors = {
    FeedbackLevel.good: Color(0xFF22B573),
    FeedbackLevel.info: Color(0xFFF5A524),
    FeedbackLevel.error: _red,
  };
  static const _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  final _detector = PoseDetector(
    options: PoseDetectorOptions(
      mode: PoseDetectionMode.stream,
      model: PoseDetectionModel.base,
    ),
  );
  final List<ExerciseAnalyzer> _exercises = [PushUpAnalyzer(), SquatAnalyzer()];
  int _exerciseIndex = 0;
  ExerciseAnalyzer get _exercise => _exercises[_exerciseIndex];

  final _tts = FlutterTts();
  String _lastSpoken = '';
  DateTime _lastSpokenAt = DateTime(2000);
  bool _announcedDone = false;

  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _cameraIndex = 0;
  bool _busy = false;
  String? _error;

  Pose? _pose;
  Size? _imageSize;
  InputImageRotation? _rotation;
  ExerciseFeedback? _feedback;

  @override
  void initState() {
    super.initState();
    _tts.setLanguage('vi-VN');
    _tts.setSpeechRate(0.5);
    _initCameras();
  }

  // ---------------- Camera ----------------

  Future<void> _initCameras() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _error = 'Không tìm thấy camera trên thiết bị này');
        return;
      }
      final front = _cameras
          .indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      _cameraIndex = front >= 0 ? front : 0;
      await _startCamera();
    } catch (e) {
      setState(() => _error = 'Không mở được camera: $e');
    }
  }

  Future<void> _startCamera() async {
    final controller = CameraController(
      _cameras[_cameraIndex],
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    _controller = controller;
    await controller.initialize();
    if (!mounted) return;
    await controller.startImageStream(_processFrame);
    setState(() {});
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    final old = _controller;
    setState(() {
      _controller = null;
      _pose = null;
    });
    await old?.stopImageStream();
    await old?.dispose();
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    await _startCamera();
  }

  Future<void> _processFrame(CameraImage image) async {
    if (_busy) return;
    _busy = true;
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final poses = await _detector.processImage(input);
      if (!mounted) return;

      ExerciseFeedback? fb;
      if (poses.isNotEmpty) {
        fb = _exercise.analyze(poses.first);
        _speak(fb);
      }
      setState(() {
        _pose = poses.isNotEmpty ? poses.first : null;
        _imageSize = input.metadata!.size;
        _rotation = input.metadata!.rotation;
        _feedback = fb ?? _feedback;
      });
    } catch (_) {
      // Bỏ qua khung hình lỗi.
    } finally {
      _busy = false;
    }
  }

  InputImage? _toInputImage(CameraImage image) {
    final controller = _controller;
    if (controller == null) return null;
    final camera = _cameras[_cameraIndex];
    final sensor = camera.sensorOrientation;

    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensor);
    } else {
      var comp = _orientations[controller.value.deviceOrientation];
      if (comp == null) return null;
      comp = camera.lensDirection == CameraLensDirection.front
          ? (sensor + comp) % 360
          : (sensor - comp + 360) % 360;
      rotation = InputImageRotationValue.fromRawValue(comp);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }
    if (image.planes.length != 1) return null;
    final plane = image.planes.first;

    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  // ---------------- Giọng nói ----------------

  void _speak(ExerciseFeedback fb) {
    if (!_announcedDone && fb.goodReps >= _exercise.target) {
      _announcedDone = true;
      _say('Xuất sắc! Bạn đã hoàn thành ${_exercise.target} rep');
      return;
    }
    final now = DateTime.now();
    final since = now.difference(_lastSpokenAt);
    final changed = fb.message != _lastSpoken;
    final repeatError =
        fb.level == FeedbackLevel.error && since > const Duration(seconds: 4);
    if ((changed && since > const Duration(milliseconds: 1500)) || repeatError) {
      _say(fb.message);
    }
  }

  void _say(String text) {
    _lastSpoken = text;
    _lastSpokenAt = DateTime.now();
    _tts.speak(text);
  }

  // ---------------- Điều khiển ----------------

  void _changeExercise(int delta) {
    setState(() {
      _exerciseIndex = (_exerciseIndex + delta) % _exercises.length;
      if (_exerciseIndex < 0) _exerciseIndex += _exercises.length;
      _exercise.reset();
      _feedback = null;
      _announcedDone = false;
    });
    _say(_exercise.setupHint);
  }

  void _restart() {
    setState(() {
      _exercise.reset();
      _feedback = null;
      _announcedDone = false;
    });
  }

  Future<void> _finish() async {
    final fb = _feedback;
    final good = fb?.goodReps ?? 0;
    final total = fb?.reps ?? 0;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Kết thúc ${_exercise.name}'),
        content: Text(total == 0
            ? 'Bạn chưa tập rep nào.'
            : 'Đạt chuẩn $good/$total rep.\n'
                'Mục tiêu: ${_exercise.target} rep.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tập lại'),
          ),
        ],
      ),
    );
    _restart();
  }

  @override
  void dispose() {
    _controller?.stopImageStream();
    _controller?.dispose();
    _detector.close();
    _tts.stop();
    super.dispose();
  }

  // ---------------- Giao diện ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _sheet,
      body: Column(
        children: [
          Expanded(child: _cameraArea()),
          _bottomSheet(),
        ],
      ),
    );
  }

  Widget _cameraArea() {
    final controller = _controller;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    final fb = _feedback;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(color: Colors.black),
          Center(
            child: CameraPreview(
              controller,
              child: (_pose != null && _imageSize != null && _rotation != null)
                  ? CustomPaint(
                      painter: PosePainter(
                        pose: _pose!,
                        imageSize: _imageSize!,
                        rotation: _rotation!,
                        lens: _cameras[_cameraIndex].lensDirection,
                        trackedJoints: fb?.trackedJoints ?? const {},
                        badJoints: fb?.badJoints ?? const {},
                      ),
                    )
                  : null,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _angleChip(fb),
                      const Spacer(),
                      _roundButton(Icons.restart_alt, Colors.white, _ink,
                          _restart, 'Tập lại từ đầu'),
                      const SizedBox(width: 10),
                      if (_cameras.length > 1)
                        _roundButton(Icons.cameraswitch, _red, Colors.white,
                            _switchCamera, 'Đổi camera'),
                    ],
                  ),
                  const Spacer(),
                  _feedbackBanner(fb),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _angleChip(ExerciseFeedback? fb) {
    final angles = fb?.angles ?? const {};
    if (angles.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _ink.withOpacity(0.75),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: angles.entries
            .map((e) => Text('${e.key} ${e.value.round()}°',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)))
            .toList(),
      ),
    );
  }

  Widget _roundButton(IconData icon, Color bg, Color fg, VoidCallback onTap,
      String tooltip) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        elevation: 3,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(icon, color: fg, size: 26),
          ),
        ),
      ),
    );
  }

  Widget _feedbackBanner(ExerciseFeedback? fb) {
    final color = _levelColors[fb?.level ?? FeedbackLevel.info]!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        fb?.message ?? _exercise.setupHint,
        textAlign: TextAlign.center,
        style: const TextStyle(
            color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _bottomSheet() {
    final good = _feedback?.goodReps ?? 0;
    final total = _feedback?.reps ?? 0;
    final done = good >= _exercise.target;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_exercise.name,
                style: const TextStyle(
                    color: _ink,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5)),
            const SizedBox(height: 2),
            Text('$good/${_exercise.target}',
                style: const TextStyle(
                    color: _blue,
                    fontSize: 46,
                    height: 1.1,
                    fontWeight: FontWeight.w900)),
            Text(
              total > good
                  ? '${total - good} rep chưa đạt chuẩn'
                  : 'Chỉ đếm rep đạt chuẩn',
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => _changeExercise(-1),
                  icon: const Icon(Icons.chevron_left, size: 36),
                  color: Colors.black38,
                  tooltip: 'Bài trước',
                ),
                SizedBox(
                  width: 150,
                  height: 56,
                  child: FilledButton(
                    onPressed: _finish,
                    style: FilledButton.styleFrom(
                      backgroundColor: done ? const Color(0xFF22B573) : _blue,
                      shape: const StadiumBorder(),
                    ),
                    child: const Icon(Icons.check, size: 32),
                  ),
                ),
                IconButton(
                  onPressed: () => _changeExercise(1),
                  icon: const Icon(Icons.chevron_right, size: 36),
                  color: Colors.black38,
                  tooltip: 'Bài tiếp theo',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
