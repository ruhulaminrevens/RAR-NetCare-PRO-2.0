import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/main.dart';
import 'package:netcare_pro/measurement.dart';

void main() {
  testWidgets('mobile dashboard fits and endpoints are validated', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const NetCareApp());
    expect(find.text('Run measurement'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Change test endpoint'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Live HTTPS').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'http://test.example');
    await tester.tap(find.text('Use endpoint'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an HTTPS origin'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'https://test.example:8443',
    );
    await tester.tap(find.text('Use endpoint'));
    await tester.pumpAndSettle();
    expect(find.text('test.example'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop dashboard shows metrics side by side', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const NetCareApp());
    final test = tester.getTopLeft(find.text('Local demo'));
    final result = tester.getTopLeft(find.text('Measurement results'));
    expect(result.dx, greaterThan(test.dx));
    expect(find.text('During upload'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('origin and token validation reject unwanted request targets', () {
    expect(
      Target.parseOrigin('https://example.com:8443/').toString(),
      'https://example.com:8443',
    );
    expect(
      Target.parseOrigin('https://[::1]:443/').toString(),
      'https://[::1]',
    );
    for (final value in [
      'http://example.com',
      'https://user@example.com',
      'https://example.com/path',
      'https://example.com?x=1',
      'https://example.com/#anchor',
    ]) {
      expect(Target.parseOrigin(value), isNull, reason: value);
    }
    expect(Target.validToken('malformed\r\ntoken'), isFalse);
    expect(Target.validToken(''), isTrue);
  });

  test(
    'Dart engine measures real loopback transfers and reports stages',
    () async {
      final stages = <Stage>[];
      final result = await Measurement(const Target.demo(), stages.add).run();
      expect(result.demo, isTrue);
      expect(result.download.bytes, mib);
      expect(result.upload.bytes, mib);
      expect(result.download.value, greaterThan(0));
      expect(result.upload.value, greaterThan(0));
      expect(result.idle.successful, 7);
      expect(stages, Stage.values);
      expect(result.export(), contains('"mode": "local_demo"'));
    },
  );
}
