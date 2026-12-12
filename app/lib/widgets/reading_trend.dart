import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class ReadingTrend extends StatelessWidget {
  const ReadingTrend({
    required this.values,
    required this.label,
    this.height = 34,
    super.key,
  });

  final List<double?> values;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final measured = values.whereType<double>().toList();
    if (measured.isEmpty) return const SizedBox.shrink();
    final low = measured.reduce(math.min);
    final high = measured.reduce(math.max);
    return Semantics(
      label: label,
      value: '${low.toStringAsFixed(1)} – ${high.toStringAsFixed(1)}',
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _TrendPainter(
            values,
            low,
            high,
            Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.values, this.low, this.high, this.color);

  final List<double?> values;
  final double low;
  final double high;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    Offset? previous;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) {
        previous = null;
        continue;
      }
      final ratio = high == low ? .5 : (value - low) / (high - low);
      final point = Offset(
        values.length == 1
            ? size.width / 2
            : 2 + (size.width - 4) * i / (values.length - 1),
        2 + (size.height - 4) * (1 - ratio),
      );
      if (previous == null) {
        canvas.drawCircle(point, 1.5, line);
      } else {
        canvas.drawLine(previous, point, line);
      }
      previous = point;
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.low != low ||
      oldDelegate.high != high ||
      oldDelegate.color != color;
}
