import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/measurement.dart';
import 'package:netcare_pro/screens/settings_page.dart';
import 'package:netcare_pro/services/release_update_service.dart';
import 'package:netcare_pro/services/storage_service.dart';
import 'package:netcare_pro/services/update_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _project = 'ruhulaminrevens/RAR-NetCare-PRO-2.0';
final _fingerprint = List.filled(64, 'a').join();

Map<String, Object?> asset(String version, String kind, {String? url}) => {
  'name': 'RAR-NetCare-PRO-$version-$kind',
  'state': 'uploaded',
  'browser_download_url':
      url ??
      'https://github.com/$_project/releases/download/v$version/RAR-NetCare-PRO-$version-$kind',
};

Map<String, Object?> release(
  String version,
  List<Map<String, Object?>> assets, {
  bool draft = false,
}) => {
  'tag_name': 'v$version',
  'draft': draft,
  'prerelease': true,
  'assets': assets,
};

void main() {
  testWidgets('Settings manual check exposes the matching download', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'auto_release_check': false});
    final updates = UpdateController(
      StorageService(),
      installed: () async => const InstalledRelease(
        ReleaseVersion(0, 7, 0),
        UpdatePlatform.windows,
      ),
      releases: ReleaseUpdateService(
        read: (_) async => [
          release('0.8.0', [asset('0.8.0', 'windows-x64-setup.exe')]),
        ],
      ),
    );
    addTearDown(updates.dispose);
    await updates.initialize();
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
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('v0.8.0'), findsOneWidget);
    expect(find.text('Download update'), findsOneWidget);
  });

  test(
    'looks through prereleases for the newest matching Windows installer',
    () async {
      final service = ReleaseUpdateService(
        read: (_) async => [
          release('0.9.0', [asset('0.9.0', 'windows-x64-setup.exe')]),
          release('0.10.0', [asset('0.10.0', 'windows-x64-setup.exe')]),
          release('0.11.0', [asset('0.11.0', 'android-release.apk')]),
          release('0.12.0', [
            asset(
              '0.12.0',
              'windows-x64-setup.exe',
              url: 'https://example.com/other.exe',
            ),
          ]),
          release('0.13.0', [
            asset('0.13.0', 'windows-x64-setup.exe'),
          ], draft: true),
        ],
      );
      final update = await service.check(
        const InstalledRelease(ReleaseVersion(0, 7, 0), UpdatePlatform.windows),
      );
      expect(update?.version.toString(), '0.10.0');
      expect(update?.canDownloadUpdate, true);
      expect(update?.prerelease, true);
      expect(update?.download.host, 'github.com');
      expect(
        await service.check(
          const InstalledRelease(
            ReleaseVersion(0, 10, 0),
            UpdatePlatform.windows,
          ),
        ),
        isNull,
      );
    },
  );

  test(
    'an APK update requires matching Android package and certificate evidence',
    () async {
      final manifest = {
        'version': '0.8.0',
        'package': androidQaId,
        'apk': 'RAR-NetCare-PRO-0.8.0-android-qa.apk',
        'certificateSha256': _fingerprint,
      };
      final service = ReleaseUpdateService(
        read: (url) async {
          if (url.path.endsWith('.json')) return manifest;
          return [
            release('0.9.0', [asset('0.9.0', 'android-release.apk')]),
            release('0.8.0', [
              asset('0.8.0', 'android-qa.apk'),
              asset('0.8.0', 'android-signing.json'),
            ]),
          ];
        },
      );
      final qa = InstalledRelease(
        const ReleaseVersion(0, 7, 0),
        UpdatePlatform.androidQa,
        androidFingerprint: _fingerprint,
      );
      final first = await service.check(qa);
      expect(first?.version.toString(), '0.8.0');
      expect(first?.signing, SigningCompatibility.matching);
      expect(first?.canDownloadUpdate, true);
      manifest['certificateSha256'] = List.filled(64, 'b').join();
      final second = await service.check(qa);
      expect(second?.signing, SigningCompatibility.different);
      expect(second?.canDownloadUpdate, false);
      manifest['apk'] = 'different.apk';
      expect((await service.check(qa))?.signing, SigningCompatibility.unknown);
    },
  );

  test('an opt-out persists and manual checks still work', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.saveAutoUpdateCheck(false);
    var readCount = 0;
    final updates = UpdateController(
      storage,
      installed: () async => const InstalledRelease(
        ReleaseVersion(0, 7, 0),
        UpdatePlatform.windows,
      ),
      releases: ReleaseUpdateService(
        read: (_) async {
          readCount++;
          return [];
        },
      ),
    );
    addTearDown(updates.dispose);
    await updates.initialize();
    updates.resumed();
    expect(readCount, 0);
    await updates.check();
    expect(readCount, 1);
    expect(updates.status, UpdateStatus.current);
  });

  test(
    'startup and early resume share a check while manual refresh can retry',
    () async {
      SharedPreferences.setMockInitialValues({});
      var readCount = 0;
      final updates = UpdateController(
        StorageService(),
        now: () => DateTime.utc(2026, 12, 12, 12),
        installed: () async => const InstalledRelease(
          ReleaseVersion(0, 7, 0),
          UpdatePlatform.windows,
        ),
        releases: ReleaseUpdateService(
          read: (_) async {
            readCount++;
            if (readCount == 1) throw const FormatException();
            return [
              release('0.8.0', [asset('0.8.0', 'windows-x64-setup.exe')]),
            ];
          },
        ),
      );
      addTearDown(updates.dispose);
      await updates.initialize();
      await updates.check();
      updates.resumed();
      expect(readCount, 1);
      expect(updates.status, UpdateStatus.failed);
      await updates.check();
      expect(readCount, 2);
      expect(updates.status, UpdateStatus.available);
    },
  );

  test(
    'when the API refuses, the releases feed finds the newest real file',
    () async {
      final probed = <String>[];
      final service = ReleaseUpdateService(
        read: (_) async => throw const ReleaseHttpException(403),
        feed: () async => ['v0.9.2', 'v0.10.0', 'v0.11.0', 'beta', 'v0.6.0'],
        probe: (url) async {
          probed.add(url.pathSegments.last);
          return !url.path.contains('0.11.0');
        },
      );
      final update = await service.check(
        const InstalledRelease(ReleaseVersion(0, 9, 1), UpdatePlatform.windows),
      );
      expect(update?.version.toString(), '0.10.0');
      expect(
        update?.download.toString(),
        'https://github.com/$_project/releases/download/v0.10.0/'
        'RAR-NetCare-PRO-0.10.0-windows-x64-setup.exe',
      );
      expect(update?.canDownloadUpdate, true);
      expect(probed.first, 'RAR-NetCare-PRO-0.11.0-windows-x64-setup.exe');
      expect(
        await ReleaseUpdateService(
          read: (_) async => throw const ReleaseHttpException(429),
          feed: () async => ['v0.9.1'],
          probe: (_) async => true,
        ).check(
          const InstalledRelease(
            ReleaseVersion(0, 9, 1),
            UpdatePlatform.windows,
          ),
        ),
        isNull,
      );
      expect(const ReleaseHttpException(403).limited, true);
      expect(const ReleaseHttpException(500).limited, false);
    },
  );

  test('the feed keeps the Android signing check', () async {
    final manifest = {
      'version': '0.10.0',
      'package': androidQaId,
      'apk': 'RAR-NetCare-PRO-0.10.0-android-qa.apk',
      'certificateSha256': _fingerprint,
    };
    final service = ReleaseUpdateService(
      read: (url) async {
        if (url.path.endsWith('.json')) return manifest;
        throw const ReleaseHttpException(403);
      },
      feed: () async => ['v0.10.0'],
      probe: (_) async => true,
    );
    final update = await service.check(
      InstalledRelease(
        const ReleaseVersion(0, 9, 1),
        UpdatePlatform.androidQa,
        androidFingerprint: _fingerprint,
      ),
    );
    expect(update?.signing, SigningCompatibility.matching);
  });
}
