import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_strings.dart';
import '../core/bd_isps.dart';
import '../core/isp_compare.dart';
import '../core/isp_report.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/speed_test_result.dart';
import '../services/storage_service.dart';

/// A plain search for internet providers near the user, in their own maps
/// app. No key or account is needed, and nothing is sent but the search.
final nearbyIspSearch = ispMapSearch(null);

String _money(double value) {
  final whole = value.round().toString();
  final out = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) out.write(',');
    out.write(whole[i]);
  }
  return '৳$out';
}

String _number(double value) =>
    value.toStringAsFixed(value >= 100 || value % 1 == 0 ? 0 : 1);

/// Compares the current ISP with others the user has tested or is
/// considering, and suggests the best fit for their budget.
class IspCompareCard extends StatefulWidget {
  const IspCompareCard({
    required this.strings,
    required this.storage,
    required this.history,
    required this.current,
    this.city,
    this.countryCode,
    this.openSearch,
    super.key,
  });

  final AppStrings strings;
  final StorageService storage;
  final List<SpeedTestResult> history;
  final String? current;

  /// The approximate city and country of the connection, from its public IP.
  final String? city;
  final String? countryCode;

  /// Opens the nearby-ISP map search; tests replace it.
  final Future<bool> Function(Uri uri)? openSearch;

  @override
  State<IspCompareCard> createState() => _IspCompareCardState();
}

class _IspCompareCardState extends State<IspCompareCard> {
  Map<String, IspNote> _notes = const {};
  double? _budget;
  final _budgetField = TextEditingController();

  String t(String key) => widget.strings.t(key);

  @override
  void initState() {
    super.initState();
    widget.storage.ispNotesRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.storage.ispNotesRevision.removeListener(_load);
    _budgetField.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final notes = await widget.storage.loadIspNotes();
    if (mounted) setState(() => _notes = notes);
  }

