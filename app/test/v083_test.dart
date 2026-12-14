import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/speed_uses.dart';
import 'package:netcare_pro/design/nc_components.dart';
import 'package:netcare_pro/design/nc_theme.dart';
import 'package:netcare_pro/models/ip_intelligence.dart';
import 'package:netcare_pro/models/network_profile.dart';
import 'package:netcare_pro/models/speed_test_result.dart';
import 'package:netcare_pro/screens/android_network_page.dart';
import 'package:netcare_pro/services/windows_wifi.dart';
import 'package:netcare_pro/widgets/ip_type_card.dart';
import 'package:netcare_pro/widgets/speed_uses_card.dart';

const _networks = '''
Interface name : Wi-Fi
There are 2 networks currently visible.

SSID 1 : Home 5G
    Network type            : Infrastructure
    Authentication          : WPA2-Personal
    Encryption              : CCMP
    BSSID 1                 : 11:22:33:44:55:66
         Signal             : 92%
         Radio type         : 802.11ax
         Band               : 5 GHz
         Channel            : 36
         Basic rates (Mbps) : 6 12 24
    BSSID 2                 : 11:22:33:44:55:77
         Signal             : 40%
         Radio type         : 802.11n
         Band               : 2.4 GHz
         Channel            : 6

SSID 2 : 
    Network type            : Infrastructure
    Authentication          : Open
    Encryption              : None
    BSSID 1                 : aa-bb-cc-dd-ee-ff
         Signal             : 10%
         Radio type         : 802.11ax
         Band               : 6 GHz
         Channel            : 5
''';

const _interfaces = '''
There is 1 interface on the system:

    Name                   : Wi-Fi
    Description            : Wi-Fi 6 adapter
    Physical address       : 01:02:03:04:05:06
    State                  : connected
    SSID                   : Home 5G
    AP BSSID               : 11:22:33:44:55:66
    Band                   : 5 GHz
    Network type           : Infrastructure
    Radio type             : 802.11ax
    Receive rate (Mbps)    : 866
    Transmit rate (Mbps)   : 866
    Channel                : 36
    Signal                 : 92%
''';

SpeedTestResult _result({
  double? down,
  double? up,
  double? ping,
  double? jitter,
}) => SpeedTestResult(
  timestamp: DateTime(2026, 12, 14),
  downloadMbps: down,
  uploadMbps: up,
  pingMs: ping,
  jitterMs: jitter,
  mode: 'test',
);

