import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/core/history_summary.dart';
import 'package:netcare_pro/models/speed_test_result.dart';

SpeedTestResult result(
  int minute, {
  double? down,
  double? up,
  double? ping,
  String mode = 'balanced',
  String? connection,
  String? server,
}) => SpeedTestResult(
  timestamp: DateTime.utc(2026, 12, 16, 9, minute),
  downloadMbps: down,
  uploadMbps: up,
  pingMs: ping,
  jitterMs: null,
  mode: mode,
  connectionType: connection,
  server: server,
);

void main() {
  test('summary leaves out demo runs and finds average, best and median', () {
    // Newest first, as storage keeps it.
    final history = [
      result(3, down: 90, up: 40, ping: 12),
      result(2, down: 999, up: 999, ping: 1, mode: 'local_demo'),
      result(1, down: 60, up: 20, ping: 30),
      result(0, down: 30, ping: 20),
    ];
    final summary = HistorySummary.of(history);
    expect(summary.count, 3);
    expect(summary.averageDownload, 60);
    expect(summary.bestDownload, 90);
    expect(summary.averageUpload, 30);
    expect(summary.medianPing, 20);
    // Oldest first, so the line reads left to right in time.
    expect(summary.downloadTrend, [30, 60, 90]);
  });

  test('summary of nothing has no numbers', () {
    final summary = HistorySummary.of(const []);
    expect(summary.count, 0);
    expect(summary.averageDownload, isNull);
    expect(summary.medianPing, isNull);
    expect(summary.downloadTrend, isEmpty);
  });

  test('connections keep the order they were first seen', () {
    final history = [
      result(2, connection: 'wifi'),
      result(1, connection: 'ethernet'),
      result(0, connection: 'wifi'),
    ];
    expect(historyConnections(history), ['wifi', 'ethernet']);
  });

  test('CSV quotes commas and quotes and leaves out the public IP', () {
    final csv = historyCsv([
      result(5, down: 12.345, ping: 8, server: 'Dhaka, "BD"'),
    ]);
    final lines = csv.trim().split('\n');
    expect(lines, hasLength(2));
    expect(lines.first, startsWith('time_utc,connection,isp,download_mbps'));
    expect(lines.first, isNot(contains('ip')));
    expect(lines.last, contains('12.35'));
    expect(lines.last, contains('"Dhaka, ""BD"""'));
  });
}
