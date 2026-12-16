import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/measurement.dart';
import 'package:netcare_pro/models/network_profile.dart';
import 'package:netcare_pro/screens/home_shell.dart';
import 'package:netcare_pro/screens/monitor_page.dart';
import 'package:netcare_pro/services/device_info_service.dart';
import 'package:netcare_pro/services/latency_probe.dart';
import 'package:netcare_pro/services/network_check_service.dart';
import 'package:netcare_pro/services/route_diagnostics_service.dart';
import 'package:netcare_pro/services/network_diagnostic_service.dart';
import 'package:netcare_pro/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestDiagnostics extends NetworkDiagnosticService {
  @override
  Future<NetworkSnapshot> inspect({NetworkProfile? profile}) async =>
      NetworkSnapshot(
        timestamp: DateTime.utc(2026),
        internetAvailable: true,
        localAddresses: const [],
        connectionKinds: const [ConnectionKind.wifi],
        dnsLatencyMs: 10,
        tailscaleDetected: false,
        checks: const [],
      );
}

class TestNetworkCheck extends NetworkCheckService {
  int rounds = 0;

  @override
  Future<CheckSample?> sample({
    required Set<CheckTarget> targets,
    required NetworkSnapshot? snapshot,
  }) async {
    rounds++;
    return CheckSample(
      time: DateTime.utc(2026),
      route: 'wifi',
      latency: {CheckTarget.gateway: 6, CheckTarget.dns: null},
      wifiRssi: -51,
    );
  }
}

/// Keeps looping status animations still so pumpAndSettle can finish, the
/// same way the app behaves when the user turns on reduced motion.
void reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Finder navItem(int index) => find.byKey(ValueKey('nc-nav-$index'));

