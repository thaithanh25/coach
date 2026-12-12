import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

/// Vẽ khung người kiểu "Coach Tips": chấm trắng viền tối nối bằng nét đứt.
class PosePainter extends CustomPainter {
  final Pose pose;
  final Size imageSize;
  final InputImageRotation rotation;
  final CameraLensDirection lens;
  final Set<PoseLandmarkType> trackedJoints;
  final Set<PoseLandmarkType> badJoints;

  PosePainter({
    required this.pose,
    required this.imageSize,
    required this.rotation,
    required this.lens,
    required this.trackedJoints,
    required this.badJoints,
  });

  static const _bad = Color(0xFFFF4D4D);

  static const _bones = [
    [PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder],
    [PoseLandmarkType.leftHip, PoseLandmarkType.rightHip],
    [PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow],
    [PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist],
    [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow],
    [PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist],
    [PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip],
    [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip],
    [PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee],
    [PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle],
    [PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee],
    [PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final lm = pose.landmarks;

    Offset? pos(PoseLandmarkType t) {
      final p = lm[t];
      if (p == null || p.likelihood < 0.5) return null;
      return Offset(_tx(p.x, size), _ty(p.y, size));
    }

    // 1. Khung người mờ cho các phần không phân tích.
    final faint = Paint()
      ..color = Colors.white.withOpacity(0.25)
      ..strokeWidth = 2;
    for (final b in _bones) {
      if (trackedJoints.contains(b[0]) && trackedJoints.contains(b[1])) continue;
      final a = pos(b[0]), c = pos(b[1]);
      if (a != null && c != null) canvas.drawLine(a, c, faint);
    }

    // 2. Nét đứt cho bên cơ thể đang phân tích.
    for (final b in _bones) {
      if (!trackedJoints.contains(b[0]) || !trackedJoints.contains(b[1])) continue;
      final a = pos(b[0]), c = pos(b[1]);
      if (a == null || c == null) continue;
      final isBad = badJoints.contains(b[0]) && badJoints.contains(b[1]);
      _dashedLine(canvas, a, c, isBad ? _bad : Colors.white);
    }

    // 3. Chấm tròn tại các khớp.
    final ring = Paint()..color = const Color(0xFF1B2333);
    final fill = Paint();
    for (final t in trackedJoints) {
      final p = pos(t);
      if (p == null) continue;
      fill.color = badJoints.contains(t) ? _bad : Colors.white;
      canvas.drawCircle(p, 9, ring);
      canvas.drawCircle(p, 6.5, fill);
    }
  }

  void _dashedLine(Canvas canvas, Offset a, Offset b, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    const dash = 9.0, gap = 7.0;
    final total = (b - a).distance;
    if (total == 0) return;
    final dir = (b - a) / total;
    for (double d = 0; d < total; d += dash + gap) {
      final end = d + dash > total ? total : d + dash;
      canvas.drawLine(a + dir * d, a + dir * end, paint);
    }
  }

  // Đổi tọa độ ảnh camera sang tọa độ màn hình (theo ví dụ chính thức của ML Kit).
  double _tx(double x, Size canvas) {
    switch (rotation) {
      case InputImageRotation.rotation90deg:
        return x * canvas.width /
            (Platform.isIOS ? imageSize.width : imageSize.height);
      case InputImageRotation.rotation270deg:
        return canvas.width -
            x * canvas.width /
                (Platform.isIOS ? imageSize.width : imageSize.height);
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        return lens == CameraLensDirection.back
            ? x * canvas.width / imageSize.width
            : canvas.width - x * canvas.width / imageSize.width;
    }
  }

  double _ty(double y, Size canvas) {
    switch (rotation) {
      case InputImageRotation.rotation90deg:
      case InputImageRotation.rotation270deg:
        return y * canvas.height /
            (Platform.isIOS ? imageSize.height : imageSize.width);
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        return y * canvas.height / imageSize.height;
    }
  }

  @override
  bool shouldRepaint(covariant PosePainter old) => true;
}
