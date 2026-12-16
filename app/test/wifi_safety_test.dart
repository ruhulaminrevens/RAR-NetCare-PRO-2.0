import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/screens/wifi_safety_page.dart';
import 'package:netcare_pro/services/wifi_safety_service.dart';

ProcessResult _out(String stdout) => ProcessResult(0, 0, stdout, '');

class _Probes implements SafetyProbes {
  const _Probes({
    this.captive = CheckState.ok,
    this.dns = CheckState.ok,
    this.tls = CheckState.ok,
    this.warp = false,
  });

  final CheckState captive;
  final CheckState dns;
  final CheckState tls;
  final bool? warp;

  @override
  Future<CheckState> captivePortal() async => captive;

  @override
  Future<CheckState> dnsRewrite() async => dns;

  @override
  Future<TraceResult> trace() async => TraceResult(tls, warp: warp);
}

class _FakeService extends WifiSafetyService {
  _FakeService(this.report);

  final WifiSafetyReport report;

  @override
  Future<WifiSafetyReport> check() async => report;
}

const _netsh = '''
There is 1 interface on the system:

    Name                   : Wi-Fi
    Description            : Intel(R) Wi-Fi 6 AX201 160MHz
    State                  : connected
    SSID                   : Airport Free WiFi
    BSSID                  : aa:bb:cc:dd:ee:ff
    Network type           : Infrastructure
    Radio type             : 802.11ax
    Authentication         : Open
    Cipher                 : None
''';

