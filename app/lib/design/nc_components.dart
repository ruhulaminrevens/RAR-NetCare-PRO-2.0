import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'nc_tokens.dart';

/// Shrinks slightly while pressed and gives a light haptic tick, so tappable
/// surfaces feel physical.
class NcPressable extends StatefulWidget {
  const NcPressable({required this.child, this.onTap, super.key});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<NcPressable> createState() => _NcPressableState();
}

class _NcPressableState extends State<NcPressable> {
  bool _down = false;

  void _set(bool value) {
    if (widget.onTap == null || _down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap!();
      },
      child: AnimatedScale(
        scale: _down ? .975 : 1,
        duration: NcMotion.quick,
        curve: NcMotion.curve,
        child: widget.child,
      ),
    );
  }
}

/// The standard NetCare surface: rounded and outlined. [accent] only shows
/// when [highlight] is set, as a soft glow on the one card that matters most.
class NcCard extends StatelessWidget {
  const NcCard({
    required this.child,
    this.padding = const EdgeInsets.all(NcSpace.card),
    this.accent,
    this.onTap,
    this.highlight = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? accent;
  final VoidCallback? onTap;

  /// Adds a soft accent glow, for the one card on a page that matters most.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final dark = context.ncDark;
    final glow = highlight && accent != null;
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(NcRadius.lg),
      side: BorderSide(
        color: glow
            ? accent!.withValues(alpha: dark ? .55 : .45)
            : context.ncLine,
      ),
    );
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(NcRadius.lg),
        boxShadow: [
          if (glow)
            BoxShadow(
              color: accent!.withValues(alpha: dark ? .22 : .18),
              blurRadius: 28,
              spreadRadius: -6,
              offset: const Offset(0, 10),
            )
          else if (!dark)
            const BoxShadow(
              color: Color(0x0D0B2840),
              blurRadius: 14,
              offset: Offset(0, 3),
            ),
        ],
      ),
      child: Material(
        color: context.ncSurface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
    return NcPressable(onTap: onTap, child: card);
  }
}

/// A rounded square holding an icon on an accent gradient.
class NcIconBadge extends StatelessWidget {
  const NcIconBadge({
    required this.icon,
    required this.accent,
    this.size = NcIconSize.card,
    super.key,
  });

  final IconData icon;
  final NcAccent accent;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: accent.gradient,
      borderRadius: BorderRadius.circular(size * .32),
      boxShadow: [
        BoxShadow(
          color: accent.color.withValues(alpha: .35),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Icon(icon, color: Colors.white, size: size * .52),
  );
}

/// Page title with an accent badge.
class NcPageHeader extends StatelessWidget {
  const NcPageHeader({
    required this.title,
    required this.icon,
    required this.accent,
    this.subtitle,
    this.trailing,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final NcAccent accent;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      NcIconBadge(icon: icon, accent: accent, size: NcIconSize.page),
      const SizedBox(width: NcSpace.md),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: accent.gradient.createShader,
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: context.ncMuted),
              ),
          ],
        ),
      ),
      ?trailing,
    ],
  );
}

/// Small heading above a group of cards.
class NcSectionLabel extends StatelessWidget {
  const NcSectionLabel(this.text, {this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, NcSpace.xl, 2, NcSpace.sm),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: context.ncMuted, letterSpacing: 1.3),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A dot that pulses while [active] is true.
class NcPulseDot extends StatefulWidget {
  const NcPulseDot({
    required this.color,
    this.active = false,
    this.size = 9,
    super.key,
  });

  final Color color;
  final bool active;
  final double size;

  @override
  State<NcPulseDot> createState() => _NcPulseDotState();
}

class _NcPulseDotState extends State<NcPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool _shouldRun = false;

