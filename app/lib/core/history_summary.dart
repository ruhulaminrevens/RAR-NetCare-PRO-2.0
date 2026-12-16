import '../models/speed_test_result.dart';

/// What a list of saved speed tests adds up to, for the History page.
class HistorySummary {
  const HistorySummary({
    required this.count,
    required this.averageDownload,
    required this.bestDownload,
    required this.averageUpload,
    required this.medianPing,
    required this.downloadTrend,
    required this.pingTrend,
  });

  /// Sums up [history], which is newest first as storage keeps it. Demo runs
  /// are left out, because their numbers are not real.
  factory HistorySummary.of(List<SpeedTestResult> history) {
    final real = history.where((r) => r.mode != 'local_demo').toList();
    final downloads = real.map((r) => r.downloadMbps).whereType<double>();
    final uploads = real.map((r) => r.uploadMbps).whereType<double>();
    final pings = real.map((r) => r.pingMs).whereType<double>().toList()
      ..sort();
    double? mean(Iterable<double> values) =>
        values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;
    double? median(List<double> sorted) {
      if (sorted.isEmpty) return null;
      final mid = sorted.length ~/ 2;
      return sorted.length.isOdd
          ? sorted[mid]
          : (sorted[mid - 1] + sorted[mid]) / 2;
    }

    // Oldest first, so the line reads left to right in time.
    final recent = real.take(trendLength).toList().reversed.toList();
    return HistorySummary(
      count: real.length,
      averageDownload: mean(downloads),
      bestDownload: downloads.isEmpty
          ? null
          : downloads.reduce((a, b) => a > b ? a : b),
      averageUpload: mean(uploads),
      medianPing: median(pings),
      downloadTrend: [for (final r in recent) r.downloadMbps],
      pingTrend: [for (final r in recent) r.pingMs],
    );
  }

  /// How many recent tests the trend lines show.
  static const trendLength = 30;

  final int count;
  final double? averageDownload;
  final double? bestDownload;
  final double? averageUpload;
  final double? medianPing;
  final List<double?> downloadTrend;
  final List<double?> pingTrend;
}

/// The connection kinds found in [history], in the order first seen, for the
/// History page's filter.
List<String> historyConnections(List<SpeedTestResult> history) {
  final seen = <String>{};
  for (final result in history) {
    final kind = result.connectionType?.trim();
    if (kind != null && kind.isNotEmpty) seen.add(kind);
  }
  return seen.toList();
}

/// [history] as CSV, newest first, for a spreadsheet. The public IP is left
/// out on purpose, so the file can be shared with an ISP or a friend.
String historyCsv(List<SpeedTestResult> history) {
  String cell(Object? value) {
    if (value == null) return '';
    final text = value is double ? value.toStringAsFixed(2) : '$value';
    final needsQuotes =
        text.contains(',') || text.contains('"') || text.contains('\n');
    return needsQuotes ? '"${text.replaceAll('"', '""')}"' : text;
  }

  final rows = <List<Object?>>[
    [
      'time_utc',
      'connection',
      'isp',
      'download_mbps',
      'upload_mbps',
      'ping_ms',
      'jitter_ms',
      'loss_percent',
      'health_score',
      'server',
      'mode',
    ],
    for (final r in history)
      [
        r.timestamp.toUtc().toIso8601String(),
        r.connectionType,
        r.isp,
        r.downloadMbps,
        r.uploadMbps,
        r.pingMs,
        r.jitterMs,
        r.packetLossPercent,
        r.healthScore,
        r.server,
        r.mode,
      ],
  ];
  return '${rows.map((row) => row.map(cell).join(',')).join('\n')}\n';
}
