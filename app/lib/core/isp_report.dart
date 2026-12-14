import 'dart:convert';

import '../models/speed_test_result.dart';

/// Parts of the day, for seeing when a connection is fastest.
enum DayPart { morning, afternoon, evening, night }

extension DayPartKey on DayPart {
  String get key => switch (this) {
    DayPart.morning => 'dayMorning',
    DayPart.afternoon => 'dayAfternoon',
    DayPart.evening => 'dayEvening',
    DayPart.night => 'dayNight',
  };

  /// Clock hours the part covers, in local time.
  String get hours => switch (this) {
    DayPart.morning => '6–12',
    DayPart.afternoon => '12–17',
    DayPart.evening => '17–22',
    DayPart.night => '22–6',
  };
}

DayPart dayPartOf(DateTime time) {
  final hour = time.toLocal().hour;
  if (hour >= 6 && hour < 12) return DayPart.morning;
  if (hour >= 12 && hour < 17) return DayPart.afternoon;
  if (hour >= 17 && hour < 22) return DayPart.evening;
  return DayPart.night;
}

double? _average(Iterable<double> values) {
  final list = values.toList();
  if (list.isEmpty) return null;
  return list.reduce((a, b) => a + b) / list.length;
}

/// What the tests saved on this device say about one provider.
class IspSummary {
  const IspSummary({
    required this.tests,
    required this.averageDownload,
    required this.bestDownload,
    required this.averageUpload,
    required this.averagePing,
    required this.averageJitter,
    required this.steadyShare,
    required this.byDayPart,
    required this.first,
    required this.last,
  });

  factory IspSummary.of(List<SpeedTestResult> results) {
    final downloads = results
        .map((result) => result.downloadMbps)
        .whereType<double>()
        .toList();
    final average = _average(downloads);
    final steady = average == null || average <= 0
        ? null
        : downloads.where((value) => value >= average * 0.7).length /
              downloads.length;
    final parts = <DayPart, List<double>>{};
    for (final result in results) {
      final download = result.downloadMbps;
      if (download == null) continue;
      parts.putIfAbsent(dayPartOf(result.timestamp), () => []).add(download);
    }
    final times = results.map((result) => result.timestamp).toList()..sort();
    return IspSummary(
      tests: results.length,
      averageDownload: average,
      bestDownload: downloads.isEmpty
          ? null
          : downloads.reduce((a, b) => a > b ? a : b),
      averageUpload: _average(
        results.map((result) => result.uploadMbps).whereType<double>(),
      ),
      averagePing: _average(
        results.map((result) => result.pingMs).whereType<double>(),
      ),
      averageJitter: _average(
        results.map((result) => result.jitterMs).whereType<double>(),
      ),
      steadyShare: steady,
      byDayPart: {
        for (final entry in parts.entries) entry.key: _average(entry.value)!,
      },
      first: times.isEmpty ? null : times.first,
      last: times.isEmpty ? null : times.last,
    );
  }

  final int tests;
  final double? averageDownload;
  final double? bestDownload;
  final double? averageUpload;
  final double? averagePing;
  final double? averageJitter;

  /// Share of tests that reached at least 70% of the average download.
  final double? steadyShare;

  /// Average download for each part of the day that has tests.
  final Map<DayPart, double> byDayPart;
  final DateTime? first;
  final DateTime? last;

  /// The fastest and slowest parts of the day, when at least two parts have
  /// tests.
  (DayPart, DayPart)? get fastestAndSlowest {
    if (byDayPart.length < 2) return null;
    final sorted = byDayPart.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return (sorted.first.key, sorted.last.key);
  }

  /// Average download as a share of the plan speed, when one is set.
  double? planShare(double? planMbps) {
    final average = averageDownload;
    if (planMbps == null || planMbps <= 0 || average == null) return null;
    return average / planMbps;
  }
}

