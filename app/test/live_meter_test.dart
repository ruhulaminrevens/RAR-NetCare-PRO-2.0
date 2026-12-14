import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/services/live_meter.dart';
import 'package:netcare_pro/widgets/live_meter_card.dart';

const _channel = MethodChannel('netcare/live_meter');

/// A stand-in for the phone side: records calls and keeps its own state.
class _FakePhone {
  bool enabled = false;
  bool notifications = true;
  final calls = <MethodCall>[];

  Future<Object?> handle(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'start':
        enabled = true;
        return true;
      case 'stop':
        enabled = false;
        return null;
      case 'status':
        return {
          'enabled': enabled,
          'running': enabled,
          'notifications': notifications,
          'down': 1536,
          'up': 512,
        };
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePhone phone;

  setUp(() {
    phone = _FakePhone();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, phone.handle);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('liveBytes uses short, readable sizes', () {
    expect(liveBytes(0), '0 B');
    expect(liveBytes(999), '999 B');
    expect(liveBytes(1536), '1.50 KB');
    expect(liveBytes(15 * 1024 * 1024), '15.0 MB');
    expect(liveBytes(1.5 * 1024 * 1024 * 1024), '1.50 GB');
  });

  test('LiveUsage reads the phone map and adds up today', () {
    final usage = LiveUsage.fromMap({
      'enabled': true,
      'running': true,
      'notifications': false,
      'down': 3000,
      'up': 1000,
    });
    expect(usage.enabled, isTrue);
    expect(usage.notificationsAllowed, isFalse);
    expect(usage.total, 4000);
  });

  test('turnOn asks for notifications, starts in the app language', () async {
    final meter = LiveMeter(
      channel: _channel,
      place: LiveMeterPlace.notification,
    );
    final usage = await meter.turnOn(bangla: true);
    expect(phone.calls.map((call) => call.method), [
      'requestNotifications',
      'start',
      'status',
    ]);
    expect(phone.calls[1].arguments, {'bangla': true});
    expect(usage?.enabled, isTrue);
    final off = await meter.turnOff();
    expect(off?.enabled, isFalse);
  });

  test('an unsupported device never calls the phone side', () async {
    final meter = LiveMeter(channel: _channel, place: LiveMeterPlace.none);
    expect(meter.supported, isFalse);
    expect(await meter.status(), isNull);
    expect(await meter.turnOn(bangla: false), isNull);
    await meter.setLanguage(true);
    expect(phone.calls, isEmpty);
  });

  testWidgets('settings card turns the meter on and shows today', (
    tester,
  ) async {
    final meter = LiveMeter(
      channel: _channel,
      place: LiveMeterPlace.notification,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LiveMeterCard(
              strings: const AppStrings(false),
              isBangla: false,
              meter: meter,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Live speed meter'), findsOneWidget);
    expect(find.text('2.00 KB'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(phone.enabled, isTrue);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    expect(find.text('Turn on notifications'), findsNothing);

    phone.notifications = false;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Turn on notifications'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
