import 'dart:convert';

import 'package:material_ui/material_ui.dart' show ThemeMode, ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/isp_report.dart';
import '../models/ip_intelligence.dart';
import '../models/network_profile.dart';
import '../models/speed_test_result.dart';
import 'network_check_service.dart';

class AppPreferences {
  const AppPreferences({required this.isBangla, required this.themeMode});

  final bool isBangla;
  final ThemeMode themeMode;
}

class StorageService {
  static const _historyKey = 'speed_test_history_v1';
  static const _networkCheckKey = 'latest_network_check_v1';
  static const _profileKey = 'network_profile_v1';
  static const _banglaKey = 'is_bangla';
  static const _darkModeKey = 'dark_mode';
  static const _themeModeKey = 'theme_mode';
  static const _autoUpdateKey = 'auto_release_check';
  static const _lastPublicIpKey = 'last_public_ip_v1';
  static const _publicIpFirstSeenKey = 'public_ip_first_seen_v1';
  static const _publicIpCountKey = 'public_ip_observation_count_v1';
  static const _publicIpEverChangedKey = 'public_ip_ever_changed_v1';
  static const _ispNotesKey = 'isp_notes_v1';

  Future<AppPreferences> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    return AppPreferences(
      isBangla: prefs.getBool(_banglaKey) ?? false,
      themeMode: switch (prefs.getString(_themeModeKey)) {
        'system' => ThemeMode.system,
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ =>
          prefs.getBool(_darkModeKey) == false
              ? ThemeMode.light
              : ThemeMode.dark,
      },
    );
  }

  Future<void> saveLanguage(bool isBangla) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_banglaKey, isBangla);
  }

  Future<void> saveThemeMode(ThemeMode themeMode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, themeMode.name);
  }

  Future<bool> loadAutoUpdateCheck() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoUpdateKey) ?? true;
  }

  Future<void> saveAutoUpdateCheck(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_autoUpdateKey, enabled)) {
      throw StateError('Could not save automatic update preference');
    }
  }

  Future<List<SpeedTestResult>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_historyKey) ?? const [];
    final results = <SpeedTestResult>[];
    for (final item in raw) {
      try {
        final decoded = jsonDecode(item);
        if (decoded is Map<String, dynamic>) {
          results.add(SpeedTestResult.fromJson(decoded));
        }
      } on FormatException {
        // Skip a damaged local entry without breaking the entire history.
      } on TypeError {
        // The entry may contain a legacy or corrupted value of the wrong type.
      }
    }
    results.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return results;
  }

  Future<void> addResult(SpeedTestResult result) async {
    final history = await loadHistory();
    history.insert(0, result);
    final limited = history.take(50).map((item) => jsonEncode(item.toJson()));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_historyKey, limited.toList());
  }

  /// Replaces the saved history, newest first, keeping at most 50 tests.
  Future<void> saveHistory(List<SpeedTestResult> history) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _historyKey,
      history.take(50).map((item) => jsonEncode(item.toJson())).toList(),
    );
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  Future<NetworkCheckReport?> loadNetworkCheck() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_networkCheckKey);
    if (raw == null) return null;
    try {
      return NetworkCheckReport.fromJson(
        jsonDecode(raw) as Map<String, Object?>,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> saveNetworkCheck(NetworkCheckReport report) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      _networkCheckKey,
      jsonEncode(report.toJson()),
    );
    if (!saved) throw StateError('Could not save network check');
  }

  Future<NetworkProfile> loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profileKey);
    if (raw == null) return const NetworkProfile();
    try {
      return NetworkProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on FormatException {
      return const NetworkProfile();
    }
  }

  Future<void> saveProfile(NetworkProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, jsonEncode(profile.toJson()));
  }

  /// The person's own rating, plan speed and note for each provider, kept
  /// only on this device.
  Future<Map<String, IspNote>> loadIspNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_ispNotesKey);
    if (raw == null) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in decoded.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: IspNote.fromJson(entry.value as Map<String, dynamic>),
      };
    } on FormatException {
      return const {};
    } on TypeError {
      return const {};
    }
  }

  /// Bumped whenever an ISP note is saved, so open cards can reload.
  final ispNotesRevision = ValueNotifier<int>(0);

  /// Applies [update] to the latest saved note for [provider] and saves it,
  /// so two cards editing different fields don't overwrite each other.
  Future<IspNote> updateIspNote(
    String provider,
    IspNote Function(IspNote note) update,
  ) async {
    final notes = await loadIspNotes();
    final next = update(notes[provider] ?? const IspNote());
    await saveIspNote(provider, next);
    return next;
  }

  /// Removes the note for [provider].
  Future<void> removeIspNote(String provider) =>
      saveIspNote(provider, const IspNote());

  Future<void> saveIspNote(String provider, IspNote note) async {
    final prefs = await SharedPreferences.getInstance();
    final notes = Map<String, IspNote>.of(await loadIspNotes());
    if (note.isEmpty) {
      notes.remove(provider);
    } else {
      notes[provider] = note;
    }
    await prefs.setString(
      _ispNotesKey,
      jsonEncode({
        for (final entry in notes.entries) entry.key: entry.value.toJson(),
      }),
    );
    ispNotesRevision.value++;
  }

  Future<IpObservation?> observePublicIp(
    String? value, {
    String scope = 'default',
  }) async {
    final currentIp = value?.trim();
    if (currentIp == null || currentIp.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final normalizedScope = scope.trim().isEmpty
        ? 'default'
        : scope.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    final lastPublicIpKey = '$_lastPublicIpKey:$normalizedScope';
    final firstSeenKey = '$_publicIpFirstSeenKey:$normalizedScope';
    final countKey = '$_publicIpCountKey:$normalizedScope';
    final everChangedKey = '$_publicIpEverChangedKey:$normalizedScope';
    final now = DateTime.now();
    final previousIp = prefs.getString(lastPublicIpKey);
    final changed = previousIp != null && previousIp != currentIp;
    final everChanged = (prefs.getBool(everChangedKey) ?? false) || changed;
    final storedFirstSeen = DateTime.tryParse(
      prefs.getString(firstSeenKey) ?? '',
    );
    final firstSeen = previousIp == currentIp && storedFirstSeen != null
        ? storedFirstSeen
        : now;
    final count = previousIp == currentIp
        ? (prefs.getInt(countKey) ?? 0) + 1
        : 1;

    await Future.wait([
      prefs.setString(lastPublicIpKey, currentIp),
      prefs.setString(firstSeenKey, firstSeen.toIso8601String()),
      prefs.setInt(countKey, count),
      prefs.setBool(everChangedKey, everChanged),
    ]);
    return IpObservation(
      currentIp: currentIp,
      previousIp: changed ? previousIp : null,
      firstSeen: firstSeen,
      lastSeen: now,
      observationCount: count,
      changedSinceLastCheck: changed,
      everChanged: everChanged,
    );
  }
}
