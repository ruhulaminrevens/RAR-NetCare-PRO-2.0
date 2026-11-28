import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/measurement.dart';

void main() {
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
