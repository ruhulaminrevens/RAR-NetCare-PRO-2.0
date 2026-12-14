import 'package:material_ui/material_ui.dart';

import '../design/nc_components.dart';
import '../design/nc_tokens.dart';

/// Page header plus content, with the shell's page padding.
class SectionHeaderBar extends StatelessWidget {
  const SectionHeaderBar({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    this.trailing,
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final NcAccent accent;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pad = NcSpace.page(MediaQuery.sizeOf(context).width);
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, NcSpace.lg, pad, NcSpace.sm),
      child: NcPageHeader(
        title: title,
        subtitle: subtitle,
        icon: icon,
        accent: accent,
        trailing: trailing,
      ),
    );
  }
}

/// A row of selectable pills, each tinted with the section's accent.
class SectionPills extends StatelessWidget {
  const SectionPills({
    required this.labels,
    required this.selected,
    required this.onSelected,
    required this.accent,
    super.key,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final NcAccent accent;

  @override
  Widget build(BuildContext context) {
    final pad = NcSpace.page(MediaQuery.sizeOf(context).width);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(pad, NcSpace.xs, pad, NcSpace.xs),
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++)
            Padding(
              padding: const EdgeInsets.only(right: NcSpace.sm),
              child: Semantics(
                button: true,
                selected: index == selected,
                child: NcPressable(
                  onTap: () => onSelected(index),
                  child: AnimatedContainer(
                    duration: NcMotion.medium,
                    curve: NcMotion.curve,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      gradient: index == selected ? accent.gradient : null,
                      color: index == selected ? null : context.ncSurface,
                      borderRadius: const BorderRadius.all(NcRadius.pill),
                      border: Border.all(
                        color: index == selected
                            ? Colors.transparent
                            : context.ncLine,
                      ),
                    ),
                    child: Text(
                      labels[index],
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: index == selected ? Colors.white : null,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