void main() {
  test('security names from Android, netsh and nmcli read the same', () {
    expect(WifiSecurity.parse('wpa2'), WifiSecurity.wpa2);
    expect(WifiSecurity.parse('WPA2-Personal'), WifiSecurity.wpa2);
    expect(WifiSecurity.parse('WPA3-Personal'), WifiSecurity.wpa3);
    expect(WifiSecurity.parse('WPA2-Enterprise'), WifiSecurity.enterprise);
    expect(WifiSecurity.parse('Open'), WifiSecurity.open);
    expect(WifiSecurity.parse('WEP'), WifiSecurity.wep);
    expect(WifiSecurity.parse('WPA1'), WifiSecurity.wpa);
    expect(WifiSecurity.parse('OWE'), WifiSecurity.owe);
    expect(WifiSecurity.parse(null), WifiSecurity.unknown);
    expect(WifiSecurity.open.exposed, isTrue);
    expect(WifiSecurity.owe.exposed, isFalse);
  });

  test('verdict: open Wi-Fi is a risk until a VPN or WARP covers it', () {
    const open = WifiSafetyReport(
      connection: 'wifi',
      security: WifiSecurity.open,
      captive: CheckState.ok,
      dns: CheckState.ok,
      tls: CheckState.ok,
    );
    expect(open.verdict, SafetyVerdict.risk);
    expect(open.copyWith(warp: true).verdict, SafetyVerdict.safe);
    const wpa2 = WifiSafetyReport(
      connection: 'wifi',
      security: WifiSecurity.wpa2,
      captive: CheckState.ok,
      dns: CheckState.ok,
      tls: CheckState.ok,
    );
    expect(wpa2.verdict, SafetyVerdict.safe);
    expect(
      wpa2.copyWith(captive: CheckState.problem).verdict,
      SafetyVerdict.caution,
    );
    // A login page breaks HTTPS until you sign in; that is not interception.
    expect(
      wpa2
          .copyWith(captive: CheckState.problem, tls: CheckState.problem)
          .verdict,
      SafetyVerdict.caution,
    );
    expect(wpa2.copyWith(tls: CheckState.problem).verdict, SafetyVerdict.risk);
    expect(wpa2.copyWith(dns: CheckState.problem).verdict, SafetyVerdict.risk);
    expect(
      wpa2.copyWith(dns: CheckState.problem, warp: true).verdict,
      SafetyVerdict.caution,
    );
    expect(
      const WifiSafetyReport(
        connection: 'mobileData',
        captive: CheckState.ok,
      ).verdict,
      SafetyVerdict.notWifi,
    );
    expect(
      const WifiSafetyReport(connection: 'noConnection').verdict,
      SafetyVerdict.offline,
    );
  });

  test('parsers for trace, netsh, nmcli and VPN adapters', () {
    expect(parseWarp('fl=1\nip=1.2.3.4\nwarp=on\n'), isTrue);
    expect(parseWarp('warp=plus'), isTrue);
    expect(parseWarp('warp=off'), isFalse);
    expect(parseWarp('ip=1.2.3.4'), isNull);
    final values = parseNetshInterface(_netsh);
    expect(values['SSID'], 'Airport Free WiFi');
    expect(values['BSSID'], 'aa:bb:cc:dd:ee:ff');
    expect(values['Authentication'], 'Open');
    final nm = parseNmcli('no:Other:WPA2\nyes:Cafe\\:Guest:\n');
    expect(nm?.ssid, 'Cafe:Guest');
    expect(nm?.security, WifiSecurity.open);
    expect(parseNmcli('yes:Home:WPA2 WPA3')?.security, WifiSecurity.wpa3);
    expect(
      looksLikeVpn('CloudflareWARP | Cloudflare WARP Interface Tunnel'),
      isTrue,
    );
    expect(looksLikeVpn('tun0'), isTrue);
    expect(looksLikeVpn('Wi-Fi | Intel(R) Wi-Fi 6 AX201 160MHz'), isFalse);
    expect(
      looksLikeVpn('Ethernet | Realtek PCIe GbE Family Controller'),
      isFalse,
    );
  });

  test('Windows: netsh says open, no VPN adapter, so it is a risk', () async {
    final service = WifiSafetyService(
      platform: 'windows',
      probes: const _Probes(),
      run: (exe, args) async => exe == 'netsh'
          ? _out(_netsh)
          : _out('Wi-Fi | Intel(R) Wi-Fi 6 AX201 160MHz\n'),
    );
    final report = await service.check();
    expect(report.connection, 'wifi');
    expect(report.ssid, 'Airport Free WiFi');
    expect(report.security, WifiSecurity.open);
    expect(report.vpn, isFalse);
    expect(report.verdict, SafetyVerdict.risk);
  });

  test('a hotel login page on WPA2 Wi-Fi asks for care, not alarm', () async {
    final service = WifiSafetyService(
      platform: 'windows',
      probes: const _Probes(
        captive: CheckState.problem,
        dns: CheckState.unknown,
        tls: CheckState.problem,
        warp: null,
      ),
      run: (exe, args) async => exe == 'netsh'
          ? _out(
              _netsh.replaceAll(
                'Authentication         : Open',
                'Authentication         : WPA2-Personal',
              ),
            )
          : _out(''),
    );
    final report = await service.check();
    expect(report.security, WifiSecurity.wpa2);
    expect(report.vpn, isNull);
    expect(report.verdict, SafetyVerdict.caution);
  });

  test(
    'Android: the app channel reports security, VPN and Private DNS',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('wifi_safety_test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'wifiSafety');
            return {
              'connection': 'wifi',
              'wifiConnected': true,
              'ssid': 'Station WiFi',
              'security': 'wpa2',
              'vpn': true,
              'captivePortal': false,
              'privateDns': true,
              'privateDnsServer': 'one.one.one.one',
            };
          });
      final service = WifiSafetyService(
        platform: 'android',
        channel: channel,
        probes: const _Probes(warp: null),
      );
      final report = await service.check();
      expect(report.security, WifiSecurity.wpa2);
      expect(report.vpn, isTrue);
      expect(report.privateDnsServer, 'one.one.one.one');
      expect(report.verdict, SafetyVerdict.safe);
    },
  );

  testWidgets('page shows the risk, the checks and opens free WARP', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WifiSafetyPage(
            strings: const AppStrings(false),
            platform: 'android',
            openLink: (uri) async {
              opened.add(uri);
              return true;
            },
            service: _FakeService(
              const WifiSafetyReport(
                connection: 'wifi',
                ssid: 'Airport Free WiFi',
                security: WifiSecurity.open,
                vpn: false,
                warp: false,
                privateDns: false,
                captive: CheckState.ok,
                dns: CheckState.ok,
                tls: CheckState.ok,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('At risk'), findsOneWidget);
    expect(find.textContaining('Airport Free WiFi'), findsOneWidget);
    expect(find.text('Open (no password)'), findsWidgets);
    expect(find.text('Free VPN: Cloudflare 1.1.1.1 + WARP'), findsOneWidget);
    expect(find.text('Using public Wi-Fi safely'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('safetyWarp')));
    await tester.pump();
    expect(opened.single, SafetyLinks.warpAndroid);
  });
}
