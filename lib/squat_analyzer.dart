import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'exercise.dart';

class SquatAnalyzer implements ExerciseAnalyzer {
  // ----- Ngưỡng (chỉnh theo ý huấn luyện viên) -----
  static const double standingAngle = 160; // gối gần thẳng = đang đứng
  static const double startDownAngle = 140; // gối gập dưới mức này = bắt đầu xuống
  static const double depthAngle = 95; // gối <= 95° = đủ sâu
  static const double maxTorsoLean = 45; // thân nghiêng quá 45° = đổ người
  static const double minLikelihood = 0.5;

  @override
  String get name => 'SQUAT';
  @override
  String get unit => 'rep';
  @override
  IconData get icon => Icons.airline_seat_legroom_extra;
  @override
  String get setupHint => 'Đứng nghiêng một bên, cách camera 2–3 mét';
  @override
  int get target => 15;

  final _knee = Smoother();
  final _lean = Smoother();
  bool _isDown = false;
  double _minKnee = 180, _maxLean = 0;
  int _reps = 0, _goodReps = 0;
  String _message = 'Đứng nghiêng một bên, cách camera 2–3 mét';
  FeedbackLevel _level = FeedbackLevel.info;

  @override
  void reset() {
    _knee.clear();
    _lean.clear();
    _isDown = false;
    _reps = 0;
    _goodReps = 0;
    _message = setupHint;
    _level = FeedbackLevel.info;
  }

  @override
  ExerciseFeedback analyze(Pose pose) {
    final lm = pose.landmarks;
    final side = pickVisibleSide(lm, const [
      PoseLandmarkType.leftShoulder,
      PoseLandmarkType.leftHip,
      PoseLandmarkType.leftKnee,
      PoseLandmarkType.leftAnkle,
    ], const [
      PoseLandmarkType.rightShoulder,
      PoseLandmarkType.rightHip,
      PoseLandmarkType.rightKnee,
      PoseLandmarkType.rightAnkle,
    ]);
    final pts = side.map((t) => lm[t]).toList();
    if (pts.any((p) => p == null || p.likelihood < minLikelihood)) {
      return _out('Lùi ra xa để camera thấy từ vai đến cổ chân',
          FeedbackLevel.info, side);
    }
    final shoulder = pts[0]!, hip = pts[1]!, knee = pts[2]!, ankle = pts[3]!;

    final kneeAngle = _knee.add(jointAngle(hip, knee, ankle));
    final torsoLean = _lean.add(angleFromVertical(hip, shoulder));
    final bad = <PoseLandmarkType>{};

    if (!_isDown && kneeAngle < startDownAngle) {
      _isDown = true;
      _minKnee = kneeAngle;
      _maxLean = torsoLean;
    }

    if (_isDown) {
      _minKnee = min(_minKnee, kneeAngle);
      _maxLean = max(_maxLean, torsoLean);

      if (torsoLean > maxTorsoLean) {
        _set('Giữ ngực thẳng, đừng đổ người về trước', FeedbackLevel.error);
        bad.addAll([side[0], side[1]]);
      } else if (kneeAngle <= depthAngle) {
        _set('Đủ sâu rồi, đẩy lên!', FeedbackLevel.good);
      } else {
        _set('Hạ hông xuống thêm', FeedbackLevel.info);
      }

      if (kneeAngle > standingAngle) {
        _isDown = false;
        _reps++;
        final deep = _minKnee <= depthAngle;
        final back = _maxLean <= maxTorsoLean;
        if (deep && back) {
          _goodReps++;
          _set('Tốt lắm! Rep đạt chuẩn', FeedbackLevel.good);
        } else if (!deep) {
          _set('Rep chưa đủ sâu, lần sau hạ thấp hơn', FeedbackLevel.error);
        } else {
          _set('Rep bị đổ người, nhớ giữ lưng thẳng', FeedbackLevel.error);
        }
      }
    }

    return _out(_message, _level, side,
        angles: {'Gối': kneeAngle, 'Lưng': torsoLean}, bad: bad);
  }

  void _set(String m, FeedbackLevel l) {
    _message = m;
    _level = l;
  }

  ExerciseFeedback _out(String m, FeedbackLevel l, List<PoseLandmarkType> side,
          {Map<String, double> angles = const {},
          Set<PoseLandmarkType> bad = const {}}) =>
      ExerciseFeedback(
        message: m,
        level: l,
        reps: _reps,
        goodReps: _goodReps,
        angles: angles,
        badJoints: bad,
        trackedJoints: side.toSet(),
      );
}
