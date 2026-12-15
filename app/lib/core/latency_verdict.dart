import '../design/nc_tokens.dart';
import '../services/network_check_service.dart';

/// What a set of probe timings says about where a slowdown sits.
enum VerdictKind {
  waiting,
  offline,
  localLink,
  slowMobile,
  slowLine,
  routeSlow,
  dnsSlow,
  lowMemory,
  lowStorage,
  allGood,
}

class VerdictFinding {
  const VerdictFinding(this.kind, this.tone, {this.names = const [], this.ms});

  final VerdictKind kind;
  final NcTone tone;

  /// Services that are slow or silent, for [VerdictKind.routeSlow].
  final List<String> names;

  /// The timing the finding rests on, when there is one.
  final double? ms;
}

/// Above this, a round trip feels slow for browsing, calls and games.
const slowMs = 150.0;

/// A router on the same Wi-Fi or cable answers well under this.
const slowGatewayMs = 100.0;

/// Below this much free space, apps and updates start to struggle.
const lowStorageMb = 1024;

const _references = [CheckTarget.cloudflare, CheckTarget.googleDns];
const _services = [
  CheckTarget.endpoint,
  CheckTarget.google,
  CheckTarget.youtube,
  CheckTarget.facebook,
  CheckTarget.tiktok,
  CheckTarget.imo,
];

/// The median of the probes that answered, or null when none did.
double? medianOf(Iterable<double?> values) {
  final valid = values.whereType<double>().toList()..sort();
  if (valid.isEmpty) return null;
  final middle = valid.length ~/ 2;
  return valid.length.isOdd
      ? valid[middle]
      : (valid[middle - 1] + valid[middle]) / 2;
}

/// Per-target medians over [samples]. Targets that were never tried are left
/// out; a target that was tried but never answered maps to null.
Map<CheckTarget, double?> mediansOf(List<CheckSample> samples) => {
  for (final target in CheckTarget.values)
    if (samples.any((sample) => sample.latency.containsKey(target)))
      target: medianOf(
        samples
            .where((sample) => sample.latency.containsKey(target))
            .map((sample) => sample.latency[target]),
      ),
};

/// Compares the router, fast anycast servers and app services to say where a
/// slowdown sits: the local link, the whole line, one route, or DNS.
List<VerdictFinding> judgeLatency(
  Map<CheckTarget, double?> medians, {
  String? route,
  bool lowMemory = false,
  int? freeStorageMb,
}) {
  final device = [
    if (lowMemory) const VerdictFinding(VerdictKind.lowMemory, NcTone.fair),
    if (freeStorageMb != null && freeStorageMb < lowStorageMb)
      VerdictFinding(
        VerdictKind.lowStorage,
        NcTone.fair,
        ms: freeStorageMb.toDouble(),
      ),
  ];
  if (medians.isEmpty) {
    return [const VerdictFinding(VerdictKind.waiting, NcTone.neutral)];
  }
  if (medians.values.every((value) => value == null)) {
    return [const VerdictFinding(VerdictKind.offline, NcTone.poor)];
  }
  final findings = <VerdictFinding>[];
  final gateway = medians[CheckTarget.gateway];
  if (gateway != null && gateway > slowGatewayMs) {
    findings.add(
      VerdictFinding(VerdictKind.localLink, NcTone.poor, ms: gateway),
    );
  }
  final references = [
    for (final target in _references)
      if (medians[target] case final double value) value,
  ];
  final reference = references.isEmpty
      ? null
      : references.reduce((a, b) => a < b ? a : b);
  final tried = [
    for (final target in _services)
      if (medians.containsKey(target)) target,
  ];
  final answered = [
    for (final target in tried)
      if (medians[target] case final double value) value,
  ];
  final lineSlow = reference != null
      ? reference > slowMs
      : answered.isNotEmpty && answered.every((value) => value > slowMs);
  if (lineSlow) {
    findings.add(
      VerdictFinding(
        route == 'mobileData' ? VerdictKind.slowMobile : VerdictKind.slowLine,
        NcTone.poor,
        ms: reference ?? medianOf(answered),
      ),
    );
  } else {
    final limit = reference == null
        ? slowMs
        : (reference * 3 > slowMs ? reference * 3 : slowMs);
    final slow = [
      for (final target in tried)
        if (medians[target] == null || medians[target]! > limit) target.label,
    ];
    if (slow.isNotEmpty) {
      findings.add(
        VerdictFinding(
          VerdictKind.routeSlow,
          NcTone.fair,
          names: slow,
          ms: reference,
        ),
      );
    }
    final dns = medians[CheckTarget.dns];
    if (dns != null && dns > slowMs) {
      findings.add(VerdictFinding(VerdictKind.dnsSlow, NcTone.fair, ms: dns));
    }
  }
  // Without a reference server or an app service there is nothing to judge.
  if (findings.isEmpty && (reference != null || answered.isNotEmpty)) {
    findings.add(
      VerdictFinding(
        VerdictKind.allGood,
        NcTone.good,
        ms: reference ?? medianOf(answered),
      ),
    );
  }
  findings.addAll(device);
  return findings;
}

double? _probeMedian(Map? latency, String key) =>
    ((latency?[key] as Map?)?['median_ms'] as num?)?.toDouble();

/// How much the round trip grows while a download or upload fills the link,
/// from a speed test's latency section. Null when either side is missing.
double? loadedRise(Map? latency) {
  final idle = _probeMedian(latency, 'idle');
  final loaded = [
    _probeMedian(latency, 'during_download_request'),
    _probeMedian(latency, 'during_upload_request'),
  ].whereType<double>();
  if (idle == null || loaded.isEmpty) return null;
  final worst = loaded.reduce((a, b) => a > b ? a : b);
  return worst > idle ? worst - idle : 0;
}

/// Under 30 ms of extra delay calls stay smooth; past 100 ms they lag.
NcTone loadedTone(double rise) => rise < 30
    ? NcTone.good
    : rise < 100
    ? NcTone.fair
    : NcTone.poor;