/// The person's own notes on a provider, kept only on this device.
class IspNote {
  const IspNote({
    this.rating,
    this.planMbps,
    this.monthlyPrice,
    this.note = '',
  });

  factory IspNote.fromJson(Map<String, dynamic> json) => IspNote(
    rating: (json['rating'] as num?)?.toInt(),
    planMbps: (json['planMbps'] as num?)?.toDouble(),
    monthlyPrice: (json['monthlyPrice'] as num?)?.toDouble(),
    note: (json['note'] as String?) ?? '',
  );

  /// One to five stars, or null when not rated.
  final int? rating;
  final double? planMbps;

  /// What the plan costs a month, in the user's own currency.
  final double? monthlyPrice;
  final String note;

  bool get isEmpty =>
      rating == null &&
      planMbps == null &&
      monthlyPrice == null &&
      note.isEmpty;

  IspNote copyWith({
    int? Function()? rating,
    double? Function()? planMbps,
    double? Function()? monthlyPrice,
    String? note,
  }) => IspNote(
    rating: rating == null ? this.rating : rating(),
    planMbps: planMbps == null ? this.planMbps : planMbps(),
    monthlyPrice: monthlyPrice == null ? this.monthlyPrice : monthlyPrice(),
    note: note ?? this.note,
  );

  Map<String, dynamic> toJson() => {
    if (rating != null) 'rating': rating,
    if (planMbps != null) 'planMbps': planMbps,
    if (monthlyPrice != null) 'monthlyPrice': monthlyPrice,
    if (note.isNotEmpty) 'note': note,
  };

  String encode() => jsonEncode(toJson());
}

String _number(double? value, {int digits = 1}) =>
    value == null ? '—' : value.toStringAsFixed(digits);

String _date(DateTime? time) {
  if (time == null) return '—';
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// A plain-text ISP report to copy into a message or a complaint. It holds
/// the provider, the AS number and the person's own test results, and leaves
/// out their IP address.
String buildIspReport({
  required String Function(String key) t,
  required String provider,
  required int? asn,
  required String? location,
  required IspSummary summary,
  required IspNote note,
  required DateTime now,
}) {
  final plan = summary.planShare(note.planMbps);
  final timing = summary.fastestAndSlowest;
  final lines = <String>[
    '${t('ispReportTitle')} · $provider${asn == null ? '' : ' (AS$asn)'}',
    if (location != null) '${t('ispLocation')}: $location',
    '${t('ispReportPeriod')}: ${_date(summary.first)} – ${_date(summary.last)}',
    '${t('testsRun')}: ${summary.tests}',
    '${t('averageDownload')}: ${_number(summary.averageDownload)} Mbps',
    '${t('bestDownload')}: ${_number(summary.bestDownload)} Mbps',
    '${t('averageUpload')}: ${_number(summary.averageUpload)} Mbps',
    '${t('averagePing')}: ${_number(summary.averagePing, digits: 0)} ms',
    '${t('averageJitter')}: ${_number(summary.averageJitter, digits: 0)} ms',
    if (summary.steadyShare != null)
      '${t('steadyTests')}: ${(summary.steadyShare! * 100).round()}%',
    if (note.planMbps != null)
      '${t('planSpeed')}: ${_number(note.planMbps, digits: 0)} Mbps'
          '${plan == null ? '' : ' · ${t('planDelivered')} ${(plan * 100).round()}%'}',
    if (timing != null)
      '${t('fastestTime')}: ${t(timing.$1.key)} (${timing.$1.hours}) · '
          '${t('slowestTime')}: ${t(timing.$2.key)} (${timing.$2.hours})',
    if (note.rating != null) '${t('myRating')}: ${note.rating}/5',
    if (note.note.trim().isNotEmpty) '${t('myNote')}: ${note.note.trim()}',
    '',
    '${t('ispReportFooter')} · ${_date(now)}',
  ];
  return lines.join('\n');
}
