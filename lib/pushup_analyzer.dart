import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'exercise.dart';

class PushUpAnalyzer implements ExerciseAnalyzer {
  // ----- Ngưỡng (chỉnh theo ý huấn luyện viên) -----
  static const double upAngle = 155; // khuỷu tay gần thẳng = ở trên
  static const double startDownAngle = 140; // khuỷu gập dưới mức này = bắt đầu xuống
  static const double depthAngle = 90; // khuỷu <= 90° = xuống đủ sâu
  static const double minBodyLine = 160; // vai-hông-cổ chân phải gần thẳng hàng
  static const double minHorizontal = 50; // thân phải nằm gần ngang mới tính là đang chống đẩy
  static const double minLikelihood = 0.5;

  @override
  String get name => 'CHỐNG ĐẨY';
  @override
  String get unit => 'rep';
  @override
  IconData get icon => Icons.fitness_center;
  @override
  String get setupHint => 'Đặt điện thoại ngang người, cách 1,5–2 mét';
  @override
  int get target => 20;

  final _elbow = Smoother();
  final _body = Smoother();
  bool _isDown = false;
  double _minElbow = 180, _minBody = 180;
  bool _sagInRep = false;
  int _reps = 0, _goodReps = 0;
  String _message = 'Đặt điện thoại ngang người, cách 1,5–2 mét';
  FeedbackLevel _level = FeedbackLevel.info;

  @override
  void reset() {
    _elbow.clear();
    _body.clear();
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
      PoseLandmarkType.leftElbow,
      PoseLandmarkType.leftWrist,
      PoseLandmarkType.leftHip,
      PoseLandmarkType.leftKnee,
      PoseLandmarkType.leftAnkle,
    ], const [
      PoseLandmarkType.rightShoulder,
      PoseLandmarkType.rightElbow,
      PoseLandmarkType.rightWrist,
      PoseLandmarkType.rightHip,
      PoseLandmarkType.rightKnee,
      PoseLandmarkType.rightAnkle,
    ]);
    final pts = side.map((t) => lm[t]).toList();
    if (pts.any((p) => p == null || p.likelihood < minLikelihood)) {
      return _out('Lùi ra xa để camera thấy cả người, từ tay đến chân',
          FeedbackLevel.info, side);
    }
    final shoulder = pts[0]!, elbow = pts[1]!, wrist = pts[2]!;
    final hip = pts[3]!, ankle = pts[5]!;

    // Chưa nằm xuống thì chưa phân tích.
    if (angleFromVertical(ankle, shoulder) < minHorizontal) {
      _elbow.clear();
      _body.clear();
      _isDown = false;
      return _out('Vào tư thế chống đẩy: hai tay thẳng, người thẳng hàng',
          FeedbackLevel.info, side);
    }

    final elbowAngle = _elbow.add(jointAngle(shoulder, elbow, wrist));
    final bodyAngle = _body.add(jointAngle(shoulder, hip, ankle));
    final hipSagging = _hipBelowLine(shoulder, hip, ankle);
    final bad = <PoseLandmarkType>{};

    // Kiểm tra thân thẳng hàng ở mọi thời điểm.
    String? bodyError;
    if (bodyAngle < minBodyLine) {
      bodyError = hipSagging
          ? 'Siết bụng, đừng để hông võng xuống'
          : 'Hạ mông xuống, giữ người thẳng như tấm ván';
      bad.addAll([side[0], side[3], side[5]]);
    }

    if (!_isDown && elbowAngle < startDownAngle) {
      _isDown = true;
      _minElbow = elbowAngle;
      _minBody = bodyAngle;
      _sagInRep = false;
    }

    if (_isDown) {
      _minElbow = min(_minElbow, elbowAngle);
      if (bodyAngle < _minBody) {
        _minBody = bodyAngle;
        _sagInRep = hipSagging;
      }

      if (bodyError != null) {
        _set(bodyError, FeedbackLevel.error);
      } else if (elbowAngle <= depthAngle) {
        _set('Đủ sâu rồi, đẩy lên!', FeedbackLevel.good);
      } else {
        _set('Hạ ngực xuống thêm', FeedbackLevel.info);
      }

      if (elbowAngle > upAngle) {
        _isDown = false;
        _reps++;
        final deep = _minElbow <= depthAngle;
        final straight = _minBody >= minBodyLine;
        if (deep && straight) {
          _goodReps++;
          _set('Tốt lắm! Rep đạt chuẩn', FeedbackLevel.good);
        } else if (!deep) {
          _set('Rep chưa đủ sâu, hạ ngực gần sàn hơn', FeedbackLevel.error);
        } else {
          _set(
              _sagInRep
                  ? 'Rep bị võng hông, nhớ siết bụng'
                  : 'Rep bị nhô mông, giữ người thẳng',
              FeedbackLevel.error);
        }
      }
    } else if (bodyError != null) {
      _set(bodyError, FeedbackLevel.error);
    }

    return _out(_message, _level, side,
        angles: {'Khuỷu': elbowAngle, 'Thân': bodyAngle}, bad: bad);
  }

  /// Hông nằm thấp hơn đường thẳng vai–cổ chân? (trục y hướng xuống)
  static bool _hipBelowLine(
      PoseLandmark shoulder, PoseLandmark hip, PoseLandmark ankle) {
    final dx = ankle.x - shoulder.x;
    if (dx.abs() < 1) return hip.y > (shoulder.y + ankle.y) / 2;
    final lineY = shoulder.y + (ankle.y - shoulder.y) * (hip.x - shoulder.x) / dx;
    return hip.y > lineY;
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
