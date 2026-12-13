import 'dart:math';

import 'package:flutter/material.dart';

/// Vòng tròn tiến độ quanh bộ đếm.
class RingPainter extends CustomPainter {
  final double progress; // 0..1
  final Color color;
  final Color track;
  RingPainter({required this.progress, required this.color, required this.track});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 7;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..color = track;
    canvas.drawCircle(center, radius, trackPaint);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -pi / 2, 2 * pi * progress.clamp(0.0, 1.0), false, arc);
  }

  @override
  bool shouldRepaint(covariant RingPainter old) =>
      old.progress != progress || old.color != color;
}

/// Một mảnh giấy confetti.
class ConfettiParticle {
  final double x; // vị trí ngang ban đầu 0..1
  final double y0; // vị trí dọc ban đầu (âm = phía trên màn hình)
  final double vx; // trôi ngang
  final double vy; // tốc độ rơi
  final double size;
  final double rot;
  final double rotSpeed;
  final Color color;
  const ConfettiParticle(this.x, this.y0, this.vx, this.vy, this.size, this.rot,
      this.rotSpeed, this.color);
}

List<ConfettiParticle> makeConfetti(int n) {
  final r = Random();
  const colors = [
    Color(0xFF2D6BFF),
    Color(0xFF22B573),
    Color(0xFFF5A524),
    Color(0xFFFF4D4D),
    Color(0xFFB06BFF),
    Color(0xFFFFFFFF),
  ];
  return List.generate(
    n,
    (_) => ConfettiParticle(
      r.nextDouble(),
      -0.05 - r.nextDouble() * 0.3,
      (r.nextDouble() - 0.5) * 0.35,
      0.25 + r.nextDouble() * 0.45,
      7 + r.nextDouble() * 9,
      r.nextDouble() * 2 * pi,
      (r.nextDouble() - 0.5) * 12,
      colors[r.nextInt(colors.length)],
    ),
  );
}

/// Mưa confetti khi hoàn thành mục tiêu.
class ConfettiPainter extends CustomPainter {
  final double t; // 0..1
  final List<ConfettiParticle> particles;
  ConfettiPainter(this.t, this.particles);

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = t > 0.75 ? (1 - t) / 0.25 : 1.0;
    final paint = Paint();
    for (final p in particles) {
      final x = (p.x + p.vx * t) * size.width;
      final y = (p.y0 + p.vy * t + 1.1 * t * t) * size.height;
      paint.color = p.color.withOpacity(alpha.clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rot + p.rotSpeed * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant ConfettiPainter old) => old.t != t;
}
