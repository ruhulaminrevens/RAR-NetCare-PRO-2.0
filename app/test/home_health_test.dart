import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/home_health.dart';
import 'package:netcare_pro/design/nc_tokens.dart';
import 'package:netcare_pro/models/network_profile.dart';
import 'package:netcare_pro/services/latency_probe.dart';
import 'package:netcare_pro/widgets/home_hero.dart';

void main() {
  group('homeHealth', () {
    test('waits until it knows whether the internet is up', () {
      expect(homeHealth(online: null), isNull);
    });

    test('offline scores zero', () {
      final health = homeHealth(online: false)!;
      expect(health.score, 0);
      expect(health.issue, HomeIssue.offline);
      expect(health.tone, NcTone.poor);
    });

    test('a clean wired line is excellent with nothing to fix', () {
      final health = homeHealth(
        online: true,
        gatewayMs: 2.4,
        dnsMs: 5.9,
        pingMs: 4,
        jitterMs: 1,
        lossPercent: 0,
      )!;
      expect(health.score, greaterThanOrEqualTo(90));
      expect(health.gradeKey, 'excellent');
      expect(health.issue, HomeIssue.none);
    });

    test('the worst problem is the one it names', () {
      final health = homeHealth(
        online: true,
        gatewayMs: 3,
        dnsMs: 20,
        pingMs: 200,
        jitterMs: 12,
        lossPercent: 5,
      )!;
      expect(health.issue, HomeIssue.ping);
      expect(health.value, 200);
      expect(health.tone, NcTone.poor);
    });

    test('heavy loss outweighs everything else', () {
      final health = homeHealth(online: true, pingMs: 20, lossPercent: 25)!;
      expect(health.issue, HomeIssue.loss);
      expect(health.score, lessThan(75));
    });

    test('a slow router is named as the router', () {
      final health = homeHealth(
        online: true,
        gatewayMs: 80,
        pingMs: 20,
        lossPercent: 0,
      )!;
      expect(health.issue, HomeIssue.router);
    });
  });

  test('jitter is the average step between answers', () async {
    final answers = [
      10,
      30,
      20,
      20,
    ].map((ms) => Duration(milliseconds: ms)).toList();
    final probe = LatencyProbe(connect: (_) async => answers.removeAt(0));
    await probe.probe();
    await probe.probe();
    expect(probe.jitter, isNull, reason: 'needs three answers');
    await probe.probe();
    await probe.probe();
    expect(probe.jitter, closeTo(10, .01));
  });

  testWidgets('Home shows the score, live tiles and connection notes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final probe = LatencyProbe(
      connect: (_) async => const Duration(milliseconds: 4),
    );
    final snapshot = NetworkSnapshot(
      timestamp: DateTime(2026, 12, 15),
      internetAvailable: true,
      localAddresses: const ['192.168.80.10'],
      connectionKinds: const [ConnectionKind.ethernet],
      dnsLatencyMs: 5.9,
      tailscaleDetected: true,
      checks: const [],
      activeLocalIp: '192.168.80.10',
      gateway: '192.168.80.1',
    );
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeHero(
              strings: const AppStrings(false),
              snapshot: snapshot,
              loading: false,
              onRefresh: () async {},
              probe: probe,
              onOpenLatency: () => opened++,
              shortcuts: [
                HomeShortcut(
                  label: 'Signal',
                  caption: 'Ethernet',
                  icon: Icons.network_wifi_rounded,
                  accent: NcAccent.wifi,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await tester.pump(const Duration(seconds: 1));

    const en = AppStrings(false);
    expect(find.text(en.t('homeHealthTitle')), findsOneWidget);
    expect(find.text(en.t('excellent')), findsOneWidget);
    expect(find.text(en.t('homeIssueNone')), findsOneWidget);
    expect(find.text(en.t('insightTailscaleTitle')), findsOneWidget);
    expect(find.text('Ethernet'), findsWidgets);

    await tester.tap(find.text(en.t('trayPing')));
    expect(opened, 1);

    await tester.tap(find.text(en.t('insightTailscaleTitle')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(en.t('insightTailscaleBody')), findsOneWidget);
    await tester.tap(find.text(en.t('close')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(en.t('insightTailscaleBody')), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}
