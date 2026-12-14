import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/channel_planner.dart';
import '../design/nc_tokens.dart';

/// A spectrum picture of one Wi-Fi band: each nearby network is a hump on its
/// channel, as tall as its signal is strong. Your own network is drawn in the
/// accent colour and the suggested channel is marked. Tap a hump to name it.
class ChannelMap extends StatefulWidget {
  const ChannelMap({
    required this.band,
    required this.signals,
    required this.hiddenLabel,
    required this.bestLabel,
    this.bestChannel,
    this.height = 190,
    super.key,
  });

  final String band;
  final List<ChannelSignal> signals;
  final String hiddenLabel;
  final String bestLabel;
  final int? bestChannel;
  final double height;

  @override
  State<ChannelMap> createState() => _ChannelMapState();
}

class _ChannelMapState extends State<ChannelMap> {
  int? _selected;

  static const _colors = [
    NcPalette.violet,
    NcPalette.magenta,
    NcPalette.amber,
    NcPalette.azure,
    NcPalette.coral,
    NcPalette.lime,
  ];

  _Axis get _axis => _Axis.of(widget.band, widget.signals, widget.bestChannel);

  @override
  void didUpdateWidget(ChannelMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.band != widget.band ||
        (_selected ?? 0) >= widget.signals.length) {
      _selected = null;
    }
  }

  void _select(Offset position, Size size) {
    final axis = _axis;
    int? nearest;
    var distance = double.infinity;
    for (var index = 0; index < widget.signals.length; index++) {
      final x = axis.x(widget.signals[index].channel, size.width);
      final gap = (x - position.dx).abs();
      final stronger =
          nearest != null &&
          gap == distance &&
          widget.signals[index].rssi > widget.signals[nearest].rssi;
      if (gap < distance || stronger) {
        nearest = index;
        distance = gap;
      }
    }
    setState(() => _selected = nearest == _selected ? null : nearest);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final animate = !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final selected = _selected == null ? null : widget.signals[_selected!];
    return Semantics(
      label: '${widget.band} · ${widget.signals.length}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: widget.height,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, widget.height);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) => _select(details.localPosition, size),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: animate ? 0 : 1, end: 1),
                    duration: animate ? NcMotion.slow : Duration.zero,
                    curve: NcMotion.curve,
                    builder: (context, grow, _) => CustomPaint(
                      size: size,
                      painter: _ChannelMapPainter(
                        axis: _axis,
                        signals: widget.signals,
                        colors: _colors,
                        accent: NcPalette.teal,
                        best: widget.bestChannel,
                        bestLabel: widget.bestLabel,
                        selected: _selected,
                        grow: grow,
                        line: context.ncLine,
                        text: theme.textTheme.labelSmall!.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          AnimatedSwitcher(
            duration: NcMotion.quick,
            child: selected == null
                ? const SizedBox(height: 22)
                : Padding(
                    key: ValueKey(_selected),
                    padding: const EdgeInsets.only(top: NcSpace.xs),
                    child: Text(
                      '${selected.label?.isNotEmpty == true ? selected.label : widget.hiddenLabel}'
                      ' · ch ${selected.channel} · ${selected.rssi} dBm',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Maps channels to x positions. 2.4 GHz is drawn to scale; on 5 and 6 GHz
/// the channels in use are spaced evenly, because the band is too wide to
/// draw to scale on a phone.
class _Axis {
  _Axis(this.band, this.ticks, this.linear);

  factory _Axis.of(String band, List<ChannelSignal> signals, int? best) {
    if (band == '2.4 GHz') {
      return _Axis(band, const [1, 3, 5, 7, 9, 11, 13], true);
    }
    final channels = <int>{
      ...signals.map((signal) => signal.channel),
      if (best != null) best,
    }.toList()..sort();
    return _Axis(band, channels, false);
  }

  final String band;
  final List<int> ticks;
  final bool linear;

  static const _pad = 18.0;

  double x(int channel, double width) {
    if (linear) {
      final usable = width - _pad * 2;
      return _pad + (channel - 1).clamp(0, 13) / 13 * usable;
    }
    final index = ticks.indexOf(channel);
    if (ticks.length <= 1 || index < 0) return width / 2;
    return _pad + index / (ticks.length - 1) * (width - _pad * 2);
  }

  /// Half the width of a 20 MHz signal on screen.
  double halfWidth(double width) {
    if (linear) return (width - _pad * 2) / 13 * 2.2;
    final slots = math.max(ticks.length - 1, 1);
    return math.min((width - _pad * 2) / slots * 0.48, width / 6);
  }
}

class _ChannelMapPainter extends CustomPainter {
  _ChannelMapPainter({
    required this.axis,
    required this.signals,
    required this.colors,
    required this.accent,
    required this.best,
    required this.bestLabel,
    required this.selected,
    required this.grow,
    required this.line,
    required this.text,
  });

  final _Axis axis;
  final List<ChannelSignal> signals;
  final List<Color> colors;
  final Color accent;
  final int? best;
  final String bestLabel;
  final int? selected;
  final double grow;
  final Color line;
  final TextStyle text;

  static const _labelSpace = 18.0;

  double _strength(int rssi) => ((rssi + 95) / 65).clamp(0.05, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    width = size.width;
    final floor = size.height - _labelSpace;
    final top = 16.0;
    final grid = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var step = 0; step <= 3; step++) {
      final y = top + (floor - top) * step / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final best = this.best;
    if (best != null) {
      final x = axis.x(best, size.width);
      final band = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            NcPalette.good.withValues(alpha: 0.0),
            NcPalette.good.withValues(alpha: 0.22),
          ],
        ).createShader(Rect.fromLTRB(0, top, size.width, floor));
      final half = axis.halfWidth(size.width) * 0.55;
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - half,
          top,
          x + half,
          floor,
          const Radius.circular(6),
        ),
        band,
      );
      _label(canvas, bestLabel, Offset(x, 0), NcPalette.good, bold: true);
    }

    final order = List.generate(signals.length, (index) => index)
      ..sort((a, b) {
        if (signals[a].connected != signals[b].connected) {
          return signals[a].connected ? 1 : -1;
        }
        return signals[a].rssi.compareTo(signals[b].rssi);
      });
    var colorIndex = 0;
    final colorOf = <int, Color>{};
    for (var index = 0; index < signals.length; index++) {
      colorOf[index] = signals[index].connected
          ? accent
          : colors[colorIndex++ % colors.length];
    }
    final half = axis.halfWidth(size.width);
    for (final index in order) {
      final signal = signals[index];
      final color = colorOf[index]!;
      final x = axis.x(signal.channel, size.width);
      final peak = floor - (floor - top) * _strength(signal.rssi) * grow;
      final path = Path()
        ..moveTo(x - half, floor)
        ..cubicTo(x - half * 0.45, floor, x - half * 0.5, peak, x, peak)
        ..cubicTo(x + half * 0.5, peak, x + half * 0.45, floor, x + half, floor)
        ..close();
      final emphasised = signal.connected || index == selected;
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: emphasised ? 0.32 : 0.14),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: emphasised ? 1 : 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = emphasised ? 2.6 : 1.4,
      );
    }

    for (final tick in axis.ticks) {
      _label(
        canvas,
        '$tick',
        Offset(axis.x(tick, size.width), floor + 3),
        text.color ?? line,
      );
    }
  }

  double width = 0;

  void _label(
    Canvas canvas,
    String value,
    Offset anchor,
    Color color, {
    bool bold = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: text.copyWith(
          color: color,
          fontWeight: bold ? FontWeight.w700 : null,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final left = (anchor.dx - painter.width / 2)
        .clamp(0.0, math.max(0.0, width - painter.width))
        .toDouble();
    painter.paint(canvas, Offset(left, anchor.dy));
  }

  @override
  bool shouldRepaint(_ChannelMapPainter old) =>
      old.signals != signals ||
      old.grow != grow ||
      old.selected != selected ||
      old.best != best ||
      old.line != line ||
      old.axis.band != axis.band;
}
