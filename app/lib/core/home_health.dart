import '../design/nc_tokens.dart';

/// The one thing that most affects the connection right now.
enum HomeIssue { offline, loss, ping, jitter, router, dns, none }

class HomeHealth {
  const HomeHealth({required this.score, required this.issue, this.value});

  /// 0 to 100; higher is better.
  final int score;

  /// The biggest problem, or [HomeIssue.none] when nothing stands out.
  final HomeIssue issue;

  /// The reading behind [issue], in ms or percent.
  final double? value;

  NcTone get tone => score >= 75
      ? NcTone.good
      : score >= 55
      ? NcTone.fair
      : NcTone.poor;

  /// A string key for the grade: excellent, good, fair or poor.
  String get gradeKey => score >= 90
      ? 'excellent'
      : score >= 75
      ? 'good'
      : score >= 55
      ? 'fair'
      : 'poor';
}

/// Scores the connection from what Home can see without a speed test: whether
/// the internet answers, the router and DNS times, and the live ping, jitter
/// and loss. Returns null while nothing is known yet.
HomeHealth? homeHealth({
  required bool? online,
  double? gatewayMs,
  double? dnsMs,
  double? pingMs,
  double? jitterMs,
  double? lossPercent,
}) {
  if (online == null) return null;
  if (!online) {
    return const HomeHealth(score: 0, issue: HomeIssue.offline);
  }
  // Each reading takes off points by how much it would be felt.
  final penalties = <(HomeIssue, int, double)>[
    if (lossPercent != null && lossPercent > 0)
      (HomeIssue.loss, lossPercent >= 10 ? 40 : 15, lossPercent),
    if (pingMs != null && pingMs > 30)
      (
        HomeIssue.ping,
        pingMs > 150
            ? 40
            : pingMs > 60
            ? 20
            : 6,
        pingMs,
      ),
    if (jitterMs != null && jitterMs > 10)
      (HomeIssue.jitter, jitterMs > 30 ? 15 : 6, jitterMs),
    if (gatewayMs != null && gatewayMs > 10)
      (HomeIssue.router, gatewayMs > 40 ? 15 : 5, gatewayMs),
    if (dnsMs != null && dnsMs > 60)
      (HomeIssue.dns, dnsMs > 150 ? 15 : 6, dnsMs),
  ];
  var score = 100;
  (HomeIssue, int, double)? worst;
  for (final penalty in penalties) {
    score -= penalty.$2;
    if (worst == null || penalty.$2 > worst.$2) worst = penalty;
  }
  final clamped = score.clamp(0, 100);
  // Small dents are not worth naming as a problem.
  if (worst == null || worst.$2 < 6) {
    return HomeHealth(score: clamped, issue: HomeIssue.none);
  }
  return HomeHealth(score: clamped, issue: worst.$1, value: worst.$3);
}