void main() {
  test('Route trace accepts one hostname or IP only', () {
    expect(RouteDiagnosticsService.validDestination('example.com'), isTrue);
    expect(RouteDiagnosticsService.validDestination('2001:db8::1'), isTrue);
    expect(
      RouteDiagnosticsService.validDestination('https://example.com'),
      isFalse,
    );
    expect(RouteDiagnosticsService.validDestination('-w 1'), isFalse);
    expect(
      RouteDiagnosticsService.validDestination('1.1.1.1; hostname'),
      isFalse,
    );
  });

  testWidgets('Full Check saves an early partial report and keeps failures', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    final service = TestNetworkCheck();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonitorPage(
            strings: const AppStrings(false),
            active: true,
            snapshot: null,
            storage: storage,
            service: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start 3-minute check'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    expect(service.rounds, 2);
    await tester.tap(find.text('Stop and save report'));
    await tester.pumpAndSettle();
    expect(find.text('Report saved on this device.'), findsOneWidget);
    final report = (await storage.loadNetworkCheck())!;
    expect(report.samples, hasLength(2));
    expect(report.routes, {'wifi'});
    expect(report.samples.first.latency[CheckTarget.gateway], 6);
    expect(report.samples.first.latency.containsKey(CheckTarget.dns), isTrue);
    expect(report.samples.first.latency[CheckTarget.dns], isNull);
    await tester.pump(const Duration(seconds: 15));
    expect(service.rounds, 2);
  });

  test('theme restores the previous setting and persists Auto', () async {
    SharedPreferences.setMockInitialValues({'dark_mode': false});
    final storage = StorageService();
    expect((await storage.loadPreferences()).themeMode, ThemeMode.light);
    await storage.saveThemeMode(ThemeMode.system);
    await storage.saveLanguage(true);
    final preferences = await storage.loadPreferences();
    expect(preferences.themeMode, ThemeMode.system);
    expect(preferences.isBangla, isTrue);
  });

  testWidgets(
    'Android diagnostics requests permission on demand and shows scan age',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      reduceMotion(tester);
      const channel = MethodChannel('netcare/android_diagnostics');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      var locationAllowed = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'requestLocation') {
          locationAllowed = true;
          return null;
        }
        return switch (call.method) {
          'snapshot' => {
            'location': locationAllowed,
            'locationOn': true,
            'wifiOn': true,
            'wifi': {'frequency': 5180, 'rssi': -51, 'phy': 866},
          },
          'nearby' => {
            'state': 'cached',
            'frequency': 5180,
            'widthKnown': true,
            'networks': [
              {
                'ssid': 'Test access point',
                'frequency': 5180,
                'rssi': -61,
                'ageSeconds': 93,
                'role': 'sameChannel',
              },
            ],
          },
          _ => throw MissingPluginException(call.method),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(
            storage: StorageService(),
            diagnostics: TestDiagnostics(),
            deviceInfo: _NoDevice(),
            latencyProbe: LatencyProbe(
              connect: (_) async => const Duration(milliseconds: 4),
            ),
            isBangla: false,
            themeMode: ThemeMode.dark,
            onLanguageChanged: (_) {},
            onThemeModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tap(navItem(1));
      await tester.pumpAndSettle();
      expect(find.text('-51 dBm'), findsOneWidget);
      expect(find.text('Excellent'), findsOneWidget);
      expect(find.text('Rough distance to router'), findsOneWidget);
      expect(find.text('1.5–1.7 m'), findsOneWidget);
      expect(find.text('4K streaming'), findsOneWidget);
      expect(calls, ['snapshot']);

      await tester.tap(navItem(2));
      await tester.pumpAndSettle();
      expect(calls, ['snapshot', 'snapshot']);
      expect(find.text('Scan now'), findsNothing);
      await tester.tap(find.text('Allow precise location'));
      await tester.pumpAndSettle();
      expect(calls, ['snapshot', 'snapshot', 'requestLocation', 'snapshot']);

      await tester.tap(find.text('Scan now'));
      await tester.pumpAndSettle();
      expect(find.textContaining('cached scan'), findsOneWidget);
      expect(find.text('Channel map · 5 GHz'), findsOneWidget);
      expect(find.text('Your channel is a good pick'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Test access point'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('androidNearby')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Test access point'), findsOneWidget);
      expect(find.text('Scanned 93 s ago'), findsOneWidget);
      expect(find.text('5 GHz · 1'), findsOneWidget);
      expect(find.text('Ch 36'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [360.0, 1280.0]) {
    testWidgets('complete navigation and live default fit at $width', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      reduceMotion(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(
            storage: StorageService(),
            diagnostics: TestDiagnostics(),
            deviceInfo: _NoDevice(),
            latencyProbe: LatencyProbe(
              connect: (_) async => const Duration(milliseconds: 4),
            ),
            checkService: TestNetworkCheck(),
            isBangla: false,
            themeMode: ThemeMode.dark,
            onLanguageChanged: (_) {},
            onThemeModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(Target.startup().isDemo, isFalse);
      expect(Target.startup().token, isEmpty);
      expect(find.text("You're online"), findsOneWidget);
      expect(find.text('Your internet path'), findsOneWidget);
      // Home now opens with the live health panel, so the speed test sits
      // further down on a phone.
      await tester.scrollUntilVisible(
        find.text('Start test'),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('homePage')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Start test'), findsOneWidget);
      expect(find.text('Quick'), findsOneWidget);
      expect(find.text('Balanced'), findsOneWidget);
      expect(find.text('Deep'), findsOneWidget);

      await tester.tap(navItem(1));
      await tester.pumpAndSettle();
      expect(find.text('This connection'), findsOneWidget);

      await tester.tap(navItem(2));
      await tester.pumpAndSettle();
      expect(find.text('Nearby Wi-Fi'), findsWidgets);

      await tester.tap(navItem(3));
      await tester.pumpAndSettle();
      expect(find.text('Start monitor'), findsOneWidget);
      await tester.ensureVisible(find.text('CDN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CDN'));
      await tester.pumpAndSettle();
      expect(find.text('Check provider endpoints'), findsOneWidget);
      await tester.ensureVisible(find.text('My network'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My network'));
      await tester.pumpAndSettle();
      expect(find.text('Custom network profile'), findsOneWidget);

      await tester.tap(navItem(4));
      await tester.pumpAndSettle();
      expect(find.textContaining("ISP isn't known yet"), findsOneWidget);
      expect(find.text('Not sure yet'), findsOneWidget);
      await tester.dragUntilVisible(
        find.textContaining('No speed tests on this ISP'),
        find.byType(ListView).hitTestable().first,
        const Offset(0, -300),
      );
      expect(find.textContaining('No speed tests on this ISP'), findsOneWidget);

      await tester.tap(navItem(5));
      await tester.pumpAndSettle();
      expect(find.text('No tests yet'), findsOneWidget);
      expect(find.text('Only on this device'), findsOneWidget);
      await tester.tap(navItem(4));
      await tester.pumpAndSettle();
      expect(find.textContaining('No speed tests on this ISP'), findsOneWidget);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test server'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

class _NoDevice extends DeviceInfoService {
  @override
  Future<DeviceInfo> load() async => const DeviceInfo(model: 'Test device');
}
