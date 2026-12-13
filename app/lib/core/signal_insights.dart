import 'dart:math' as math;

/// How strong a radio reading is, in plain terms.
enum SignalLevel { excellent, good, fair, weak, unknown }

extension SignalLevelBars on SignalLevel {
  /// Bars out of four for a signal meter.
  int get bars => switch (this) {
    SignalLevel.excellent => 4,
    SignalLevel.good => 3,
    SignalLevel.fair => 2,
    SignalLevel.weak => 1,
    SignalLevel.unknown => 0,
  };

  /// String key for the level's name.
  String get key => switch (this) {
    SignalLevel.excellent => 'levelExcellent',
    SignalLevel.good => 'levelGood',
    SignalLevel.fair => 'levelFair',
    SignalLevel.weak => 'levelWeak',
    SignalLevel.unknown => 'unknown',
  };
}

/// Something the connection is ready for, and whether this reading supports
/// it.
class UseCase {
  const UseCase(this.key, this.ready);

  /// String key for the activity.
  final String key;
  final bool ready;
}

/// A problem found in a reading, with a suggestion. Both are string keys.
class SignalProblem {
  const SignalProblem(this.titleKey, this.fixKey);

  final String titleKey;
  final String fixKey;
}

/// A rough distance range in metres.
class DistanceRange {
  const DistanceRange(this.min, this.max);

  final double min;
  final double max;

  String get label {
    String metres(double value) {
      if (value < 3) return value.toStringAsFixed(1);
      if (value < 20) return value.round().toString();
      return ((value / 5).round() * 5).toString();
    }

    final low = metres(min);
    final high = metres(max);
    return low == high ? '~$low m' : '$low–$high m';
  }
}

/// Plain-language reading of a Wi-Fi link.
class WifiInsight {
  const WifiInsight({
    required this.level,
    required this.distance,
    required this.useCases,
    required this.problems,
  });

  final SignalLevel level;

  /// Rough distance to the access point, or null when the reading is missing.
  final DistanceRange? distance;
  final List<UseCase> useCases;
  final List<SignalProblem> problems;

  factory WifiInsight.of({int? rssi, int? linkMbps, int? frequencyMhz}) {
    final level = wifiLevel(rssi);
    final link = linkMbps ?? 0;
    final strength = rssi ?? -127;
    final useCases = rssi == null
        ? const <UseCase>[]
        : [
            UseCase('useBrowsing', strength >= -80),
            UseCase('useCalls', strength >= -70 && link >= 10),
            UseCase('useHdVideo', strength >= -72 && link >= 20),
            UseCase('useGaming', strength >= -65 && link >= 20),
            UseCase('use4k', strength >= -65 && link >= 50),
          ];
    final problems = <SignalProblem>[];
    if (rssi != null && rssi < -72) {
      problems.add(const SignalProblem('problemWeakWifi', 'fixWeakWifi'));
    }
    final band24 =
        frequencyMhz != null && frequencyMhz >= 2400 && frequencyMhz <= 2500;
    if (band24 && rssi != null && rssi >= -65) {
      problems.add(const SignalProblem('problemOn24', 'fixOn24'));
    }
    if (rssi != null && rssi >= -60 && linkMbps != null && linkMbps < 40) {
      problems.add(const SignalProblem('problemLowLinkRate', 'fixLowLinkRate'));
    }
    return WifiInsight(
      level: level,
      distance: wifiDistance(rssi, frequencyMhz),
      useCases: useCases,
      problems: problems,
    );
  }
}

SignalLevel wifiLevel(int? rssi) {
  if (rssi == null || rssi >= 0) return SignalLevel.unknown;
  if (rssi >= -55) return SignalLevel.excellent;
  if (rssi >= -65) return SignalLevel.good;
  if (rssi >= -72) return SignalLevel.fair;
  return SignalLevel.weak;
}

/// Estimates distance from received power with a log-distance model. The
/// range covers open rooms (exponent 2.7) to rooms with walls (3.5). Walls,
/// bodies and antennas change the real figure, so the UI calls this a rough
/// estimate.
DistanceRange? wifiDistance(int? rssi, int? frequencyMhz) {
  if (rssi == null || rssi >= 0 || rssi < -100) return null;
  final mhz = frequencyMhz ?? 2437;
  final atOneMetre = mhz >= 5925
      ? -47.0
      : mhz >= 4900
      ? -45.0
      : -40.0;
  double metres(double exponent) =>
      math.pow(10, (atOneMetre - rssi) / (10 * exponent)).toDouble();
  final near = metres(3.5).clamp(0.5, 200.0);
  final far = metres(2.7).clamp(0.5, 200.0);
  return DistanceRange(near, math.max(near, far));
}

/// Plain-language reading of the serving mobile cell.
class CellInsight {
  const CellInsight({
    required this.level,
    required this.towerDistance,
    required this.problems,
  });

  final SignalLevel level;

  /// Distance band to the serving LTE tower from timing advance.
  final DistanceRange? towerDistance;
  final List<SignalProblem> problems;

  factory CellInsight.of({
    String? radio,
    int? rsrp,
    int? rsrq,
    int? sinr,
    int? timingAdvance,
  }) {
    final problems = <SignalProblem>[];
    if (rsrp != null && rsrp < -110) {
      problems.add(const SignalProblem('problemWeakCell', 'fixWeakCell'));
    }
    if (sinr != null && sinr < 3 && (rsrp == null || rsrp >= -110)) {
      problems.add(
        const SignalProblem('problemInterference', 'fixInterference'),
      );
    } else if (rsrq != null && rsrq < -15 && (rsrp == null || rsrp >= -110)) {
      problems.add(const SignalProblem('problemBusyCell', 'fixBusyCell'));
    }
    return CellInsight(
      level: cellLevel(rsrp),
      towerDistance: radio == 'LTE' ? lteTowerDistance(timingAdvance) : null,
      problems: problems,
    );
  }
}

SignalLevel cellLevel(int? rsrp) {
  if (rsrp == null || rsrp >= 0) return SignalLevel.unknown;
  if (rsrp >= -85) return SignalLevel.excellent;
  if (rsrp >= -95) return SignalLevel.good;
  if (rsrp >= -110) return SignalLevel.fair;
  return SignalLevel.weak;
}

/// One LTE timing-advance step is 16 Ts of round trip, about 78 m of
/// distance. The tower sits somewhere in that step's band.
DistanceRange? lteTowerDistance(int? timingAdvance) {
  if (timingAdvance == null || timingAdvance < 0 || timingAdvance > 1282) {
    return null;
  }
  const step = 78.12;
  return DistanceRange(timingAdvance * step, (timingAdvance + 1) * step);
}