  void _sync() {
    final run =
        widget.active &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (run == _shouldRun) return;
    _shouldRun = run;
    if (run) {
      _controller.repeat();
    } else {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(NcPulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return SizedBox(
      width: size * 2.4,
      height: size * 2.4,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Stack(
          alignment: Alignment.center,
          children: [
            if (_shouldRun)
              Container(
                width: size * (1 + _controller.value * 1.4),
                height: size * (1 + _controller.value * 1.4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(
                    alpha: .45 * (1 - _controller.value),
                  ),
                ),
              ),
            child!,
          ],
        ),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

/// A compact line chart for recent readings. Null values leave gaps.
class NcSparkline extends StatelessWidget {
  const NcSparkline({
    required this.values,
    required this.color,
    this.height = 32,
    this.width,
    this.invert = false,
    super.key,
  });

  final List<double?> values;
  final Color color;
  final double height;
  final double? width;

  /// Draw larger values lower, for latency where down is better.
  final bool invert;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: CustomPaint(painter: _SparklinePainter(values, color, invert)),
  );
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values, this.color, this.invert);

  final List<double?> values;
  final Color color;
  final bool invert;

  @override
  void paint(Canvas canvas, Size size) {
    final readings = values.whereType<double>().toList();
    if (readings.isEmpty || values.length < 2) {
      final paint = Paint()
        ..color = color.withValues(alpha: .3)
        ..strokeWidth = 1.5;
      final y = size.height / 2;
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, y), Offset(x + 3, y), paint);
      }
      return;
    }
    final low = readings.reduce(math.min);
    final high = readings.reduce(math.max);
    final span = (high - low).abs() < 1e-6 ? 1.0 : high - low;
    final step = size.width / (values.length - 1);
    Offset? point(int index) {
      final value = values[index];
      if (value == null) return null;
      var ratio = (value - low) / span;
      if (!invert) ratio = 1 - ratio;
      return Offset(index * step, 2 + ratio * (size.height - 4));
    }

    final line = Path();
    final fill = Path();
    var open = false;
    Offset? first;
    Offset? last;
    for (var index = 0; index < values.length; index++) {
      final p = point(index);
      if (p == null) {
        open = false;
        continue;
      }
      if (!open) {
        line.moveTo(p.dx, p.dy);
        open = true;
      } else {
        line.lineTo(p.dx, p.dy);
      }
      first ??= p;
      last = p;
    }
    if (first != null && last != null) {
      fill
        ..addPath(line, Offset.zero)
        ..lineTo(last.dx, size.height)
        ..lineTo(first.dx, size.height)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: .28), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    if (last != null) {
      canvas.drawCircle(last, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) =>
      old.values != values || old.color != color || old.invert != invert;
}

/// Label over a large value, with an optional caption, coloured by [tone].
class NcStat extends StatelessWidget {
  const NcStat({
    required this.label,
    required this.value,
    this.unit,
    this.caption,
    this.tone = NcTone.neutral,
    this.icon,
    super.key,
  });

  final String label;
  final String value;
  final String? unit;
  final String? caption;
  final NcTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueColor = tone == NcTone.neutral
        ? theme.colorScheme.onSurface
        : tone.color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: context.ncMuted),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.ncMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: NcMotion.medium,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, .25),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: Text.rich(
            key: ValueKey('$value$unit'),
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: valueColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
              ],
            ),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (caption != null)
          Text(
            caption!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: context.ncMuted),
          ),
      ],
    );
  }
}

/// Lays out [children] in a grid that keeps each cell at least [minWidth].
class NcGrid extends StatelessWidget {
  const NcGrid({
    required this.children,
    this.minWidth = 150,
    this.spacing = NcSpace.md,
    this.maxColumns,
    this.itemHeight,
    super.key,
  });

  final List<Widget> children;
  final double minWidth;
  final double spacing;

  /// The most items to place side by side, whatever the width.
  final int? maxColumns;

  /// When set, every item gets exactly this height, so tiles in every row
  /// are the same size whatever their text.
  final double? itemHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Never more columns than items or [maxColumns], so a short row
      // spreads across the card instead of leaving a gap on the right.
      final columns = math.max(
        1,
        math.min(
          math.min(children.length, maxColumns ?? children.length),
          ((constraints.maxWidth + spacing) / (minWidth + spacing)).floor(),
        ),
      );
      final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing + 4,
        children: [
          for (final child in children)
            SizedBox(width: width, height: itemHeight, child: child),
        ],
      );
    },
  );
}

