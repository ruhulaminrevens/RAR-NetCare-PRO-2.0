import 'dart:math' as math;

import '../models/speed_test_result.dart';

/// Everyday jobs a connection is judged against after a speed test.
enum SpeedUse { browse, hdVideo, uhdVideo, videoCall, gaming, upload }

/// How well one job runs on the measured connection.
enum UseLevel { good, fair, poor, unknown }

/// Rates each [SpeedUse] for [result]: unknown for every job before a test.
///
/// Thresholds follow common streaming and calling guidance: HD video wants
/// about 10 Mbps, 4K about 25 Mbps, a video call about 3 Mbps each way with a
/// ping under 100 ms, and games a ping under 40 ms with little jitter.
List<(SpeedUse, UseLevel)> speedUses(SpeedTestResult? result) {
  final down = result?.downloadMbps;
  final up = result?.uploadMbps;
  final ping = result?.pingMs;
  final jitter = result?.jitterMs;
  return [
    (SpeedUse.browse, _atLeast(down, 5, 2)),
    (SpeedUse.hdVideo, _atLeast(down, 10, 5)),
    (SpeedUse.uhdVideo, _atLeast(down, 25, 15)),
    (
      SpeedUse.videoCall,
      _worst([
        _atLeast(down, 4, 2),
        _atLeast(up, 3, 1.5),
        _atMost(ping, 100, 200),
      ]),
    ),
    (
      SpeedUse.gaming,
      _worst([
        _atMost(ping, 40, 80),
        _atMost(jitter, 10, 25),
        _atLeast(down, 5, 3),
      ]),
    ),
    (SpeedUse.upload, _atLeast(up, 20, 5)),
  ];
}

/// Seconds a 1 GB file (8,000 megabits) takes at [mbps], or null without one.
double? oneGigabyteSeconds(double? mbps) =>
    mbps == null || mbps <= 0 ? null : 8000 / mbps;

UseLevel _atLeast(double? value, double good, double fair) {
  if (value == null) return UseLevel.unknown;
  if (value >= good) return UseLevel.good;
  if (value >= fair) return UseLevel.fair;
  return UseLevel.poor;
}

UseLevel _atMost(double? value, double good, double fair) {
  if (value == null) return UseLevel.unknown;
  if (value <= good) return UseLevel.good;
  if (value <= fair) return UseLevel.fair;
  return UseLevel.poor;
}

/// The weakest known level; a missing reading doesn't lower the rest.
UseLevel _worst(List<UseLevel> levels) {
  final known = levels.where((level) => level != UseLevel.unknown).toList();
  if (known.isEmpty) return UseLevel.unknown;
  return known.reduce((a, b) => UseLevel.values[math.max(a.index, b.index)]);
}
