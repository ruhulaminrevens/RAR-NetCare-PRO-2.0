import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/core/app_strings.dart';

void main() {
  test('app version, VERSION file and About text agree', () {
    final release = File('../VERSION').readAsStringSync().trim();
    final pubspec = RegExp(
      r'^version:\s*([0-9.]+)\+',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(pubspec, release);
    expect(AppStrings(false).t('version'), 'Version $release');
  });
}
