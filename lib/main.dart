import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'effects.dart';
import 'exercise.dart';
import 'exercise_library.dart';
import 'pose_painter.dart';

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

class _CoachScreenState extends State<CoachScreen>
    with TickerProviderStateMixin {
  static const _blue = Color(0xFF2D6BFF);
  static const _ink = Color(0xFF1B2333);
  static const _sheet = Color(0xFFF1F2F4);
  static const _red = Color(0xFFFF4D4D);
  static const _green = Color(0xFF22B573);
  static const _levelColors = {
    FeedbackLevel.good: _green,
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
  late final List<ExerciseAnalyzer> _exercises = buildExercises();
  int _exerciseIndex = 0;
  ExerciseAnalyzer get _exercise => _exercises[_exerciseIndex];

  // ----- Hiệu ứng -----
  late final AnimationController _repFx = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _pop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));
  late final AnimationController _confetti = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2800));
  late final Animation<double> _popScale = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.35)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 35),
    TweenSequenceItem(
        tween: Tween<double>(begin: 1.35, end: 1.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 65),
  ]).animate(_pop);
  final List<ConfettiParticle> _particles = makeConfetti(70);
  bool _fxGood = true;
  bool _celebrated = false;
  bool _doneSpoken = false;
  int _prevReps = 0;
  int _prevGood = 0;

  // ----- Đếm ngược 3-2-1 trước khi tập -----
  int _countdown = 0;
  int _countdownToken = 0;

  // ----- Giọng nói -----
  final _tts = FlutterTts();
  String _lastSpoken = '';
  DateTime _lastSpokenAt = DateTime(2000);

  // ----- Camera -----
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
      _say(_exercise.setupHint);
      _startCountdown();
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
      if (poses.isNotEmpty && _countdown == 0) {
        fb = _exercise.analyze(poses.first);
        _handleEvents(fb);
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

  // ---------------- Hiệu ứng & âm thanh ----------------

  /// Phát hiện rep mới hoặc hoàn thành mục tiêu để kích hoạt hiệu ứng.
  void _handleEvents(ExerciseFeedback fb) {
    final isRepBased = _exercise.unit == 'rep';
    if (isRepBased && fb.reps > _prevReps) {
      _triggerRepFx(fb.goodReps > _prevGood);
    }
    _prevReps = fb.reps;
    _prevGood = fb.goodReps;

    if (!_celebrated && fb.goodReps >= _exercise.target) {
      _celebrated = true;
      _confetti.forward(from: 0);
      HapticFeedback.heavyImpact();
    }
  }

  void _triggerRepFx(bool good) {
    _fxGood = good;
    _repFx.forward(from: 0);
    if (good) {
      _pop.forward(from: 0);
      HapticFeedback.mediumImpact();
      SystemSound.play(SystemSoundType.click);
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  Future<void> _startCountdown() async {
    final token = ++_countdownToken;
    for (var i = 3; i > 0; i--) {
      if (!mounted || token != _countdownToken) return;
      setState(() => _countdown = i);
      HapticFeedback.selectionClick();
      await Future.delayed(const Duration(seconds: 1));
    }
    if (!mounted || token != _countdownToken) return;
    setState(() => _countdown = 0);
    _say('Bắt đầu!');
  }

  void _speak(ExerciseFeedback fb) {
    if (_celebrated && !_doneSpoken) {
      _doneSpoken = true;
      _say('Xuất sắc! Bạn đã hoàn thành ${_exercise.target} ${_exercise.unit}');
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

  void _resetProgress() {
    _exercise.reset();
    _feedback = null;
    _prevReps = 0;
    _prevGood = 0;
    _celebrated = false;
    _doneSpoken = false;
    _confetti.value = 0;
    _repFx.value = 0;
  }

  void _selectExercise(int index) {
    final n = _exercises.length;
    setState(() {
      _exerciseIndex = ((index % n) + n) % n;
      _resetProgress();
    });
    _say(_exercise.setupHint);
    _startCountdown();
  }

  void _restart() {
    setState(_resetProgress);
    _startCountdown();
  }

  Future<void> _showPicker() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: _sheet,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Chọn bài tập',
                  style: TextStyle(
                      color: _ink, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Flexible(
                child: GridView.count(
                  shrinkWrap: true,
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    for (var i = 0; i < _exercises.length; i++)
                      _pickerTile(ctx, i),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && picked != _exerciseIndex) _selectExercise(picked);
  }

  Widget _pickerTile(BuildContext ctx, int i) {
    final ex = _exercises[i];
    final selected = i == _exerciseIndex;
    final fg = selected ? Colors.white : _ink;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.pop(ctx, i),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected ? _blue : Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ex.icon, color: fg, size: 28),
            const SizedBox(height: 6),
            Text(ex.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                    color: fg, fontSize: 12.5, fontWeight: FontWeight.w800)),
            Text('${ex.target} ${ex.unit}',
                style: TextStyle(color: fg.withOpacity(0.7), fontSize: 11.5)),
          ],
        ),
      ),
    );
  }

  Future<void> _finish() async {
    final fb = _feedback;
    final good = fb?.goodReps ?? 0;
    final total = fb?.reps ?? 0;
    final timed = _exercise.unit != 'rep';
    final String body;
    if (timed) {
      body = good == 0
          ? 'Bạn chưa giữ được giây nào.'
          : 'Bạn giữ đúng tư thế $good giây.\nMục tiêu: ${_exercise.target} giây.';
    } else {
      body = total == 0
          ? 'Bạn chưa tập rep nào.'
          : 'Đạt chuẩn $good/$total rep.\nMục tiêu: ${_exercise.target} rep.';
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Kết thúc ${_exercise.name}'),
        content: Text(body),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tập lại'),
          ),
        ],
      ),
    );
    if (mounted) _restart();
  }

  @override
  void dispose() {
    _countdownToken++;
    _repFx.dispose();
    _pop.dispose();
    _confetti.dispose();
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
          _glowBorder(),
          _floatingText(),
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
          if (_countdown > 0) _countdownOverlay(),
          _confettiLayer(),
        ],
      ),
    );
  }

  /// Viền sáng xanh/đỏ nhấp nháy mỗi khi xong một rep.
  Widget _glowBorder() {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _repFx,
          builder: (context, _) {
            final o = _repFx.value == 0 ? 0.0 : (1 - _repFx.value);
            return Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: (_fxGood ? _green : _red).withOpacity(0.9 * o),
                  width: 10,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Chữ "+1" bay lên và mờ dần.
  Widget _floatingText() {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _repFx,
          builder: (context, _) {
            final v = _repFx.value;
            final o = v == 0 ? 0.0 : (1 - v);
            final scale = 0.8 + 0.6 * (v < 0.3 ? v / 0.3 : 1.0);
            return Align(
              alignment: Alignment(0, -0.1 - 0.5 * v),
              child: Opacity(
                opacity: o.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: scale,
                  child: Text(
                    _fxGood ? '+1' : 'Chưa chuẩn',
                    style: TextStyle(
                      color: _fxGood ? _green : _red,
                      fontSize: _fxGood ? 84 : 38,
                      fontWeight: FontWeight.w900,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 12),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _countdownOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black38,
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: anim,
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: Text(
              '$_countdown',
              key: ValueKey(_countdown),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 140,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _confettiLayer() {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _confetti,
          builder: (context, _) {
            if (_confetti.value == 0 || _confetti.value == 1) {
              return const SizedBox.shrink();
            }
            return CustomPaint(
              size: Size.infinite,
              painter: ConfettiPainter(_confetti.value, _particles),
            );
          },
        ),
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
    final msg = fb?.message ?? _exercise.setupHint;
    final color = _levelColors[fb?.level ?? FeedbackLevel.info]!;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.4), end: Offset.zero)
              .animate(anim),
          child: child,
        ),
      ),
      child: Container(
        key: ValueKey('$msg|${color.value}'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          msg,
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _bottomSheet() {
    final good = _feedback?.goodReps ?? 0;
    final total = _feedback?.reps ?? 0;
    final target = _exercise.target;
    final done = good >= target;
    final progress = target == 0 ? 0.0 : (good / target).clamp(0.0, 1.0);
    final timed = _exercise.unit != 'rep';

    final caption = timed
        ? 'giây giữ đúng tư thế'
        : (total > good
            ? '${total - good} rep chưa đạt chuẩn'
            : 'Chỉ đếm rep đạt chuẩn');

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Tên bài tập: bấm để chọn bài khác.
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _showPicker,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                              begin: const Offset(0, 0.3), end: Offset.zero)
                          .animate(anim),
                      child: child,
                    ),
                  ),
                  child: Row(
                    key: ValueKey(_exercise.name),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_exercise.icon, color: _blue, size: 26),
                      const SizedBox(width: 8),
                      Text(_exercise.name,
                          style: const TextStyle(
                              color: _ink,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5)),
                      const Icon(Icons.expand_more, color: Colors.black45),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => _selectExercise(_exerciseIndex - 1),
                  icon: const Icon(Icons.chevron_left, size: 36),
                  color: Colors.black38,
                  tooltip: 'Bài trước',
                ),
                SizedBox(
                  width: 132,
                  height: 132,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progress),
                        duration: const Duration(milliseconds: 450),
                        curve: Curves.easeOut,
                        builder: (context, v, _) => CustomPaint(
                          size: const Size.square(132),
                          painter: RingPainter(
                            progress: v,
                            color: done ? _green : _blue,
                            track: Colors.black12,
                          ),
                        ),
                      ),
                      ScaleTransition(
                        scale: _popScale,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('$good',
                                style: TextStyle(
                                    color: done ? _green : _blue,
                                    fontSize: 40,
                                    height: 1.0,
                                    fontWeight: FontWeight.w900)),
                            Text('/ $target ${_exercise.unit}',
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 13)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _selectExercise(_exerciseIndex + 1),
                  icon: const Icon(Icons.chevron_right, size: 36),
                  color: Colors.black38,
                  tooltip: 'Bài tiếp theo',
                ),
              ],
            ),
            Text(caption,
                style: const TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 10),
            SizedBox(
              width: 170,
              height: 52,
              child: FilledButton(
                onPressed: _finish,
                style: FilledButton.styleFrom(
                  backgroundColor: done ? _green : _blue,
                  shape: const StadiumBorder(),
                ),
                child: const Icon(Icons.check, size: 30),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
