import 'dart:io';

import 'package:flutter/services.dart';

/// True only in the build uploaded to Google Play (see release.yml).
const bool kPlayStoreBuild = bool.fromEnvironment('NETCARE_PLAY_STORE');

/// What Google Play says about a newer version of the app.
class PlayUpdateInfo {
  const PlayUpdateInfo({
    required this.available,
    required this.inProgress,
    required this.immediate,
  });

  factory PlayUpdateInfo.fromMap(Map<Object?, Object?> map) => PlayUpdateInfo(
    available: map['available'] == true,
    inProgress: map['inProgress'] == true,
    immediate: map['immediate'] == true,
  );

  final bool available;
  final bool inProgress;
  final bool immediate;

  bool get ready => (available || inProgress) && immediate;
}

/// Google Play's in-app update flow, through the native PlayUpdate.kt.
class PlayUpdate {
  PlayUpdate({MethodChannel? channel, bool? android, bool? playBuild})
    : _channel = channel ?? const MethodChannel('netcare/play_update'),
      _android = android ?? Platform.isAndroid,
      _playBuild = playBuild ?? kPlayStoreBuild;

  final MethodChannel _channel;
  final bool _android;
  final bool _playBuild;

  /// Whether updates should come from Google Play instead of GitHub.
  Future<bool> managesUpdates() async {
    if (!_android) return false;
    if (_playBuild) return true;
    try {
      return await _channel.invokeMethod<bool>('fromPlay') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<PlayUpdateInfo> check() async {
    final map = await _channel.invokeMapMethod<Object?, Object?>('check');
    if (map == null || map['error'] != null) {
      throw const FormatException('Google Play update check failed.');
    }
    return PlayUpdateInfo.fromMap(map);
  }

  /// Opens Google Play's full-screen update. Returns false if it can't.
  Future<bool> start() async {
    try {
      return await _channel.invokeMethod<bool>('start') ?? false;
    } on PlatformException {
      return false;
    }
  }
}
