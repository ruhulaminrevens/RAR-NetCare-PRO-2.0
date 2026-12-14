import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/channel_planner.dart';
import 'package:netcare_pro/core/network_labels.dart';
import 'package:netcare_pro/core/router_advice.dart';
import 'package:netcare_pro/design/nc_theme.dart';
import 'package:netcare_pro/models/ip_intelligence.dart';
import 'package:netcare_pro/models/network_profile.dart';
import 'package:netcare_pro/models/speed_test_result.dart';
import 'package:netcare_pro/services/router_wan_service.dart';
import 'package:netcare_pro/widgets/ip_type_card.dart';
import 'package:netcare_pro/widgets/netcare_widgets.dart';
import 'package:netcare_pro/widgets/router_guide.dart';

NetworkSnapshot _snapshot({
  String publicIp = '203.0.113.7',
  String? wan,
  bool fromRouter = false,
  IpObservation? observation,
  List<String> local = const ['192.168.0.105'],
  List<ConnectionKind> kinds = const [ConnectionKind.wifi],
  String? routerName,
}) => NetworkSnapshot(
  timestamp: DateTime(2026, 12, 14),
  internetAvailable: true,
  localAddresses: local,
  connectionKinds: kinds,
  dnsLatencyMs: 90,
  tailscaleDetected: false,
  checks: const [],
  activeLocalIp: '192.168.0.105',
  gateway: '192.168.0.1',
  routerWanIp: wan,
  routerWanFromRouter: fromRouter,
  routerName: routerName,
  publicInfo: PublicIpInfo(ip: publicIp, isp: 'Home Net'),
  ipObservation: observation,
);

IpObservation _seen(int count, {bool changed = false}) => IpObservation(
  currentIp: '203.0.113.7',
  firstSeen: DateTime(2026, 12, 1),
  lastSeen: DateTime(2026, 12, 14),
  observationCount: count,
  changedSinceLastCheck: false,
  everChanged: changed,
);

