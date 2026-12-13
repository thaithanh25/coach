import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'exercise.dart';

/// Plank: tính số GIÂY giữ đúng tư thế (không đếm rep).
class PlankAnalyzer implements ExerciseAnalyzer {
  static const double minBodyLine = 160; // vai-hông-cổ chân phải gần thẳng hàng
  static const double minHorizontal = 50; // thân phải nằm gần ngang

  @override
  String get name => 'PLANK';
  @override
  String get unit => 'giây';
  @override
  IconData get icon => Icons.timer;
  @override
  String get setupHint => 'Đặt điện thoại ngang người, cách 1,5–2 mét';
  @override
  int get target => 45;

  final _body = Smoother();
  double _held = 0;
  DateTime? _last;
  String _message = 'Đặt điện thoại ngang người, cách 1,5–2 mét';
  FeedbackLevel _level = FeedbackLevel.info;

  @override
  void reset() {
    _body.clear();
    _held = 0;
    _last = null;
    _message = setupHint;
    _level = FeedbackLevel.info;
  }

  @override
  ExerciseFeedback analyze(Pose pose) {
    final lm = pose.landmarks;
    final side = pickVisibleSide(lm, const [
      PoseLandmarkType.leftShoulder,
      PoseLandmarkType.leftHip,
      PoseLandmarkType.leftAnkle,
    ], const [
      PoseLandmarkType.rightShoulder,
      PoseLandmarkType.rightHip,
      PoseLandmarkType.rightAnkle,
    ]);
    final pts = side.map((t) => lm[t]).toList();
    if (pts.any((p) => p == null || p.likelihood < 0.5)) {
      _last = null;
      return _out('Lùi ra xa để camera thấy cả người', FeedbackLevel.info, side);
    }
    final shoulder = pts[0]!, hip = pts[1]!, ankle = pts[2]!;

    if (angleFromVertical(ankle, shoulder) < minHorizontal) {
      _last = null;
      _body.clear();
      return _out('Vào tư thế plank: chống tay, người thẳng như tấm ván',
          FeedbackLevel.info, side);
    }

    final bodyAngle = _body.add(jointAngle(shoulder, hip, ankle));
    final now = DateTime.now();
    final dt = _last == null
        ? 0.0
        : min(now.difference(_last!).inMilliseconds / 1000.0, 0.5);
    _last = now;

    final bad = <PoseLandmarkType>{};
    if (bodyAngle >= minBodyLine) {
      _held += dt;
      final sec = _held.floor();
      final milestone = (sec ~/ 10) * 10;
      if (milestone >= 10 && sec - milestone < 3) {
        _message = 'Đã $milestone giây, cố lên!';
      } else {
        _message = 'Giữ vững, thân thẳng rất tốt!';
      }
      _level = FeedbackLevel.good;
    } else {
      final sag = _hipBelowLine(shoulder, hip, ankle);
      _message = sag
          ? 'Siết bụng, đừng để hông võng xuống'
          : 'Hạ mông xuống, giữ người thẳng như tấm ván';
      _level = FeedbackLevel.error;
      bad.addAll(side);
    }

    return _out(_message, _level, side,
        angles: {'Thân': bodyAngle}, bad: bad);
  }

  static bool _hipBelowLine(
      PoseLandmark shoulder, PoseLandmark hip, PoseLandmark ankle) {
    final dx = ankle.x - shoulder.x;
    if (dx.abs() < 1) return hip.y > (shoulder.y + ankle.y) / 2;
    final lineY = shoulder.y + (ankle.y - shoulder.y) * (hip.x - shoulder.x) / dx;
    return hip.y > lineY;
  }

  ExerciseFeedback _out(String m, FeedbackLevel l, List<PoseLandmarkType> side,
          {Map<String, double> angles = const {},
          Set<PoseLandmarkType> bad = const {}}) =>
      ExerciseFeedback(
        message: m,
        level: l,
        reps: _held.floor(),
        goodReps: _held.floor(),
        angles: angles,
        badJoints: bad,
        trackedJoints: side.toSet(),
      );
}
