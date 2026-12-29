import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/services/desktop_tray.dart';
import 'package:netcare_pro/services/latency_probe.dart';
import 'package:netcare_pro/services/live_meter.dart';
import 'package:netcare_pro/widgets/live_meter_card.dart';
import 'package:netcare_pro/widgets/tray_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('netcare/tray');

LatencyProbe _fastProbe() =>
    LatencyProbe(connect: (_) async => const Duration(milliseconds: 23));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  var down = 0;
  var up = 0;

  setUp(() {
    calls.clear();
    down = 0;
    up = 0;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          if (call.method == 'counters') {
            return {'down': down, 'up': up, 'kind': 'Wi-Fi', 'connected': true};
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('UsageCounter gives speed, adds up today and starts at midnight', () {
    final counter = UsageCounter();
    final start = DateTime(2026, 12, 14, 23, 59, 58);
    counter.sample(10000, 5000, start);
    expect(counter.downRate, 0);
    counter.sample(
      10000 + 2 * 1024 * 1024,
      5000 + 1024,
      start.add(const Duration(seconds: 1)),
    );
    expect(counter.downRate, 2 * 1024 * 1024);
    expect(counter.upRate, 1024);
    expect(counter.day, '2026-12-14');
    expect(counter.total, 2 * 1024 * 1024 + 1024);

    // An adapter reset: the counter starts again from a small number.
    counter.sample(300, 100, start.add(const Duration(seconds: 3)));
    expect(counter.day, '2026-12-15');
    expect(counter.down, 300);
    expect(counter.up, 100);
  });

  test('trayIconText fits the speed in two short lines', () {
    expect(trayIconText(0), (top: '0.0', bottom: 'KB/s'));
    expect(trayIconText(512 * 1024), (top: '512', bottom: 'KB/s'));
    expect(trayIconText(2.4 * 1024 * 1024), (top: '2.4', bottom: 'MB/s'));
    expect(trayIconText(25 * 1024 * 1024), (top: '25', bottom: 'MB/s'));
  });

  testWidgets('tray starts on, updates the icon, and turns off', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 14, 10);
    final tray = DesktopTray(
      channel: _channel,
      place: LiveMeterPlace.tray,
      clock: () => now,
      latency: _fastProbe(),
    );
    await tester.runAsync(() => tray.init(bangla: false));
    expect(tray.enabled, isTrue);
    expect(calls.first.method, 'closeToTray');

    down = 3 * 1024 * 1024;
    up = 1024 * 1024;
    now = now.add(const Duration(seconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump();
    final update = calls.lastWhere((call) => call.method == 'update');
    final args = update.arguments as Map;
    expect(args['tip'], contains('RAR NetCare PRO'));
    expect(args['tip'], contains('Wi-Fi · Active'));
    expect(tray.linkLabel, 'Wi-Fi · Active');
    expect(args['strip'], isTrue);
    expect(args['down'], '↓ 3.00 MB/s');
    expect(args['up'], '↑ 1.00 MB/s');
    expect(args['ping'], '23 ms');
    expect(args['pingTone'], LatencyTone.good.index);
    expect(args['loss'], endsWith('loss'));
    expect(args['tip'], contains('Ping 23 ms'));

    await tester.runAsync(() => tray.setTaskbarSpeed(false));
    final off = calls.lastWhere((call) => call.method == 'update');
    expect((off.arguments as Map)['strip'], isFalse);
    expect(tray.taskbarSpeed, isFalse);

    await tester.runAsync(() => tray.turnOff());
    expect(tray.enabled, isFalse);
    expect(tray.running, isFalse);
    expect(calls.last.method, 'hide');
    tray.dispose();
  });

  test('starts with Windows by default and follows the switch', () async {
    final tray = DesktopTray(
      channel: _channel,
      place: LiveMeterPlace.tray,
      latency: _fastProbe(),
    );
    Map<Object?, Object?> lastStartup() =>
        calls.lastWhere((call) => call.method == 'startup').arguments as Map;

    await tray.init(bangla: false);
    expect(lastStartup(), {'on': true, 'force': false});
    expect(tray.startWithSystem, isTrue);

    await tray.setStartWithSystem(false);
    expect(lastStartup(), {'on': false, 'force': true});
    expect(tray.startWithSystem, isFalse);

    // Turning the meter off and on keeps the user's choice.
    await tray.turnOff();
    await tray.turnOn(bangla: false);
    expect(lastStartup(), {'on': false, 'force': false});
    tray.dispose();
  });

  test('a meter that is off never starts unseen', () async {
    SharedPreferences.setMockInitialValues({'tray_meter_on_v1': false});
    final tray = DesktopTray(
      channel: _channel,
      place: LiveMeterPlace.tray,
      latency: _fastProbe(),
    );
    await tray.init(bangla: false);
    expect(calls.map((call) => call.method), ['closeToTray', 'reveal']);
    tray.dispose();
  });

  testWidgets('tray panel shows speed, today and opens the full app', (
    tester,
  ) async {
    final tray =
        DesktopTray(
            channel: _channel,
            place: LiveMeterPlace.tray,
            latency: _fastProbe(),
          )
          ..connected = true
          ..kind = 'Ethernet'
          ..counter.down = 1024 * 1024
          ..counter.up = 1024;
    tray.counter.downRate = 2048;
    for (var i = 0; i < 3; i++) {
      await tray.latency.probe();
    }
    tester.view.physicalSize = const Size(360, 384);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: TrayPanel(tray: tray, strings: const AppStrings(false)),
      ),
    );
    expect(find.text('Ethernet · Active'), findsOneWidget);
    expect(find.text('2.00 KB/s'), findsOneWidget);
    expect(find.textContaining('1.00 MB'), findsWidgets);
    expect(find.text('Ping'), findsOneWidget);
    expect(find.text('23 ms'), findsOneWidget);
    expect(find.text('Packet loss'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Open the full app'));
    await tester.pump();
    expect(calls.last.method, 'restore');
  });

  testWidgets('settings card on Windows offers keep-running in the tray', (
    tester,
  ) async {
    final tray = DesktopTray(
      channel: _channel,
      place: LiveMeterPlace.tray,
      latency: _fastProbe(),
    );
    await tester.runAsync(() => tray.init(bangla: false));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LiveMeterCard(
              strings: const AppStrings(false),
              isBangla: false,
              meter: tray,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Show in the taskbar tray'), findsOneWidget);
    expect(find.text('Keep running in the tray when closed'), findsOneWidget);
    expect(find.text('Show speed on the taskbar next to ^'), findsOneWidget);
    expect(find.text('Start with Windows'), findsOneWidget);
    await tester.runAsync(() => tray.turnOff());
    await tester.pumpWidget(const SizedBox());
    tray.dispose();
  });
}
