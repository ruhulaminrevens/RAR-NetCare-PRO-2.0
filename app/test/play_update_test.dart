import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/measurement.dart';
import 'package:netcare_pro/screens/settings_page.dart';
import 'package:netcare_pro/services/play_update.dart';
import 'package:netcare_pro/services/release_update_service.dart';
import 'package:netcare_pro/services/storage_service.dart';
import 'package:netcare_pro/services/update_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('netcare/play_update');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String>[];
  var fromPlay = true;
  Map<String, Object?> info = {};
  var githubReads = 0;

  setUp(() {
    calls.clear();
    fromPlay = true;
    githubReads = 0;
    info = {'available': true, 'inProgress': false, 'immediate': true};
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call.method);
          return switch (call.method) {
            'fromPlay' => fromPlay,
            'check' => info,
            'start' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  UpdateController controller({bool playBuild = false}) => UpdateController(
    StorageService(),
    play: PlayUpdate(channel: _channel, android: true, playBuild: playBuild),
    installed: () async =>
        const InstalledRelease(ReleaseVersion(0, 9, 0), UpdatePlatform.android),
    releases: ReleaseUpdateService(
      read: (_) async {
        githubReads++;
        return [];
      },
    ),
  );

  test('a Play install asks Play, never GitHub, and opens Play once', () async {
    final updates = controller();
    addTearDown(updates.dispose);
    await updates.initialize();
    await updates.check();
    expect(updates.viaPlay, isTrue);
    expect(updates.playUpdateReady, isTrue);
    expect(updates.hasUpdate, isTrue);
    expect(updates.available, isNull);
    expect(updates.status, UpdateStatus.available);
    expect(githubReads, 0);
    // Opened by itself on app start, not again on a manual check.
    expect(calls.where((call) => call == 'start'), hasLength(1));
    expect(calls.where((call) => call == 'fromPlay'), hasLength(1));
  });

  test('an update Play already started is resumed every time', () async {
    info = {'available': false, 'inProgress': true, 'immediate': true};
    final updates = controller();
    addTearDown(updates.dispose);
    await updates.initialize();
    await updates.check();
    await updates.check();
    expect(calls.where((call) => call == 'start'), hasLength(2));
  });

  test('the Play Store build skips the installer question', () async {
    info = {'available': false, 'inProgress': false, 'immediate': true};
    final updates = controller(playBuild: true);
    addTearDown(updates.dispose);
    await updates.initialize();
    await updates.check();
    expect(calls, isNot(contains('fromPlay')));
    expect(calls, isNot(contains('start')));
    expect(updates.status, UpdateStatus.current);
    expect(updates.hasUpdate, isFalse);
  });

  test('a copy from GitHub keeps the GitHub check', () async {
    fromPlay = false;
    final updates = controller();
    addTearDown(updates.dispose);
    await updates.initialize();
    await updates.check();
    expect(updates.viaPlay, isFalse);
    expect(githubReads, 1);
    expect(calls, isNot(contains('check')));
  });

  test('automatic checks off: Play is asked only on a manual check', () async {
    SharedPreferences.setMockInitialValues({'auto_release_check': false});
    final updates = controller();
    addTearDown(updates.dispose);
    await updates.initialize();
    expect(calls, isEmpty);
    await updates.check();
    expect(updates.playUpdateReady, isTrue);
    expect(calls, isNot(contains('start')));
  });

  testWidgets('Settings offers the Google Play update', (tester) async {
    final updates = controller();
    addTearDown(updates.dispose);
    await tester.runAsync(() async {
      await updates.initialize();
      await updates.check();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            strings: const AppStrings(false),
            target: const Target.demo(),
            onChooseEndpoint: () {},
            isBangla: false,
            themeMode: ThemeMode.dark,
            onLanguageChanged: (_) {},
            onThemeModeChanged: (_) {},
            updates: updates,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Update from Google Play'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('A new version is on Google Play'), findsOneWidget);
    expect(find.text('Download update'), findsNothing);
    await tester.ensureVisible(find.text('Update from Google Play'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Update from Google Play'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    expect(calls.where((call) => call == 'start'), hasLength(2));
  });
}