/// Four signal bars filled to [level] (0 to 4).
class NcSignalBars extends StatelessWidget {
  const NcSignalBars({
    required this.level,
    required this.color,
    this.height = 22,
    super.key,
  });

  final int level;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var bar = 0; bar < 4; bar++)
          AnimatedContainer(
            duration: NcMotion.medium,
            margin: const EdgeInsets.only(right: 3),
            width: height / 4,
            height: height * (bar + 1) / 4,
            decoration: BoxDecoration(
              color: bar < level ? color : context.ncLine,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    ),
  );
}

/// A small coloured label.
class NcTag extends StatelessWidget {
  const NcTag(this.text, {required this.color, super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: const BorderRadius.all(NcRadius.pill),
      border: Border.all(color: color.withValues(alpha: .4)),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: color,
        fontWeight: FontWeight.w800,
        letterSpacing: .4,
      ),
    ),
  );
}

/// One stop on the path from the internet to this device.
class NcPathNode {
  const NcPathNode({
    required this.icon,
    required this.title,
    this.detail,
    this.metric,
    this.tone = NcTone.neutral,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final String? metric;
  final NcTone tone;
  final VoidCallback? onTap;
}

/// Shows the path from the provider to this device as linked nodes. The
/// links animate while [live] is true.
class NcPathStrip extends StatefulWidget {
  const NcPathStrip({required this.nodes, this.live = false, super.key});

  final List<NcPathNode> nodes;
  final bool live;

  @override
  State<NcPathStrip> createState() => _NcPathStripState();
}

class _NcPathStripState extends State<NcPathStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  void _sync() {
    final run =
        widget.live && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (run && !_flow.isAnimating) _flow.repeat();
    if (!run && _flow.isAnimating) _flow.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(NcPathStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var index = 0; index < widget.nodes.length; index++) {
      if (index > 0) {
        children.add(
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 54),
              child: AnimatedBuilder(
                animation: _flow,
                builder: (context, _) => CustomPaint(
                  size: const Size.fromHeight(4),
                  painter: _LinkPainter(_flow.value, context.ncLine),
                ),
              ),
            ),
          ),
        );
      }
      children.add(Expanded(flex: 5, child: _node(widget.nodes[index])));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: children,
    );
  }

  Widget _node(NcPathNode node) {
    final theme = Theme.of(context);
    return NcPressable(
      onTap: node.onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: NcGradients.aurora,
              boxShadow: [
                BoxShadow(
                  color: NcPalette.azure.withValues(alpha: .3),
                  blurRadius: 14,
                ),
              ],
            ),
            child: Icon(node.icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 8),
          Text(
            node.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge,
          ),
          Text(
            node.detail ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: context.ncMuted),
          ),
          Text(
            node.metric ?? ' ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: node.tone == NcTone.neutral
                  ? context.ncMuted
                  : node.tone.color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkPainter extends CustomPainter {
  _LinkPainter(this.phase, this.track);

  final double phase;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = track
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    const dash = 7.0;
    const gap = 9.0;
    final paint = Paint()
      ..shader = NcGradients.aurora.createShader(Offset.zero & size)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (
      var x = -gap - dash + phase * (dash + gap);
      x < size.width;
      x += dash + gap
    ) {
      final start = math.max(0.0, x);
      final end = math.min(size.width, x + dash);
      if (end > start) canvas.drawLine(Offset(start, y), Offset(end, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LinkPainter old) =>
      old.phase != phase || old.track != track;
}

/// Soft colour washes behind a page.
class NcBackdrop extends StatelessWidget {
  const NcBackdrop({required this.child, required this.accent, super.key});

  final Widget child;
  final NcAccent accent;

  @override
  Widget build(BuildContext context) {
    final strength = context.ncDark ? .16 : .10;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-1, -1.1),
                  radius: 1.1,
                  colors: [
                    accent.color.withValues(alpha: strength),
                    accent.color.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(1.2, -.2),
                  radius: .9,
                  colors: [
                    accent.partner.withValues(alpha: strength * .8),
                    accent.partner.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// One destination in [NcNavBar].
class NcNavItem {
  const NcNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.accent,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final NcAccent accent;
}

/// Floating navigation: a bar at the bottom of narrow windows, or a rail at
/// the side of wide ones. The selected item gets its section's gradient.
class NcNavBar extends StatelessWidget {
  const NcNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.vertical = false,
    super.key,
  });

  final List<NcNavItem> items;

  /// The selected item, or -1 when a page outside the bar is showing.
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final dark = context.ncDark;
    if (vertical) {
      return Container(
        width: 92,
        margin: const EdgeInsets.fromLTRB(12, 4, 0, 16),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: dark ? NcPalette.nightSurface : Colors.white,
          borderRadius: const BorderRadius.all(NcRadius.lg),
          border: Border.all(color: context.ncLine),
        ),
        child: Column(
          children: [
            for (var index = 0; index < items.length; index++)
              SizedBox(height: 76, child: _item(context, index)),
          ],
        ),
      );
    }
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: (dark ? NcPalette.nightRaised : Colors.white).withValues(
            alpha: .96,
          ),
          borderRadius: const BorderRadius.all(NcRadius.pill),
          border: Border.all(color: context.ncLine),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .45 : .12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var index = 0; index < items.length; index++)
              Expanded(child: _item(context, index)),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int index) {
    final item = items[index];
    final selected = index == selectedIndex;
    final theme = Theme.of(context);
    return Semantics(
      key: ValueKey('nc-nav-$index'),
      selected: selected,
      button: true,
      label: item.label,
      child: NcPressable(
        onTap: () => onSelected(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: NcMotion.medium,
              curve: NcMotion.curve,
              width: selected ? 52 : 36,
              height: 30,
              decoration: BoxDecoration(
                gradient: selected ? item.accent.gradient : null,
                borderRadius: const BorderRadius.all(NcRadius.pill),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: item.accent.color.withValues(alpha: .4),
                          blurRadius: 12,
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                selected ? item.selectedIcon : item.icon,
                size: 20,
                color: selected ? Colors.white : context.ncMuted,
              ),
            ),
            const SizedBox(height: 4),
            ExcludeSemantics(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: selected ? item.accent.color : context.ncMuted,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon sizes for the three places an icon badge sits.
abstract final class NcIconSize {
  /// Beside a page title.
  static const page = 44.0;

  /// Beside a card title.
  static const card = 36.0;

  /// Beside a row inside a card.
  static const row = 32.0;
}

/// The one way a card is titled: badge, title, optional line under it and an
/// optional action on the right. Every titled card uses it, so titles line up
/// and share one size across the app.
class NcCardHeader extends StatelessWidget {
  const NcCardHeader({
    required this.title,
    this.icon,
    this.accent = NcAccent.home,
    this.subtitle,
    this.trailing,
    super.key,
  });

  final String title;
  final IconData? icon;
  final NcAccent accent;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          NcIconBadge(icon: icon!, accent: accent),
          const SizedBox(width: NcSpace.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.ncMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: NcSpace.sm), trailing!],
      ],
    );
  }
}

/// The one metric tile: icon and label, the value in its tone, and a slot
/// under it for a unit line or a sparkline. Every tile keeps the same height,
/// so a row of them lines up whatever each one shows.
class NcMetricTile extends StatelessWidget {
  const NcMetricTile({
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    this.tone = NcTone.neutral,
    this.caption,
    this.trend,
    this.onTap,
    super.key,
  });

  /// Height of every tile, so rows line up.
  static const height = 104.0;

  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final NcTone tone;

  /// A short line under the value, such as the same speed in MB/s.
  final String? caption;

  /// Recent readings, drawn as a sparkline in place of [caption].
  final List<double?>? trend;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = this.trend;
    final hasTrend = trend != null && trend.whereType<double>().length > 1;
    final accent = tone == NcTone.neutral ? context.ncMuted : tone.color;
    return NcPressable(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(
          NcSpace.md,
          NcSpace.md,
          NcSpace.md,
          NcSpace.sm,
        ),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(NcRadius.md),
          color: tone == NcTone.neutral
              ? context.ncRaised
              : tone.color.withValues(alpha: context.ncDark ? .08 : .06),
          border: Border.all(
            color: tone == NcTone.neutral
                ? context.ncLine
                : tone.color.withValues(alpha: .3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: value,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: tone == NcTone.neutral ? null : tone.color,
                      ),
                    ),
                    if (unit != null)
                      TextSpan(
                        text: ' $unit',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
              ),
            ),
            SizedBox(
              height: 22,
              child: hasTrend
                  ? NcSparkline(
                      values: trend,
                      color: accent,
                      height: 22,
                      invert: true,
                    )
                  : caption == null
                  ? null
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        caption!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A label and its value on one line, with a hairline under it.
class NcInfoRow extends StatelessWidget {
  const NcInfoRow({
    required this.label,
    required this.value,
    this.last = false,
    super.key,
  });

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: context.ncLine)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 430 ? 112 : 160,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: context.ncMuted,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.titleSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A short tinted message inside a card: a tip, a warning or an error.
class NcNotice extends StatelessWidget {
  const NcNotice({
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.tone = NcTone.neutral,
    this.action,
    super.key,
  });

  final String text;
  final IconData icon;
  final NcTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final color = tone == NcTone.neutral ? NcPalette.azure : tone.color;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(NcSpace.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: const BorderRadius.all(NcRadius.sm),
        border: Border.all(color: color.withValues(alpha: .28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: NcSpace.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
          if (action != null) ...[const SizedBox(width: NcSpace.sm), action!],
        ],
      ),
    );
  }
}

/// What a card or page shows when it has nothing yet, is loading, or failed:
/// one icon, one line, an optional next step.
class NcEmptyState extends StatelessWidget {
  const NcEmptyState({
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.title,
    this.action,
    this.loading = false,
    super.key,
  });

  final String message;
  final IconData icon;
  final String? title;
  final Widget? action;

  /// Shows a spinner in place of the icon.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NcSpace.xl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.ncRaised,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.ncLine),
                  ),
                  child: loading
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(icon, color: context.ncMuted, size: 22),
                ),
              ),
              const SizedBox(height: NcSpace.md),
              if (title != null) ...[
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: NcSpace.xs),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.ncMuted,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: NcSpace.md),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The horizontal inset of a page's content: the gutter for the window size,
/// plus whatever keeps the content at most [NcSpace.maxWidth] wide.
double ncPageInset(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final gutter = NcSpace.page(width);
  // The shell's side rail takes about 112 px on wide windows; centre what is
  // left.
  final available = width >= 760 ? width - 112 : width;
  return gutter +
      math.max(0.0, (available - gutter * 2 - NcSpace.maxWidth) / 2);
}

/// Padding for a page's scrolling body: the same inset, top gap and bottom
/// room on every page, so content lines up with the page header above it.
EdgeInsets ncPagePadding(BuildContext context, {double top = NcSpace.sm}) {
  final inset = ncPageInset(context);
  return EdgeInsets.fromLTRB(inset, top, inset, NcSpace.xxl * 3);
}

/// A row of action buttons. Each button keeps the width of its label and
/// the row starts at the leading edge, so no button stretches across a
/// laptop or desktop screen. Buttons wrap to a new line when space runs out.
class NcActions extends StatelessWidget {
  const NcActions({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Wrap(
      spacing: NcSpace.sm,
      runSpacing: NcSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final child in children)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: NcButton.maxWidth),
            child: child,
          ),
      ],
    ),
  );
}
