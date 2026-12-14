import '../models/speed_test_result.dart';
import 'isp_report.dart';

/// One ISP the user can choose: one measured on this device, one they noted
/// down by hand, or both.
class IspOption {
  const IspOption({
    required this.name,
    this.isCurrent = false,
    this.tests = 0,
    this.averageDownload,
    this.averagePing,
    this.steadyShare,
    this.monthlyPrice,
    this.planMbps,
    this.rating,
  });

  final String name;
  final bool isCurrent;
  final int tests;
  final double? averageDownload;
  final double? averagePing;
  final double? steadyShare;
  final double? monthlyPrice;
  final double? planMbps;
  final int? rating;

  /// Whether the speed comes from tests here rather than the advertised plan.
  bool get measured => averageDownload != null;

  /// Measured average download, or the plan speed when there are no tests.
  double? get speedMbps => averageDownload ?? planMbps;

  /// Monthly price per Mbps of [speedMbps].
  double? get costPerMbps {
    final price = monthlyPrice;
    final speed = speedMbps;
    if (price == null || speed == null || speed <= 0 || price <= 0) {
      return null;
    }
    return price / speed;
  }
}

enum IspBadge { bestValue, fastest, lowestPing, topRated, overBudget }

/// Builds the options from test history and saved notes.
///
/// Every provider with tests is an option, and so is every noted provider
/// with a price or plan speed, so plans the user is only considering can be
/// compared with the ones they have used.
List<IspOption> ispOptions({
  required List<SpeedTestResult> history,
  required Map<String, IspNote> notes,
  String? current,
}) {
  final groups = <String, List<SpeedTestResult>>{};
  for (final result in history) {
    final name = result.isp?.trim();
    if (name == null || name.isEmpty) continue;
    groups.putIfAbsent(name, () => []).add(result);
  }
  String key(String name) => name.trim().toLowerCase();
  final notesByKey = {
    for (final entry in notes.entries) key(entry.key): entry.value,
  };
  final names = <String, String>{};
  void add(String name) => names.putIfAbsent(key(name), () => name);
  if (current != null && current.trim().isNotEmpty) add(current.trim());
  groups.keys.forEach(add);
  for (final entry in notes.entries) {
    final note = entry.value;
    if (note.monthlyPrice != null || note.planMbps != null) add(entry.key);
  }
  final currentKey = current == null ? null : key(current);
  return [
    for (final entry in names.entries)
      () {
        final results = groups[entry.value] ?? const <SpeedTestResult>[];
        final summary = IspSummary.of(results);
        final note = notesByKey[entry.key];
        return IspOption(
          name: entry.value,
          isCurrent: entry.key == currentKey,
          tests: summary.tests,
          averageDownload: summary.averageDownload,
          averagePing: summary.averagePing,
          steadyShare: summary.tests > 1 ? summary.steadyShare : null,
          monthlyPrice: note?.monthlyPrice,
          planMbps: note?.planMbps,
          rating: note?.rating,
        );
      }(),
  ];
}

/// Ranks the options and works out which one suits the user best.
class IspComparison {
  const IspComparison._(this.ranked, this.badges, this.scores);

  factory IspComparison.of(List<IspOption> options, {double? budget}) {
    final badges = {for (final option in options) option.name: <IspBadge>{}};
    bool inBudget(IspOption option) =>
        budget == null ||
        option.monthlyPrice == null ||
        option.monthlyPrice! <= budget;

    for (final option in options) {
      if (!inBudget(option)) badges[option.name]!.add(IspBadge.overBudget);
    }

    IspOption? best(
      Iterable<IspOption> pool,
      double? Function(IspOption option) value, {
      bool lowest = false,
    }) {
      IspOption? found;
      double? foundValue;
      for (final option in pool) {
        final v = value(option);
        if (v == null) continue;
        if (foundValue == null || (lowest ? v < foundValue : v > foundValue)) {
          found = option;
          foundValue = v;
        }
      }
      return found;
    }

    // Badges only mean something when there is more than one to compare.
    final affordable = options.where(inBudget).toList();
    if (options.length > 1) {
      void mark(IspOption? option, IspBadge badge) {
        if (option != null) badges[option.name]!.add(badge);
      }

      mark(
        best(affordable, (o) => o.costPerMbps, lowest: true),
        IspBadge.bestValue,
      );
      mark(best(options, (o) => o.speedMbps), IspBadge.fastest);
      mark(
        best(options, (o) => o.averagePing, lowest: true),
        IspBadge.lowestPing,
      );
      mark(best(options, (o) => o.rating?.toDouble()), IspBadge.topRated);
    }

    double? max(double? Function(IspOption option) value) {
      final values = options.map(value).whereType<double>();
      return values.isEmpty ? null : values.reduce((a, b) => a > b ? a : b);
    }

    double? min(double? Function(IspOption option) value) {
      final values = options.map(value).whereType<double>().where((v) => v > 0);
      return values.isEmpty ? null : values.reduce((a, b) => a < b ? a : b);
    }

    final topSpeed = max((o) => o.speedMbps);
    final lowCost = min((o) => o.costPerMbps);
    final lowPing = min((o) => o.averagePing);
    // Each part scores 0 to 1; an unknown part gets half, so a plan with
    // no price is neither rewarded nor punished for it.
    double part(double? value) => value?.clamp(0, 1).toDouble() ?? .5;
    final scores = <String, double>{};
    for (final option in options) {
      final speed = option.speedMbps;
      final cost = option.costPerMbps;
      final ping = option.averagePing;
      final steady = option.steadyShare;
      var score =
          part(speed == null || topSpeed == null ? null : speed / topSpeed) *
              40 +
          part(cost == null || lowCost == null ? null : lowCost / cost) * 30 +
          part(ping == null || lowPing == null ? null : lowPing / ping) * 12 +
          part(steady) * 8 +
          part(option.rating == null ? null : option.rating! / 5) * 10;
      // A guess from the plan counts for a little less than a measurement.
      if (!option.measured) score *= .92;
      if (!inBudget(option)) score *= .5;
      scores[option.name] = score;
    }
    final ranked = [...options]
      ..sort((a, b) => scores[b.name]!.compareTo(scores[a.name]!));
    return IspComparison._(ranked, badges, scores);
  }

  /// Best first.
  final List<IspOption> ranked;
  final Map<String, Set<IspBadge>> badges;

  /// 0 to 100.
  final Map<String, double> scores;

  /// The suggested option, when there is something to compare.
  IspOption? get pick {
    if (ranked.length < 2) return null;
    final top = ranked.first;
    if (badges[top.name]!.contains(IspBadge.overBudget)) return null;
    return top;
  }

  IspOption? get current =>
      ranked.where((option) => option.isCurrent).firstOrNull;
}
