import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

/// Mức độ lời nhắc: tốt, đang tập, hoặc sai.
enum FeedbackLevel { good, info, error }

class ExerciseFeedback {
  final String message;
  final FeedbackLevel level;
  final int reps;
  final int goodReps;

  /// Các góc đang đo, ví dụ {'Gối': 92, 'Lưng': 30}.
  final Map<String, double> angles;

  /// Các khớp đang sai, để tô đỏ trên khung người.
  final Set<PoseLandmarkType> badJoints;

  /// Các khớp của bên cơ thể đang được phân tích (vẽ đậm hơn).
  final Set<PoseLandmarkType> trackedJoints;

  const ExerciseFeedback({
    required this.message,
    required this.level,
    required this.reps,
    required this.goodReps,
    this.angles = const {},
    this.badJoints = const {},
    this.trackedJoints = const {},
  });
}

/// Mỗi bài tập là một lớp kế thừa từ đây.
abstract class ExerciseAnalyzer {
  String get name;
  String get unit; // 'rep' hoặc 'giây'
  IconData get icon;
  String get setupHint;
  int get target;
  ExerciseFeedback analyze(Pose pose);
  void reset();
}

// ----------------- Hàm dùng chung -----------------

/// Góc tại điểm b (độ), tạo bởi a-b-c.
double jointAngle(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
  final r = atan2(c.y - b.y, c.x - b.x) - atan2(a.y - b.y, a.x - b.x);
  var deg = (r * 180 / pi).abs();
  if (deg > 180) deg = 360 - deg;
  return deg;
}

/// Góc giữa đoạn from→to và trục thẳng đứng (0° = thẳng đứng, 90° = nằm ngang).
double angleFromVertical(PoseLandmark from, PoseLandmark to) {
  final dx = (to.x - from.x).abs();
  final dy = (from.y - to.y).abs();
  return atan2(dx, dy) * 180 / pi;
}

/// Chọn bên trái hoặc phải mà camera nhìn rõ hơn.
List<PoseLandmarkType> pickVisibleSide(
  Map<PoseLandmarkType, PoseLandmark> lm,
  List<PoseLandmarkType> left,
  List<PoseLandmarkType> right,
) {
  double score(List<PoseLandmarkType> s) =>
      s.fold(0.0, (sum, t) => sum + (lm[t]?.likelihood ?? 0));
  return score(left) >= score(right) ? left : right;
}

/// Lấy trung bình vài khung hình gần nhất để số liệu không bị rung.
class Smoother {
  final int size;
  final List<double> _values = [];
  Smoother([this.size = 5]);

  double add(double v) {
    _values.add(v);
    if (_values.length > size) _values.removeAt(0);
    return _values.reduce((a, b) => a + b) / _values.length;
  }

  void clear() => _values.clear();
}
