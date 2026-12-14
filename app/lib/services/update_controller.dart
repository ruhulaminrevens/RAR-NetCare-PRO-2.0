import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'play_update.dart';
import 'release_update_service.dart';
import 'storage_service.dart';

enum UpdateStatus { idle, checking, current, available, failed, unsupported }

class UpdateController extends ChangeNotifier {
  UpdateController(
    this._storage, {
    ReleaseUpdateService? releases,
    PlayUpdate? play,
    Future<InstalledRelease?> Function()? installed,
    DateTime Function()? now,
  }) : _releases = releases ?? ReleaseUpdateService(),
       _play = play ?? PlayUpdate(),
       _readInstalled = installed ?? _installedFromPlatform,
       _now = now ?? DateTime.now;

  final StorageService _storage;
  final ReleaseUpdateService _releases;
  final PlayUpdate _play;
  final Future<InstalledRelease?> Function() _readInstalled;
  final DateTime Function() _now;
  static const _resumeDelay = Duration(minutes: 15);
  static const _androidChannel = MethodChannel('netcare/android_diagnostics');

  bool _disposed = false;
  bool _initialized = false;
  bool _auto = true;
  bool _savingPreference = false;
  DateTime? _lastCheck;
  Future<InstalledRelease?>? _installation;
  Future<void>? _inFlight;
  UpdateStatus _status = UpdateStatus.idle;
  InstalledRelease? _installed;
  ReleaseUpdate? _available;
  Future<bool>? _viaPlayCheck;
  bool _viaPlay = false;
  bool _playReady = false;
  bool _playOpenedOnce = false;

  bool get auto => _auto;
  bool get canEditPreference => _initialized && !_savingPreference;
  UpdateStatus get status => _status;
  InstalledRelease? get installed => _installed;
  ReleaseUpdate? get available => _available;

  /// Google Play installed this copy, so updates come only from Play.
  bool get viaPlay => _viaPlay;

  /// Google Play has a newer version ready to install.
  bool get playUpdateReady => _playReady;

  /// Something newer exists, from GitHub or from Google Play.
  bool get hasUpdate => _available != null || _playReady;

  Future<void> initialize() async {
    try {
      _auto = await _storage.loadAutoUpdateCheck();
    } on Exception {
      // The default is still available if the local preference cannot be read.
    }
    if (_disposed) return;
    _initialized = true;
    _notify();
    if (_auto && _lastCheck == null) unawaited(_check(opening: true));
  }

  void resumed() {
    final lastCheck = _lastCheck;
    if (!_initialized || !_auto || _disposed) return;
    if (lastCheck == null || _now().difference(lastCheck) >= _resumeDelay) {
      unawaited(_check(opening: true));
    }
  }

  Future<bool> setAutomatic(bool enabled) async {
    if (!canEditPreference || _disposed) return false;
    _savingPreference = true;
    _notify();
    try {
      await _storage.saveAutoUpdateCheck(enabled);
      if (_disposed) return false;
      _auto = enabled;
      if (enabled && _initialized) unawaited(check());
      return true;
    } on Exception {
      return false;
    } on StateError {
      return false;
    } finally {
      _savingPreference = false;
      _notify();
    }
  }

  Future<void> check() => _check();

  Future<void> _check({bool opening = false}) {
    if (_disposed) return Future.value();
    return _inFlight ??= _run(opening: opening)
        .whenComplete(() => _inFlight = null);
  }

  /// Opens Google Play's update screen. Returns false if Play can't.
  Future<bool> updateFromPlay() => _play.start();

  Future<void> _run({required bool opening}) async {
    _status = UpdateStatus.checking;
    _lastCheck = _now();
    _notify();
    try {
      _viaPlay = await (_viaPlayCheck ??= _play.managesUpdates());
      if (_disposed) return;
      if (_viaPlay) {
        await _checkPlay(opening: opening);
        return;
      }
      final installation = await (_installation ??= _readInstalled());
      if (_disposed) return;
      _installed = installation;
      if (installation == null) {
        _status = UpdateStatus.unsupported;
        return;
      }
      final update = await _releases.check(installation);
      if (_disposed) return;
      _available = update;
      _status = update == null ? UpdateStatus.current : UpdateStatus.available;
    } on Exception {
      _status = UpdateStatus.failed;
      if (_installed == null) _installation = null;
    } finally {
      _notify();
    }
  }

  Future<void> _checkPlay({required bool opening}) async {
    final installation = await (_installation ??= _readInstalled());
    if (_disposed) return;
    _installed = installation;
    _available = null;
    final info = await _play.check();
    if (_disposed) return;
    _playReady = info.ready;
    _status = info.available || info.inProgress
        ? UpdateStatus.available
        : UpdateStatus.current;
    // Play asks an app to resume an update it started. Otherwise the update
    // screen opens by itself once per app start, while automatic checks are on.
    if (info.ready && (info.inProgress || (opening && !_playOpenedOnce))) {
      _playOpenedOnce = true;
      await _play.start();
    }
  }

  Future<bool> open(ReleaseUpdate update, {required bool download}) async {
    final uri = download && update.canDownloadUpdate
        ? update.download
        : update.page;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      return false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static Future<InstalledRelease?> _installedFromPlatform() async {
    if (!Platform.isWindows && !Platform.isAndroid) return null;
    final info = await PackageInfo.fromPlatform();
    final version = ReleaseVersion.parse(info.version);
    if (version == null)
      throw const FormatException('Invalid installed version.');
    if (Platform.isWindows)
      return InstalledRelease(version, UpdatePlatform.windows);
    final platform = switch (info.packageName) {
      androidReleaseId => UpdatePlatform.android,
      androidQaId => UpdatePlatform.androidQa,
      _ => null,
    };
    if (platform == null) return null;

    String? fingerprint;
    try {
      fingerprint = await _androidChannel.invokeMethod<String>(
        'installedSigningFingerprint',
      );
    } on Exception {
      // The release page remains available without a verified signing match.
    }
    return InstalledRelease(version, platform, androidFingerprint: fingerprint);
  }
}
