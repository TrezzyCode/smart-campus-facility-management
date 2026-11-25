import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A small, theme-colored reflection along the upper-left edge of a surface.
/// It paints only on the rim, so content and touch targets remain unchanged.
class DirectionalRimPainter extends CustomPainter {
  const DirectionalRimPainter({
    required this.accent,
    required this.radius,
    this.strength = 1,
  });

  final Color accent;
  final double radius;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    paintRim(canvas, Offset.zero & size, accent, radius, strength);
  }

  static void paintRim(
    Canvas canvas,
    Rect bounds,
    Color accent,
    double radius,
    double strength,
  ) {
    if (bounds.width < 8 || bounds.height < 8 || strength <= 0) return;
    final r = math.min(radius, math.min(bounds.width, bounds.height) / 2);
    final alpha = (0.64 * strength).clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(bounds.left, bounds.top);
    final corner = Path()
      ..moveTo(0.8, r + 0.8)
      ..arcToPoint(Offset(r + 0.8, 0.8), radius: Radius.circular(r));
    canvas.drawPath(
      corner,
      Paint()
        ..color = accent.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15,
    );

    final topLength = math.max(0.0, bounds.width * .47 - r - 1);
    if (topLength > 1) {
      final top = Rect.fromLTWH(r + 0.8, .35, topLength, 1.15);
      canvas.drawRect(
        top,
        Paint()
          ..shader = LinearGradient(
            colors: [
              accent.withValues(alpha: alpha),
              Colors.transparent,
            ],
          ).createShader(top),
      );
    }
    final sideLength = math.max(0.0, bounds.height * .34 - r - 1);
    if (sideLength > 1) {
      final side = Rect.fromLTWH(.35, r + 0.8, 1.15, sideLength);
      canvas.drawRect(
        side,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: alpha),
              Colors.transparent,
            ],
          ).createShader(side),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DirectionalRimPainter old) =>
      old.accent != accent || old.radius != radius || old.strength != strength;
}

/// Makes ordinary Material Cards use the same rim as custom glass surfaces.
class DirectionalCardBorder extends RoundedRectangleBorder {
  const DirectionalCardBorder({
    required this.accent,
    required this.strength,
    super.side,
    super.borderRadius,
  });

  final Color accent;
  final double strength;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    super.paint(canvas, rect, textDirection: textDirection);
    final resolved = borderRadius.resolve(textDirection);
    DirectionalRimPainter.paintRim(
      canvas,
      rect,
      accent,
      resolved.topLeft.x,
      strength,
    );
  }
}
