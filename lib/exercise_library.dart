import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'exercise.dart';
import 'plank_analyzer.dart';
import 'pushup_analyzer.dart';
import 'rep_exercise.dart';
import 'squat_analyzer.dart';

// Viết tắt cho gọn.
const _lSh = PoseLandmarkType.leftShoulder;
const _rSh = PoseLandmarkType.rightShoulder;
const _lEl = PoseLandmarkType.leftElbow;
const _rEl = PoseLandmarkType.rightElbow;
const _lWr = PoseLandmarkType.leftWrist;
const _rWr = PoseLandmarkType.rightWrist;
const _lHip = PoseLandmarkType.leftHip;
const _rHip = PoseLandmarkType.rightHip;
const _lKn = PoseLandmarkType.leftKnee;
const _rKn = PoseLandmarkType.rightKnee;
const _lAn = PoseLandmarkType.leftAnkle;
const _rAn = PoseLandmarkType.rightAnkle;

double _avg(double a, double b) => (a + b) / 2;

/// Danh sách toàn bộ bài tập trong app.
/// Muốn thêm bài mới: thêm một RepExercise(...) vào danh sách này.
List<ExerciseAnalyzer> buildExercises() => [
      PushUpAnalyzer(),
      SquatAnalyzer(),

      // ---- Bước gập gối (lunge): nhìn ngang, thấy cả hai chân ----
      RepExercise(
        name: 'BƯỚC GẬP GỐI',
        icon: Icons.directions_walk,
        setupHint: 'Đứng nghiêng một bên, thấy rõ cả hai chân, cách camera 2–3 mét',
        target: 12,
        label: 'Gối trước',
        both: const [_lSh, _lHip, _lKn, _lAn, _rSh, _rHip, _rKn, _rAn],
        measure: (p) =>
            min(jointAngle(p[1], p[2], p[3]), jointAngle(p[5], p[6], p[7])),
        restAngle: 160,
        peakAngle: 100,
        upMsg: 'Hạ gối trước xuống khoảng 90 độ',
        peakMsg: 'Đẹp! Đẩy người lên',
        shallowMsg: 'Chưa đủ sâu, hạ gối thấp hơn',
        formCheck: (p, a) {
          final lean =
              _avg(angleFromVertical(p[1], p[0]), angleFromVertical(p[5], p[4]));
          if (lean > 30) {
            return const FormIssue('Giữ thân thẳng đứng, đừng đổ người', [0, 1, 4, 5]);
          }
          return null;
        },
      ),

      PlankAnalyzer(),

      // ---- Nhảy dang tay chân (jumping jack): đứng đối diện camera ----
      RepExercise(
        name: 'NHẢY DANG TAY',
        icon: Icons.accessibility_new,
        setupHint: 'Đứng đối diện camera, thấy rõ toàn thân, cách 2–3 mét',
        target: 20,
        label: 'Tay',
        both: const [_lHip, _lSh, _lWr, _rHip, _rSh, _rWr, _lAn, _rAn],
        measure: (p) =>
            _avg(jointAngle(p[0], p[1], p[2]), jointAngle(p[3], p[4], p[5])),
        lowerIsEffort: false,
        restAngle: 40,
        peakAngle: 130,
        leaveMargin: 30,
        smooth: 3,
        upMsg: 'Giơ tay cao qua đầu',
        peakMsg: 'Tốt! Về tư thế đứng',
        shallowMsg: 'Giơ tay cao hơn, lên qua đầu',
        formCheck: (p, a) {
          if (a > 120) {
            final hipW = (p[0].x - p[3].x).abs();
            final ankleW = (p[6].x - p[7].x).abs();
            if (ankleW < hipW * 1.5) {
              return const FormIssue('Dang chân rộng hơn nữa', [6, 7]);
            }
          }
          return null;
        },
      ),

      // ---- Cuốn tạ tay trước (bicep curl): nhìn ngang ----
      RepExercise(
        name: 'CUỐN TAY TRƯỚC',
        icon: Icons.sports_gymnastics,
        setupHint: 'Đứng nghiêng một bên, thấy rõ tay đang cuốn, cách 2 mét',
        target: 12,
        label: 'Khuỷu',
        left: const [_lSh, _lEl, _lWr, _lHip],
        right: const [_rSh, _rEl, _rWr, _rHip],
        measure: (p) => jointAngle(p[0], p[1], p[2]),
        restAngle: 150,
        peakAngle: 60,
        upMsg: 'Cuốn tay lên sát vai',
        peakMsg: 'Siết cơ! Hạ từ từ',
        shallowMsg: 'Cuốn cao hơn, gập hết khuỷu tay',
        formCheck: (p, a) {
          if (angleFromVertical(p[0], p[1]) > 35) {
            return const FormIssue('Giữ khuỷu tay sát thân', [0, 1]);
          }
          if (angleFromVertical(p[3], p[0]) > 20) {
            return const FormIssue('Đừng ngả người để lấy đà', [0, 3]);
          }
          return null;
        },
      ),

      // ---- Đẩy tạ qua đầu (shoulder press): đứng đối diện camera ----
      RepExercise(
        name: 'ĐẨY VAI',
        icon: Icons.vertical_align_top,
        setupHint: 'Đứng đối diện camera, thấy rõ hai tay, cách 2 mét',
        target: 12,
        label: 'Khuỷu',
        both: const [_lSh, _lEl, _lWr, _rSh, _rEl, _rWr],
        measure: (p) =>
            _avg(jointAngle(p[0], p[1], p[2]), jointAngle(p[3], p[4], p[5])),
        lowerIsEffort: false,
        restAngle: 100,
        peakAngle: 160,
        leaveMargin: 25,
        upMsg: 'Đẩy thẳng tay lên cao',
        peakMsg: 'Duỗi thẳng rồi! Hạ về vai',
        shallowMsg: 'Đẩy cao hơn, duỗi thẳng hai tay',
        formCheck: (p, a) {
          final l = jointAngle(p[0], p[1], p[2]);
          final r = jointAngle(p[3], p[4], p[5]);
          if ((l - r).abs() > 40) {
            return const FormIssue('Hai tay đẩy lên đều nhau', [1, 4]);
          }
          return null;
        },
      ),

      // ---- Nâng tạ sang ngang (lateral raise): đứng đối diện camera ----
      RepExercise(
        name: 'NÂNG TAY NGANG',
        icon: Icons.swap_horiz,
        setupHint: 'Đứng đối diện camera, thấy rõ hai tay, cách 2 mét',
        target: 12,
        label: 'Vai',
        both: const [_lHip, _lSh, _lEl, _rHip, _rSh, _rEl, _lWr, _rWr],
        measure: (p) =>
            _avg(jointAngle(p[0], p[1], p[2]), jointAngle(p[3], p[4], p[5])),
        lowerIsEffort: false,
        restAngle: 35,
        peakAngle: 80,
        upMsg: 'Nâng tay sang ngang bằng vai',
        peakMsg: 'Đủ cao rồi, hạ từ từ',
        shallowMsg: 'Nâng cao hơn, ngang vai',
        formCheck: (p, a) {
          if (a > 110) {
            return const FormIssue('Đừng nâng cao quá vai', [1, 4]);
          }
          if (a > 50) {
            final lEl = jointAngle(p[1], p[2], p[6]);
            final rEl = jointAngle(p[4], p[5], p[7]);
            if (min(lEl, rEl) < 130) {
              return const FormIssue('Giữ tay thẳng, đừng gập khuỷu', [2, 5]);
            }
          }
          return null;
        },
      ),

      // ---- Nâng hông (glute bridge): nằm ngửa, nhìn ngang ----
      RepExercise(
        name: 'NÂNG HÔNG',
        icon: Icons.trending_up,
        setupHint: 'Nằm ngửa gập gối, đặt camera nhìn ngang người, cách 2 mét',
        target: 15,
        label: 'Hông',
        left: const [_lSh, _lHip, _lKn, _lAn],
        right: const [_rSh, _rHip, _rKn, _rAn],
        measure: (p) => jointAngle(p[0], p[1], p[2]),
        lowerIsEffort: false,
        restAngle: 140,
        peakAngle: 165,
        leaveMargin: 12,
        upMsg: 'Nâng hông lên, siết mông',
        peakMsg: 'Đẹp! Giữ một nhịp rồi hạ xuống',
        shallowMsg: 'Nâng hông cao hơn, thân thẳng hàng',
      ),

      // ---- Gập bụng (sit-up): nằm ngửa, nhìn ngang ----
      RepExercise(
        name: 'GẬP BỤNG',
        icon: Icons.self_improvement,
        setupHint: 'Nằm ngửa gập gối, đặt camera nhìn ngang người, cách 2 mét',
        target: 15,
        label: 'Thân',
        left: const [_lSh, _lHip, _lKn, _lAn],
        right: const [_rSh, _rHip, _rKn, _rAn],
        measure: (p) => jointAngle(p[0], p[1], p[2]),
        restAngle: 115,
        peakAngle: 85,
        leaveMargin: 15,
        upMsg: 'Gập người lên, siết bụng',
        peakMsg: 'Đủ cao rồi, hạ từ từ',
        shallowMsg: 'Gập người cao hơn',
      ),

      // ---- Nâng cao gối (high knees): nhìn ngang ----
      RepExercise(
        name: 'NÂNG CAO GỐI',
        icon: Icons.directions_run,
        setupHint: 'Đứng nghiêng một bên, thấy rõ hai chân, cách 2–3 mét',
        target: 30,
        label: 'Hông',
        both: const [_lSh, _lHip, _lKn, _rSh, _rHip, _rKn],
        measure: (p) =>
            min(jointAngle(p[0], p[1], p[2]), jointAngle(p[3], p[4], p[5])),
        restAngle: 155,
        peakAngle: 100,
        leaveMargin: 30,
        smooth: 3,
        upMsg: 'Nâng gối cao ngang hông',
        peakMsg: 'Tốt! Đổi chân',
        shallowMsg: 'Nâng gối cao hơn, ngang hông',
        formCheck: (p, a) {
          if (angleFromVertical(p[1], p[0]) > 25) {
            return const FormIssue('Giữ thân thẳng, đừng ngả người', [0, 1]);
          }
          return null;
        },
      ),
    ];