void main() {
  final strings = AppStrings(false);

  test('MB/s is Mbps divided by eight', () {
    expect(megabytesPerSecond(75.2), '≈ 9.4 MB/s');
    expect(megabytesPerSecond(100.6), '≈ 12.6 MB/s');
    expect(megabytesPerSecond(940), '≈ 118 MB/s');
    expect(megabytesPerSecond(null), '—');
  });

  test('NAT-PMP reply gives the external address', () {
    final reply = Uint8List.fromList([
      0, 128, 0, 0, 0, 0, 1, 44, 100, 70, 12, 9, //
    ]);
    expect(parseNatPmpExternalAddress(reply), '100.70.12.9');
    final failed = Uint8List.fromList([0, 128, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(parseNatPmpExternalAddress(failed), isNull);
    expect(parseNatPmpExternalAddress(Uint8List(4)), isNull);
  });

  test('SSDP location is only trusted from the gateway', () {
    const reply =
        'HTTP/1.1 200 OK\r\nST: urn:schemas-upnp-org:device:'
        'InternetGatewayDevice:1\r\nLOCATION: http://192.168.0.1:1900/igd.xml'
        '\r\n\r\n';
    expect(
      parseSsdpLocation(reply, gateway: '192.168.0.1'),
      Uri.parse('http://192.168.0.1:1900/igd.xml'),
    );
    expect(parseSsdpLocation(reply, gateway: '192.168.1.1'), isNull);
  });

  test('UPnP description gives the model and the WAN service', () {
    const xml = '''<?xml version="1.0"?>
<root><device>
<friendlyName>Archer C6</friendlyName>
<manufacturer>TP-Link</manufacturer>
<modelName>Archer C6</modelName><modelNumber>3.0</modelNumber>
<deviceList><device><serviceList><service>
<serviceType>urn:schemas-upnp-org:service:WANIPConnection:1</serviceType>
<controlURL>/ipc</controlURL>
</service></serviceList></device></deviceList>
</device></root>''';
    final base = Uri.parse('http://192.168.0.1:1900/igd.xml');
    final info = routerFromDescription(xml)!;
    expect(info.name, 'TP-Link Archer C6 3.0');
    expect(info.isTpLink, isTrue);
    final service = findWanIpService(xml, base)!;
    expect(service.controlUrl, Uri.parse('http://192.168.0.1:1900/ipc'));
    expect(
      parseSoapExternalAddress(
        '<s:Envelope><s:Body><u:GetExternalIPAddressResponse>'
        '<NewExternalIPAddress>100.64.3.20</NewExternalIPAddress>'
        '</u:GetExternalIPAddressResponse></s:Body></s:Envelope>',
      ),
      '100.64.3.20',
    );
    final elsewhere = findWanIpService(
      xml.replaceFirst('/ipc', 'http://198.51.100.1/ipc'),
      base,
    );
    expect(elsewhere, isNull);
  });

  test('admin page names the router', () {
    final realm = routerFromAdminPage(
      'HTTP/1.1 401 Unauthorized\r\n'
      'WWW-Authenticate: Basic realm="TP-LINK Wireless N Router WR840N"\r\n\r\n',
    )!;
    expect(realm.name, 'TP-Link WR840N');
    final title = routerFromAdminPage(
      'HTTP/1.1 200 OK\r\n\r\n<html><title>Archer AX23</title></html>',
    )!;
    expect(title.name, 'TP-Link Archer AX23');
    expect(
      routerFromAdminPage('HTTP/1.1 200 OK\r\n\r\n<title>Login</title>'),
      isNull,
    );
  });

  test('IP verdict separates dedicated, dynamic and shared lines', () {
    expect(
      ipVerdict(_snapshot(wan: '203.0.113.7', observation: _seen(6))),
      IpVerdict.dedicated,
    );
    expect(
      ipVerdict(
        _snapshot(wan: '203.0.113.7', observation: _seen(6, changed: true)),
      ),
      IpVerdict.publicDynamic,
    );
    expect(ipVerdict(_snapshot(wan: '100.70.1.2')), IpVerdict.shared);
    expect(ipVerdict(_snapshot()), IpVerdict.unknown);
    expect(
      ipVerdict(_snapshot(kinds: const [ConnectionKind.mobile])),
      IpVerdict.mobile,
    );
  });

  test('global IPv6 is told apart from link-local', () {
    expect(_snapshot(local: const ['fe80::1']).hasGlobalIpv6, isFalse);
    expect(_snapshot(local: const ['2404:1c40::5']).hasGlobalIpv6, isTrue);
  });

  test('router tips put fixes first and give values', () {
    final advice = planChannels('2.4 GHz', const [
      ChannelSignal(channel: 6, rssi: -45),
      ChannelSignal(channel: 6, rssi: -50),
      ChannelSignal(channel: 6, rssi: -55),
      ChannelSignal(channel: 6, rssi: -40, connected: true),
    ], currentChannel: 6);
    final tips = routerTips(
      RouterFacts(
        onWifi: true,
        band: '2.4 GHz',
        channel: 6,
        rssi: -50,
        channelAdvice: advice,
        dnsMs: 95,
        ipAccess: IpAccessType.cgnatConfirmed,
      ),
    );
    final ids = tips.map((tip) => tip.id).toList();
    expect(ids.first, 'channel');
    expect(tips.first.setting, isNot('6'));
    expect(ids, containsAll(['use5g', 'width24', 'dns', 'ipv6Off', 'cgnat']));
    expect(ids.indexOf('use5g'), lessThan(ids.indexOf('security')));
    for (final tip in tips) {
      expect(strings.t('rt_${tip.id}_title'), isNot('rt_${tip.id}_title'));
      expect(strings.t('rt_${tip.id}_body'), isNot('rt_${tip.id}_body'));
      if (tip.hasWhere) {
        expect(strings.t('rt_${tip.id}_where'), isNot('rt_${tip.id}_where'));
      }
    }
    expect(
      routerTips(const RouterFacts(hasIpv6: true)).map((tip) => tip.id),
      contains('ipv6On'),
    );
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(320, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNetCareTheme(Brightness.dark),
        home: Scaffold(body: ListView(children: [child])),
      ),
    );
  }

  testWidgets('IP card explains a shared line at 320 px', (tester) async {
    await pump(
      tester,
      IpTypeCard(
        strings: strings,
        snapshot: _snapshot(
          wan: '100.70.1.2',
          fromRouter: true,
          routerName: 'TP-Link Archer C6',
        ),
        results: [
          for (final down in const [20.0, 21.0, 19.0, 8.0])
            SpeedTestResult(
              timestamp: DateTime(2026, 12, 13),
              downloadMbps: down,
              uploadMbps: null,
              pingMs: null,
              jitterMs: null,
              mode: 'test',
            ),
        ],
      ),
    );
    expect(find.text('Shared IP (CGNAT)'), findsOneWidget);
    expect(find.text('100.70.1.2'), findsOneWidget);
    expect(find.text('read from router'), findsOneWidget);
    expect(find.text('75% of tests near average'), findsOneWidget);
    expect(find.text('Router: TP-Link Archer C6'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('optimize button checks, then lists router settings', (
    tester,
  ) async {
    var analyzed = 0;
    final opened = <Uri>[];
    await pump(
      tester,
      RouterGuideCard(
        strings: strings,
        gateway: '192.168.0.1',
        routerName: 'TP-Link Archer C6',
        tpLink: true,
        facts: const RouterFacts(
          onWifi: true,
          band: '2.4 GHz',
          channel: 6,
          rssi: -50,
          dnsMs: 95,
        ),
        onAnalyze: () async => analyzed++,
        openUrl: (uri) async {
          opened.add(uri);
          return true;
        },
      ),
    );
    expect(find.text('Use 5 GHz'), findsNothing);
    await tester.tap(find.text('Optimize'));
    await tester.pumpAndSettle();
    expect(analyzed, 1);
    expect(find.text('Use 5 GHz'), findsOneWidget);
    expect(find.text('Set to: 1.1.1.1, 8.8.8.8'), findsOneWidget);
    expect(find.textContaining('TP-Link: Advanced › Network'), findsOneWidget);
    await tester.tap(find.text('Open admin page'));
    expect(opened.single, Uri.parse('http://192.168.0.1/'));
    expect(tester.takeException(), isNull);
  });
}