  Future<void> _openMap() async {
    final open =
        widget.openSearch ??
        (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
    await open(ispMapSearch(widget.city));
  }

  Future<void> _edit(IspOption? option, {String? name}) async {
    final note = option == null
        ? const IspNote()
        : _notes.entries
                  .where(
                    (entry) =>
                        entry.key.trim().toLowerCase() ==
                        option.name.trim().toLowerCase(),
                  )
                  .map((entry) => entry.value)
                  .firstOrNull ??
              const IspNote();
    final result = await showModalBottomSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _CandidateSheet(
        strings: widget.strings,
        option: option,
        note: note,
        initialName: name,
        countryCode: widget.countryCode,
        exclude: [
          ..._notes.keys,
          ...widget.history.map((result) => result.isp ?? ''),
          ?widget.current,
        ],
      ),
    );
    if (result == null) return;
    if (result.remove) {
      await widget.storage.removeIspNote(result.name);
      return;
    }
    await widget.storage.updateIspNote(
      result.name,
      (saved) => saved.copyWith(
        monthlyPrice: () => result.price,
        planMbps: () => result.plan,
        rating: () => result.rating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = ispOptions(
      history: widget.history,
      notes: _notes,
      current: widget.current,
    );
    final comparison = IspComparison.of(options, budget: _budget);
    final pick = comparison.pick;
    return NcCard(
      accent: NcAccent.isp.color,
      highlight: pick != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const NcIconBadge(
                icon: Icons.compare_arrows_rounded,
                accent: NcAccent.isp,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Text(
                  t('ispCompareTitle'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              SizedBox(
                width: 132,
                child: TextField(
                  key: const ValueKey('ispBudget'),
                  controller: _budgetField,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: t('ispBudget'),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (value) => setState(() {
                    final parsed = double.tryParse(value.trim());
                    _budget = parsed == null || parsed <= 0 ? null : parsed;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.md),
          if (options.length < 2)
            Text(t('ispCompareHint'), style: theme.textTheme.bodyMedium)
          else
            _Verdict(strings: widget.strings, comparison: comparison),
          const SizedBox(height: NcSpace.md),
          for (final (index, option) in comparison.ranked.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: NcSpace.sm),
              child: _OptionTile(
                strings: widget.strings,
                option: option,
                rank: options.length > 1 ? index + 1 : null,
                badges: comparison.badges[option.name]!,
                score: comparison.scores[option.name]!,
                picked: identical(option, pick),
                current: comparison.current,
                onEdit: () => _edit(option),
              ),
            ),
          _Suggestions(
            strings: widget.strings,
            city: widget.city,
            suggestions: ispSuggestions(
              countryCode: widget.countryCode,
              exclude: [
                ...options.map((option) => option.name),
                ?widget.current,
              ],
              limit: 6,
            ),
            onPick: (name) => _edit(null, name: name),
          ),
          const SizedBox(height: NcSpace.xs),
          Wrap(
            spacing: NcSpace.sm,
            runSpacing: NcSpace.sm,
            children: [
              FilledButton.tonalIcon(
                key: const ValueKey('ispAddCandidate'),
                onPressed: () => _edit(null),
                icon: const Icon(Icons.add_rounded),
                label: Text(t('ispAddCandidate')),
              ),
              OutlinedButton.icon(
                key: const ValueKey('ispFindNearby'),
                onPressed: _openMap,
                icon: const Icon(Icons.map_rounded),
                label: Text(
                  widget.city == null || widget.city!.trim().isEmpty
                      ? t('ispFindNearby')
                      : t('ispFindInCity').replaceAll('{city}', widget.city!),
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          Text(
            t('ispCompareFootnote'),
            style: theme.textTheme.bodySmall?.copyWith(color: context.ncMuted),
          ),
        ],
      ),
    );
  }
}

/// Providers the user might compare next, as chips that open the Add an ISP
/// sheet with the name filled in.
class _Suggestions extends StatelessWidget {
  const _Suggestions({
    required this.strings,
    required this.city,
    required this.suggestions,
    required this.onPick,
  });

  final AppStrings strings;
  final String? city;
  final List<KnownIsp> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final place = city?.trim();
    return Padding(
      padding: const EdgeInsets.only(top: NcSpace.sm, bottom: NcSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            place == null || place.isEmpty
                ? strings.t('ispSuggestTitle')
                : strings.t('ispSuggestTitleCity').replaceAll('{city}', place),
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: NcSpace.sm),
          Wrap(
            spacing: NcSpace.sm,
            runSpacing: NcSpace.sm,
            children: [
              for (final isp in suggestions)
                ActionChip(
                  key: ValueKey('ispSuggest:${isp.name}'),
                  label: Text(isp.name),
                  onPressed: () => onPick(isp.name),
                ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          Text(
            strings.t('ispSuggestNote'),
            style: theme.textTheme.bodySmall?.copyWith(color: context.ncMuted),
          ),
        ],
      ),
    );
  }
}

String badgeLabel(AppStrings strings, IspBadge badge) =>
    strings.t(switch (badge) {
      IspBadge.bestValue => 'badgeBestValue',
      IspBadge.fastest => 'badgeFastest',
      IspBadge.lowestPing => 'badgeLowestPing',
      IspBadge.topRated => 'badgeTopRated',
      IspBadge.overBudget => 'badgeOverBudget',
    });

Color _badgeColor(IspBadge badge) => switch (badge) {
  IspBadge.bestValue => NcPalette.good,
  IspBadge.fastest => NcPalette.azure,
  IspBadge.lowestPing => NcPalette.teal,
  IspBadge.topRated => NcPalette.amber,
  IspBadge.overBudget => NcPalette.coral,
};

/// How [option] differs from the current ISP, in plain words.
List<String> ispDifferences(
  AppStrings strings,
  IspOption option,
  IspOption? current,
) {
  if (current == null || identical(option, current)) return const [];
  final lines = <String>[];
  final price = option.monthlyPrice;
  final now = current.monthlyPrice;
  if (price != null && now != null && (price - now).abs() >= 1) {
    final key = price < now ? 'ispSaves' : 'ispCostsMore';
    lines.add(
      strings
          .t(key)
          .replaceAll('{n}', _money((price - now).abs()).substring(1)),
    );
  }
  final speed = option.speedMbps;
  final nowSpeed = current.speedMbps;
  if (speed != null && nowSpeed != null && (speed - nowSpeed).abs() >= 1) {
    final key = speed > nowSpeed ? 'ispFasterBy' : 'ispSlowerBy';
    lines.add(
      strings.t(key).replaceAll('{n}', _number((speed - nowSpeed).abs())),
    );
  }
  return lines;
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.strings, required this.comparison});

  final AppStrings strings;
  final IspComparison comparison;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pick = comparison.pick;
    final color = pick == null ? NcPalette.amber : NcPalette.good;
    final reasons = pick == null
        ? const <String>[]
        : [
            for (final badge in comparison.badges[pick.name]!)
              badgeLabel(strings, badge),
            ...ispDifferences(strings, pick, comparison.current),
          ];
    final title = pick == null
        ? strings.t('ispNoPickBudget')
        : strings
              .t(pick.isCurrent ? 'ispStayPick' : 'ispBestPick')
              .replaceAll('{name}', pick.name);
    return Container(
      padding: const EdgeInsets.all(NcSpace.md),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(NcRadius.md),
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: .18),
            NcAccent.isp.color.withValues(alpha: .08),
          ],
        ),
        border: Border.all(color: color.withValues(alpha: .45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            pick == null
                ? Icons.info_outline_rounded
                : Icons.auto_awesome_rounded,
            color: color,
          ),
          const SizedBox(width: NcSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  key: const ValueKey('ispVerdict'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (reasons.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    reasons.join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.strings,
    required this.option,
    required this.rank,
    required this.badges,
    required this.score,
    required this.picked,
    required this.onEdit,
    this.current,
  });

  final AppStrings strings;
  final IspOption option;
  final IspOption? current;
  final int? rank;
  final Set<IspBadge> badges;
  final double score;
  final bool picked;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final edge = picked
        ? NcPalette.good
        : option.isCurrent
        ? NcAccent.isp.color
        : context.ncLine;
    final speed = option.speedMbps;
    final cost = option.costPerMbps;
    final ping = option.averagePing;
    final metrics = <(IconData, String, Color?)>[
      if (speed != null)
        (
          Icons.speed_rounded,
          '${_number(speed)} Mbps · '
              '${strings.t(option.measured ? 'ispMeasured' : 'ispPlanSpeed')}',
          option.measured ? NcTone.throughput(speed).color : null,
        ),
      if (option.monthlyPrice case final price?)
        (
          Icons.payments_rounded,
          '${_money(price)}${strings.t('ispPerMonth')}',
          null,
        ),
      if (cost != null) (Icons.balance_rounded, '${_money(cost)}/Mbps', null),
      if (ping != null)
        (
          Icons.timer_outlined,
          '${ping.toStringAsFixed(0)} ms',
          NcTone.latency(ping).color,
        ),
      if (option.tests > 0)
        (
          Icons.fact_check_rounded,
          strings
              .t(option.tests == 1 ? 'ispOneTest' : 'ispTests')
              .replaceAll('{n}', '${option.tests}'),
          null,
        ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(NcRadius.md),
        color: picked
            ? NcPalette.good.withValues(alpha: .08)
            : context.ncLine.withValues(alpha: .22),
        border: Border.all(
          color: edge.withValues(alpha: picked || option.isCurrent ? .6 : .7),
          width: picked ? 1.4 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rank != null) ...[
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (picked ? NcPalette.good : NcAccent.isp.color)
                    .withValues(alpha: .18),
              ),
              child: Text(
                '$rank',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: picked ? NcPalette.good : NcAccent.isp.color,
                ),
              ),
            ),
            const SizedBox(width: NcSpace.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  option.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (option.isCurrent || badges.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (option.isCurrent)
                        NcTag(
                          strings.t('badgeCurrent'),
                          color: NcAccent.isp.color,
                        ),
                      for (final badge in badges)
                        NcTag(
                          badgeLabel(strings, badge),
                          color: _badgeColor(badge),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    for (final (icon, text, color) in metrics)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 14, color: color ?? context.ncMuted),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              text,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: color,
                                fontWeight: color == null
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (option.rating case final rating?)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var star = 1; star <= 5; star++)
                            Icon(
                              star <= rating
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 14,
                              color: NcPalette.amber,
                            ),
                        ],
                      ),
                  ],
                ),
                if (ispDifferences(strings, option, current) case final lines
                    when lines.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    lines.join(' · '),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Column(
            children: [
              if (rank != null) ...[
                Text(
                  score.round().toString(),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: picked ? NcPalette.good : null,
                  ),
                ),
                Text(
                  strings.t('ispScore'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: context.ncMuted,
                  ),
                ),
              ],
              IconButton(
                key: ValueKey('ispEdit_${option.name}'),
                tooltip: strings.t('ispEditCandidate'),
                visualDensity: VisualDensity.compact,
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditResult {
  const _EditResult({
    required this.name,
    this.price,
    this.plan,
    this.rating,
    this.remove = false,
  });

  final String name;
  final double? price;
  final double? plan;
  final int? rating;
  final bool remove;
}

class _CandidateSheet extends StatefulWidget {
  const _CandidateSheet({
    required this.strings,
    required this.option,
    required this.note,
    this.initialName,
    this.countryCode,
    this.exclude = const [],
  });

  final AppStrings strings;
  final IspOption? option;
  final IspNote note;
  final String? initialName;
  final String? countryCode;
  final List<String> exclude;

  @override
  State<_CandidateSheet> createState() => _CandidateSheetState();
}

class _CandidateSheetState extends State<_CandidateSheet> {
  late final _name = TextEditingController(
    text: widget.option?.name ?? widget.initialName ?? '',
  );
  late final _price = TextEditingController(
    text: widget.note.monthlyPrice == null
        ? ''
        : _number(widget.note.monthlyPrice!),
  );
  late final _plan = TextEditingController(
    text: widget.note.planMbps == null ? '' : _number(widget.note.planMbps!),
  );
  late int? _rating = widget.note.rating;
  bool _showError = false;

  String t(String key) => widget.strings.t(key);

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _plan.dispose();
    super.dispose();
  }

  double? _parse(TextEditingController field) {
    final value = double.tryParse(field.text.trim().replaceAll(',', ''));
    return value == null || value <= 0 ? null : value;
  }

  void _save() {
    final name = _name.text.trim();
    final price = _parse(_price);
    final plan = _parse(_plan);
    final measured = (widget.option?.tests ?? 0) > 0;
    if (name.isEmpty || (!measured && price == null && plan == null)) {
      setState(() => _showError = true);
      return;
    }
    Navigator.of(
      context,
    ).pop(_EditResult(name: name, price: price, plan: plan, rating: _rating));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.option != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        NcSpace.xl,
        0,
        NcSpace.xl,
        NcSpace.xl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? widget.option!.name : t('ispAddCandidate'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: NcSpace.lg),
            if (!editing) ...[
              TextField(
                key: const ValueKey('ispCandName'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: t('ispCandidateName'),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              _NameSuggestions(
                query: _name.text,
                countryCode: widget.countryCode,
                exclude: widget.exclude,
                onPick: (name) => setState(() {
                  _name.text = name;
                  _name.selection = TextSelection.collapsed(
                    offset: name.length,
                  );
                }),
              ),
              const SizedBox(height: NcSpace.md),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('ispCandPrice'),
                    controller: _price,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: t('ispCandidatePrice'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: NcSpace.md),
                Expanded(
                  child: TextField(
                    key: const ValueKey('ispCandPlan'),
                    controller: _plan,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: t('ispCandidatePlan'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: NcSpace.md),
            Text(t('ispCandidateRating'), style: theme.textTheme.labelLarge),
            Row(
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    key: ValueKey('ispCandStar$star'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        setState(() => _rating = _rating == star ? null : star),
                    icon: Icon(
                      star <= (_rating ?? 0)
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: NcPalette.amber,
                    ),
                  ),
              ],
            ),
            if (_showError)
              Padding(
                padding: const EdgeInsets.only(top: NcSpace.xs),
                child: Text(
                  t('ispCandidateNeed'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: NcPalette.coral,
                  ),
                ),
              ),
            const SizedBox(height: NcSpace.lg),
            Row(
              children: [
                if (editing &&
                    widget.option!.tests == 0 &&
                    !widget.option!.isCurrent &&
                    !widget.note.isEmpty)
                  TextButton.icon(
                    key: const ValueKey('ispCandRemove'),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(_EditResult(name: widget.option!.name, remove: true)),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(t('ispRemove')),
                  ),
                const Spacer(),
                FilledButton(
                  key: const ValueKey('ispCandSave'),
                  onPressed: _save,
                  child: Text(t('ispSave')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Matching provider names under the "ISP name" field. Hidden once the field
/// already holds one of them exactly.
class _NameSuggestions extends StatelessWidget {
  const _NameSuggestions({
    required this.query,
    required this.countryCode,
    required this.exclude,
    required this.onPick,
  });

  final String query;
  final String? countryCode;
  final List<String> exclude;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final typed = query.trim();
    final matches = ispSuggestions(
      query: typed,
      countryCode: countryCode,
      exclude: exclude,
      limit: 6,
    );
    if (matches.isEmpty ||
        matches.any((isp) => isp.name.toLowerCase() == typed.toLowerCase())) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: NcSpace.sm),
      child: Wrap(
        spacing: NcSpace.xs,
        runSpacing: NcSpace.xs,
        children: [
          for (final isp in matches)
            ActionChip(
              key: ValueKey('ispNameSuggest:${isp.name}'),
              visualDensity: VisualDensity.compact,
              label: Text(isp.name),
              onPressed: () => onPick(isp.name),
            ),
        ],
      ),
    );
  }
}
