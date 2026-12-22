import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Overlay de solo pintura, transparente a los toques, que reacciona al audio.
class ReactiveMargins extends StatelessWidget {
  const ReactiveMargins({required this.bands, required this.style, super.key});

  final ValueListenable<List<double>> bands;
  final String style;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: CustomPaint(
        painter: _ReactiveMarginPainter(
          bands: bands,
          style: style,
          primary: scheme.primary,
          secondary: scheme.tertiary,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _ReactiveMarginPainter extends CustomPainter {
  _ReactiveMarginPainter({
    required this.bands,
    required this.style,
    required this.primary,
    required this.secondary,
  }) : super(repaint: bands);

  final ValueListenable<List<double>> bands;
  final String style;
  final Color primary;
  final Color secondary;

  double _band(int index) {
    final values = bands.value;
    if (values.isEmpty) return 0;
    return values[index.clamp(0, values.length - 1)].clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    switch (style) {
      case 'bars':
        _paintBars(canvas, size);
      case 'pulse':
        _paintPulse(canvas, size);
      default:
        _paintWaves(canvas, size);
    }
  }

  void _paintWaves(Canvas canvas, Size size) {
    final phase = DateTime.now().millisecondsSinceEpoch / 1000.0;
    for (var row = 0; row < 3; row++) {
      final value = _band(2 + row * 5);
      final amplitude = 6 + value * 30;
      final depth = 10.0 + row * 14;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = (row.isEven ? primary : secondary).withValues(
          alpha: 0.16 + value * 0.5,
        );
      final frequency = 0.02 + row * 0.008;
      final speed = phase * (0.8 + row * 0.3);
      for (var edge = 0; edge < 4; edge++) {
        final path = Path();
        if (edge < 2) {
          final baseY = edge == 0 ? depth : size.height - depth;
          final direction = edge == 0 ? 1.0 : -1.0;
          for (double x = 0; x <= size.width; x += 6) {
            final y =
                baseY +
                math.sin(x * frequency + speed + row) * amplitude * direction;
            if (x == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
        } else {
          final baseX = edge == 2 ? depth : size.width - depth;
          final direction = edge == 2 ? 1.0 : -1.0;
          for (double y = 0; y <= size.height; y += 6) {
            final x =
                baseX +
                math.sin(y * frequency + speed + row) * amplitude * direction;
            if (y == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  void _paintBars(Canvas canvas, Size size) {
    final values = bands.value;
    final count = math.max(1, values.isEmpty ? 20 : values.length);
    final maxLength = 40 + _band(1) * 44;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < count; index++) {
      final value = _band(index);
      final length = 4 + value * maxLength;
      final ratio = index / math.max(1, count - 1);
      paint.color = (ratio < 0.5 ? primary : secondary).withValues(
        alpha: 0.2 + value * 0.7,
      );
      final x = ((index + 0.5) / count) * size.width;
      final y = ((index + 0.5) / count) * size.height;
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x, length)
        ..moveTo(x, size.height)
        ..lineTo(x, size.height - length)
        ..moveTo(0, y)
        ..lineTo(length, y)
        ..moveTo(size.width, y)
        ..lineTo(size.width - length, y);
      canvas.drawPath(path, paint);
    }
  }

  void _paintPulse(Canvas canvas, Size size) {
    final phase = DateTime.now().millisecondsSinceEpoch / 1000.0;
    final beat = (math.sin(phase * 1.6)).abs();
    final values = bands.value;
    final energy = values.isEmpty
        ? 0.0
        : values.reduce((a, b) => a + b) / values.length;
    final strength = (energy * 1.4).clamp(0.0, 1.0);
    for (var ring = 0; ring < 2; ring++) {
      final inset = 6.0 + ring * 8;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring == 0 ? 3 + strength * 10 : 1.5 + strength * 4
        ..color = (ring == 0 ? primary : secondary).withValues(
          alpha: ring == 0 ? 0.28 + beat * 0.5 : 0.18 + (1 - beat) * 0.4,
        )
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          4 + strength * 18 - ring * 3,
        );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inset,
            inset,
            size.width - inset * 2,
            size.height - inset * 2,
          ),
          Radius.circular(22 - ring * 4),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ReactiveMarginPainter oldDelegate) => true;
}
