import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/nc_components.dart';
import '../design/nc_tokens.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.accent,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Optional colour for the card's top stripe.
  final Color? accent;

  @override
  Widget build(BuildContext context) =>
      NcCard(padding: padding, accent: accent, child: child);
}

class MetricTile extends StatelessWidget {
  const MetricTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    this.color = const Color(0xFF31D6C4),
    this.tone = NcTone.neutral,
    this.caption,
    super.key,
  });

  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;

  /// A small line under the value, such as the same speed in MB/s.
  final String? caption;

  /// Colours the value when the reading is good, fair or poor.
  final NcTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      accent: color,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, Color.lerp(color, NcPalette.violet, .45)!],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: .3),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: value,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: tone == NcTone.neutral ? null : tone.color,
                          ),
                        ),
                        TextSpan(
                          text: ' $unit',
                          style: theme.textTheme.labelMedium,
                        ),
                      ],
                    ),
                    maxLines: 1,
                  ),
                ),
                if (caption != null)
                  Text(
                    caption!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// [mbps] in megabytes per second, the unit download managers show.
/// One byte is eight bits, so 80 Mbps is 10 MB/s.
String megabytesPerSecond(double? mbps) {
  if (mbps == null) return '—';
  final value = mbps / 8;
  return '≈ ${value.toStringAsFixed(value >= 100 ? 0 : 1)} MB/s';
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.label,
    required this.positive,
    this.color,
    super.key,
  });

  final String label;
  final bool positive;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? (positive ? const Color(0xFF31D6C4) : const Color(0xFFFF6B6B));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: effectiveColor.withValues(alpha: .35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: effectiveColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              color: effectiveColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class SpeedGauge extends StatelessWidget {
  const SpeedGauge({
    required this.value,
    required this.label,
    required this.progress,
    this.running = false,
    super.key,
  });

  final double? value;
  final String label;
  final double progress;
  final bool running;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      height: 210,
      child: CustomPaint(
        painter: _GaugePainter(
          progress: running ? progress : _displayProgress(value ?? 0),
          background: context.ncLine,
          running: running,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 42),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  running
                      ? '${(progress * 100).round()}%'
                      : (value?.toStringAsFixed(1) ?? '—'),
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: -2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  running ? label : 'Mbps',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                if (!running && value != null)
                  Text(
                    megabytesPerSecond(value),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: context.ncMuted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _displayProgress(double speed) {
    if (speed <= 0) return .02;
    return (math.log(speed + 1) / math.log(1001)).clamp(0.03, 1);
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.progress,
    required this.background,
    required this.running,
  });

  final double progress;
  final Color background;
  final bool running;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height * .67),
      radius: size.width * .38,
    );
    const start = math.pi * .82;
    const sweep = math.pi * 1.36;
    final basePaint = Paint()
      ..color = background
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 18;
    final shader = const LinearGradient(
      colors: [
        NcPalette.teal,
        NcPalette.azure,
        NcPalette.violet,
        NcPalette.magenta,
      ],
    ).createShader(rect);
    final glowPaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 26
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    final activePaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 18;
    canvas.drawArc(rect, start, sweep, false, basePaint);

    // Scale ticks just inside the track.
    final tickPaint = Paint()
      ..color = background
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final center = rect.center;
    final inner = rect.width / 2 - 22;
    for (var i = 0; i <= 10; i++) {
      final angle = start + sweep * i / 10;
      final length = i.isEven ? 8.0 : 4.0;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * inner,
        center + direction * (inner - length),
        tickPaint,
      );
    }

    final value = sweep * progress.clamp(0, 1);
    if (progress > .02) {
      canvas.drawArc(rect, start, value, false, glowPaint);
    }
    canvas.drawArc(rect, start, value, false, activePaint);

    // Bright tip at the current value.
    final tip = start + value;
    final tipCenter =
        center + Offset(math.cos(tip), math.sin(tip)) * (rect.width / 2);
    canvas.drawCircle(
      tipCenter,
      running ? 7 : 6,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.background != background ||
      oldDelegate.running != running;
}