NetworkSnapshot _snapshot() => NetworkSnapshot(
  timestamp: DateTime(2026, 12, 14),
  internetAvailable: true,
  localAddresses: const ['192.168.0.105'],
  connectionKinds: const [ConnectionKind.wifi],
  dnsLatencyMs: 90,
  tailscaleDetected: false,
  checks: const [],
  activeLocalIp: '192.168.0.105',
  gateway: '192.168.0.1',
  publicInfo: const PublicIpInfo(ip: '203.0.113.7', isp: 'Home Net'),
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 320,
}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildNetCareTheme(Brightness.dark),
      home: Scaffold(body: ListView(children: [child])),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final strings = AppStrings(false);

  test('speed uses grade each job and stay unknown before a test', () {
    expect(speedUses(null).map((use) => use.$2).toSet(), {UseLevel.unknown});
    final fast = Map.fromEntries(
      speedUses(_result(down: 90, up: 40, ping: 12, jitter: 3))
          .map((use) => MapEntry(use.$1, use.$2)),
    );
    expect(fast.values.toSet(), {UseLevel.good});
    final slow = Map.fromEntries(
      speedUses(_result(down: 8, up: 1, ping: 120, jitter: 30))
          .map((use) => MapEntry(use.$1, use.$2)),
    );
    expect(slow[SpeedUse.browse], UseLevel.good);
    expect(slow[SpeedUse.hdVideo], UseLevel.fair);
    expect(slow[SpeedUse.uhdVideo], UseLevel.poor);
    expect(slow[SpeedUse.videoCall], UseLevel.poor);
    expect(slow[SpeedUse.gaming], UseLevel.poor);
    expect(slow[SpeedUse.upload], UseLevel.poor);
    expect(oneGigabyteSeconds(80), 100);
    expect(oneGigabyteSeconds(null), isNull);
  });

  test('download times read as hours, minutes and seconds', () {
    expect(durationText(strings, 42), '42 s');
    expect(durationText(strings, 400), '6 min 40 s');
    expect(durationText(strings, 3900), '1 h 5 min');
  });

  test('netsh lists access points with dBm and frequency', () {
    final points = parseNetshNetworks(_networks);
    expect(points, hasLength(3));
    expect(points[0].ssid, 'Home 5G');
    expect(points[0].bssid, '11:22:33:44:55:66');
    expect(points[0].rssi, -54);
    expect(points[0].frequency, 5180);
    expect(points[1].frequency, 2437);
    expect(points[1].rssi, -80);
    expect(points[2].ssid, isNull);
    expect(points[2].bssid, 'aa:bb:cc:dd:ee:ff');
    expect(points[2].frequency, 5975);
  });

  test('netsh interface gives the connected channel, not a rate', () {
    final link = parseNetshInterfaces(_interfaces)!;
    expect(link.ssid, 'Home 5G');
    expect(link.bssid, '11:22:33:44:55:66');
    expect(link.frequency, 5180);
    expect(link.rssi, -54);
    expect(parseNetshInterfaces('There is no wireless interface'), isNull);
  });

  test('netsh replies are sorted into ready, no adapter and location', () {
    expect(netshState(_networks), NetshState.ok);
    expect(
      netshState('There is no wireless interface on the system.'),
      NetshState.noAdapter,
    );
    expect(
      netshState(
        'Network shell commands need location permission. '
        'ms-settings:privacy-location',
      ),
      NetshState.needsLocation,
    );
  });

  test('Windows Wi-Fi answers like the Android channel', () async {
    final wifi = WindowsWifi(
      run: (exe, args) async => ProcessResult(
        0,
        0,
        args.contains('interfaces') ? _interfaces : _networks,
        '',
      ),
    );
    final snapshot = await wifi.call('snapshot') as Map;
    expect(snapshot['wifiOn'], isTrue);
    expect(snapshot['locationOn'], isTrue);
    final nearby = await wifi.call('nearby') as Map;
    expect(nearby['frequency'], 5180);
    final networks = nearby['networks'] as List;
    expect(networks, hasLength(3));
    expect((networks.first as Map)['role'], 'connected');
    expect((networks[1] as Map)['role'], isNull);
  });

  test('Windows Wi-Fi reports no adapter when netsh is missing', () async {
    final wifi = WindowsWifi(
      run: (exe, args) async => throw const ProcessException('netsh', []),
    );
    final snapshot = await wifi.call('snapshot') as Map;
    expect(snapshot['noAdapter'], isTrue);
    expect(snapshot['wifiOn'], isFalse);
  });

  testWidgets('a short grid spreads across the row', (tester) async {
    await _pump(
      tester,
      const NcGrid(
        minWidth: 100,
        maxColumns: 2,
        children: [SizedBox(height: 10), SizedBox(height: 10)],
      ),
      width: 1000,
    );
    final sizes = tester
        .widgetList<SizedBox>(find.byType(SizedBox))
        .where((box) => box.height == 10)
        .map((box) => tester.getSize(find.byWidget(box)).width)
        .toList();
    expect(sizes, hasLength(2));
    expect(sizes.first, greaterThan(400));
  });

  testWidgets('speed uses card shows each job after a test', (tester) async {
    await _pump(
      tester,
      SpeedUsesCard(
        strings: strings,
        result: _result(down: 80, up: 30, ping: 15, jitter: 4),
      ),
    );
    expect(find.text('What this speed handles'), findsOneWidget);
    expect(find.text('4K video'), findsOneWidget);
    expect(find.text('Works well'), findsNWidgets(6));
    expect(find.text('A 1 GB file takes about 1 min 40 s'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('IP card takes a router WAN IP the user types', (tester) async {
    final saved = <String>[];
    await _pump(
      tester,
      IpTypeCard(
        strings: strings,
        snapshot: _snapshot(),
        results: const [],
        onSaveWan: (wan) async => saved.add(wan),
      ),
    );
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    await tester.enterText(field, '999.1.1.1');
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(
      find.text('Enter a valid IPv4 address, such as 103.12.34.56'),
      findsOneWidget,
    );
    await tester.enterText(field, '203.0.113.7');
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    expect(saved, ['203.0.113.7']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android Wi-Fi page shows the router guide without errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('netcare/android_diagnostics');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'snapshot') {
        return {
          'wifiOn': true,
          'location': true,
          'locationOn': true,
          'wifi': {'ssid': 'Home', 'frequency': 2437, 'rssi': -55, 'phy': 144},
          'internet': {
            'transport': 'wifi',
            'gateway': '192.168.80.1',
            'addresses': '192.168.80.5',
            'dns': '8.8.8.8',
          },
        };
      }
      return <String, Object?>{};
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AndroidNetworkPage(
            strings: strings,
            onOpenSpeedTest: () {},
            sections: const [AndroidNetworkSection.wifi],
            embedded: true,
            onRefreshNetwork: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Scrolling the list stores its offset; the guide must not read it.
    await tester.dragUntilVisible(
      find.text('Router optimize'),
      find.byType(Scrollable).first,
      const Offset(0, -300),
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
  });
}
