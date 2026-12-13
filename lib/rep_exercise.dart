import 'package:flutter/widgets.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'exercise.dart';

/// Một lỗi tư thế: lời nhắc + chỉ số các khớp bị sai (trong danh sách khớp của bài).
class FormIssue {
  final String message;
  final List<int> badIndexes;
  const FormIssue(this.message, [this.badIndexes = const []]);
}

/// Tính góc chính của bài từ danh sách khớp.
typedef AngleFn = double Function(List<PoseLandmark> p);

/// Kiểm tra lỗi tư thế. Trả về null nếu đúng.
typedef FormCheck = FormIssue? Function(List<PoseLandmark> p, double angle);

/// Khung bài tập dùng chung cho mọi bài đếm rep.
///
/// Cách hoạt động: đo một góc chính; góc rời khỏi vị trí nghỉ (restAngle)
/// rồi chạm vị trí đỉnh (peakAngle) rồi quay về nghỉ = 1 rep.
/// [lowerIsEffort] = true nếu góc NHỎ lại khi gắng sức (squat, cuốn tay...),
/// false nếu góc LỚN lên khi gắng sức (đẩy vai, nâng tay ngang...).
class RepExercise implements ExerciseAnalyzer {
  @override
  final String name;
  @override
  final IconData icon;
  @override
  final String setupHint;
  @override
  final int target;
  @override
  String get unit => 'rep';

  final String label;
  final AngleFn measure;
  final double restAngle;
  final double peakAngle;
  final bool lowerIsEffort;
  final double leaveMargin;
  final int smooth;

  /// Dùng [both] khi cần cả hai bên cơ thể; dùng [left]+[right] để tự chọn bên rõ hơn.
  final List<PoseLandmarkType>? both;
  final List<PoseLandmarkType>? left;
  final List<PoseLandmarkType>? right;

  final FormCheck? formCheck;
  final AngleFn? secondary;
  final String? secondaryLabel;

  final String upMsg;
  final String peakMsg;
  final String shallowMsg;
  final String goodMsg;

  RepExercise({
    required this.name,
    required this.icon,
    required this.setupHint,
    required this.target,
    required this.label,
    required this.measure,
    required this.restAngle,
    required this.peakAngle,
    this.lowerIsEffort = true,
    this.leaveMargin = 20,
    this.smooth = 5,
    this.both,
    this.left,
    this.right,
    this.formCheck,
    this.secondary,
    this.secondaryLabel,
    this.upMsg = 'Tiếp tục, đi hết biên độ',
    this.peakMsg = 'Đủ rồi, quay về!',
    this.shallowMsg = 'Chưa đủ biên độ, lần sau đi xa hơn',
    this.goodMsg = 'Tốt lắm! Rep đạt chuẩn',
  }) : assert(both != null || (left != null && right != null));

  late final Smoother _smooth = Smoother(smooth);
  bool _inRep = false;
  bool _peak = false;
  String? _issueInRep;
  int _reps = 0;
  int _goodReps = 0;
  late String _message = setupHint;
  FeedbackLevel _level = FeedbackLevel.info;

  /// "Mức gắng sức": luôn tăng khi bạn gắng sức, bất kể góc tăng hay giảm.
  double _effort(double a) => lowerIsEffort ? -a : a;

  @override
  void reset() {
    _smooth.clear();
    _inRep = false;
    _peak = false;
    _issueInRep = null;
    _reps = 0;
    _goodReps = 0;
    _message = setupHint;
    _level = FeedbackLevel.info;
  }

  @override
  ExerciseFeedback analyze(Pose pose) {
    final lm = pose.landmarks;
    final types = both ?? pickVisibleSide(lm, left!, right!);

    final pts = <PoseLandmark>[];
    for (final t in types) {
      final p = lm[t];
      if (p == null || p.likelihood < 0.5) {
        return _out('Lùi ra xa để camera thấy rõ cả người', FeedbackLevel.info,
            types);
      }
      pts.add(p);
    }

    final angle = _smooth.add(measure(pts));
    final e = _effort(angle);
    final restE = _effort(restAngle);
    final peakE = _effort(peakAngle);
    final bad = <PoseLandmarkType>{};

    if (!_inRep && e >= restE + leaveMargin) {
      _inRep = true;
      _peak = false;
      _issueInRep = null;
    }

    if (_inRep) {
      if (e >= peakE) _peak = true;

      final issue = formCheck?.call(pts, angle);
      if (issue != null) {
        _issueInRep = issue.message;
        for (final i in issue.badIndexes) {
          bad.add(types[i]);
        }
        _set(issue.message, FeedbackLevel.error);
      } else if (_peak) {
        _set(peakMsg, FeedbackLevel.good);
      } else {
        _set(upMsg, FeedbackLevel.info);
      }

      // Đã quay về vị trí nghỉ => kết thúc 1 rep.
      if (e <= restE) {
        _inRep = false;
        _reps++;
        if (_peak && _issueInRep == null) {
          _goodReps++;
          _set(goodMsg, FeedbackLevel.good);
        } else if (!_peak) {
          _set(shallowMsg, FeedbackLevel.error);
        } else {
          _set('Rep chưa chuẩn. $_issueInRep', FeedbackLevel.error);
        }
      }
    }

    final angles = <String, double>{label: angle};
    final sec = secondary;
    if (sec != null) angles[secondaryLabel ?? 'Phụ'] = sec(pts);

    return _out(_message, _level, types, angles: angles, bad: bad);
  }

  void _set(String m, FeedbackLevel l) {
    _message = m;
    _level = l;
  }

  ExerciseFeedback _out(String m, FeedbackLevel l, List<PoseLandmarkType> types,
          {Map<String, double> angles = const {},
          Set<PoseLandmarkType> bad = const {}}) =>
      ExerciseFeedback(
        message: m,
        level: l,
        reps: _reps,
        goodReps: _goodReps,
        angles: angles,
        badJoints: bad,
        trackedJoints: types.toSet(),
      );
}
