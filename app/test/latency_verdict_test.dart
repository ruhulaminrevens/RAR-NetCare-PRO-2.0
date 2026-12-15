import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/latency_verdict.dart';
import 'package:netcare_pro/design/nc_tokens.dart';
import 'package:netcare_pro/services/network_check_service.dart';
import 'package:netcare_pro/widgets/verdict_panel.dart';

void main() {
  test('blames the route, not the tower, when only some sites are slow', () {
    final findings = judgeLatency({
      CheckTarget.cloudflare: 13,
      CheckTarget.googleDns: 48,
      CheckTarget.facebook: 20,
      CheckTarget.tiktok: 19,
      CheckTarget.google: 268,
      CheckTarget.youtube: 288,
    }, route: 'mobileData');
    expect(findings.single.kind, VerdictKind.routeSlow);
    expect(findings.single.names, ['Google', 'YouTube']);
    expect(findings.single.ms, 13);
    final text = verdictText(const AppStrings(false), findings.single);
    expect(text, contains('Google and YouTube'));
    expect(text, contains('13 ms'));
  });

  test('a slow line on mobile data points at signal or the tower', () {
    final findings = judgeLatency({
      CheckTarget.cloudflare: 320,
      CheckTarget.google: 400,
    }, route: 'mobileData');
    expect(findings.single.kind, VerdictKind.slowMobile);
    expect(
      judgeLatency({CheckTarget.cloudflare: 320}, route: 'wifi').single.kind,
      VerdictKind.slowLine,
    );
  });

  test('finds a slow router link and slow system DNS', () {
    final kinds = judgeLatency({
      CheckTarget.gateway: 180,
      CheckTarget.cloudflare: 30,
      CheckTarget.dns: 400,
      CheckTarget.google: 40,
    }).map((f) => f.kind);
    expect(kinds, [VerdictKind.localLink, VerdictKind.dnsSlow]);
  });

  test('offline, waiting and all good', () {
    expect(
      judgeLatency({CheckTarget.cloudflare: null, CheckTarget.google: null})
          .single
          .kind,
      VerdictKind.offline,
    );
    expect(judgeLatency({}).single.kind, VerdictKind.waiting);
    expect(
      judgeLatency({CheckTarget.gateway: 6, CheckTarget.dns: null}),
      isEmpty,
    );
    final good = judgeLatency({
      CheckTarget.gateway: 3,
      CheckTarget.cloudflare: 12,
      CheckTarget.google: 25,
    });
    expect(good.single.kind, VerdictKind.allGood);
    expect(good.single.tone, NcTone.good);
  });

  test('a silent service counts as a slow route', () {
    final findings = judgeLatency({
      CheckTarget.cloudflare: 15,
      CheckTarget.imo: null,
    });
    expect(findings.single.names, ['imo']);
  });

  test('adds device findings after the network ones', () {
    final findings = judgeLatency(
      {CheckTarget.cloudflare: 15},
      lowMemory: true,
      freeStorageMb: 600,
    );
    expect(findings.map((f) => f.kind), [
      VerdictKind.allGood,
      VerdictKind.lowMemory,
      VerdictKind.lowStorage,
    ]);
    expect(
      verdictText(const AppStrings(false), findings.last),
      contains('600 MB'),
    );
  });

  test('medians skip untried targets and keep failed ones as null', () {
    final now = DateTime(2026);
    final medians = mediansOf([
      CheckSample(
        time: now,
        route: 'wifi',
        latency: {CheckTarget.cloudflare: 10, CheckTarget.imo: null},
      ),
      CheckSample(
        time: now,
        route: 'wifi',
        latency: {CheckTarget.cloudflare: 30},
      ),
    ]);
    expect(medians[CheckTarget.cloudflare], 20);
    expect(medians.containsKey(CheckTarget.imo), isTrue);
    expect(medians[CheckTarget.imo], isNull);
    expect(medians.containsKey(CheckTarget.google), isFalse);
  });

  test('loaded latency rise and grade', () {
    Map<String, Object?> probe(double? ms) => {'median_ms': ms};
    expect(
      loadedRise({
        'idle': probe(20),
        'during_download_request': probe(45),
        'during_upload_request': probe(260),
      }),
      240,
    );
    expect(loadedRise({'idle': probe(20)}), isNull);
    expect(loadedTone(10), NcTone.good);
    expect(loadedTone(60), NcTone.fair);
    expect(loadedTone(240), NcTone.poor);
  });
}
