import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/services/desktop_tray.dart';
import 'package:netcare_pro/services/live_meter.dart';
import 'package:netcare_pro/widgets/live_meter_card.dart';
import 'package:netcare_pro/widgets/tray_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('netcare/tray');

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

  testWidgets('tray panel shows speed, today and opens the full app', (
    tester,
  ) async {
    final tray = DesktopTray(channel: _channel, place: LiveMeterPlace.tray)
      ..connected = true
      ..kind = 'Ethernet'
      ..counter.down = 1024 * 1024
      ..counter.up = 1024;
    tray.counter.downRate = 2048;
    tester.view.physicalSize = const Size(360, 300);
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
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Open the full app'));
    await tester.pump();
    expect(calls.last.method, 'restore');
  });

  testWidgets('settings card on Windows offers keep-running in the tray', (
    tester,
  ) async {
    final tray = DesktopTray(channel: _channel, place: LiveMeterPlace.tray);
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
    await tester.runAsync(() => tray.turnOff());
    await tester.pumpWidget(const SizedBox());
    tray.dispose();
  });
}
