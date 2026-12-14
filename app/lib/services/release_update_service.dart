import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const _repository = 'ruhulaminrevens/RAR-NetCare-PRO-2.0';
const androidReleaseId = 'com.ruhulaminrevens.netcare_pro';
const androidQaId = '$androidReleaseId.qa';

enum UpdatePlatform {
  windows('windows-x64-setup.exe'),
  android('android-release.apk', androidReleaseId),
  androidQa('android-qa.apk', androidQaId);

  const UpdatePlatform(this.suffix, [this.androidPackage]);
  final String suffix;
  final String? androidPackage;
}

enum SigningCompatibility { notApplicable, matching, different, unknown }

class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(this.major, this.minor, this.patch);

  static final _format = RegExp(
    r'^v?(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})$',
  );

  static ReleaseVersion? parse(String value) {
    final match = _format.firstMatch(value.trim());
    if (match == null) return null;
    return ReleaseVersion(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
  }

  final int major;
  final int minor;
  final int patch;

  @override
  int compareTo(ReleaseVersion other) {
    final byMajor = major.compareTo(other.major);
    if (byMajor != 0) return byMajor;
    final byMinor = minor.compareTo(other.minor);
    return byMinor == 0 ? patch.compareTo(other.patch) : byMinor;
  }

  @override
  String toString() => '$major.$minor.$patch';
}

class InstalledRelease {
  const InstalledRelease(
    this.version,
    this.platform, {
    this.androidFingerprint,
  });
  final ReleaseVersion version;
  final UpdatePlatform platform;
  final String? androidFingerprint;
}

class ReleaseUpdate {
  const ReleaseUpdate({
    required this.version,
    required this.platform,
    required this.prerelease,
    required this.page,
    required this.download,
    required this.signing,
  });

  final ReleaseVersion version;
  final UpdatePlatform platform;
  final bool prerelease;
  final Uri page;
  final Uri download;
  final SigningCompatibility signing;

  bool get canDownloadUpdate =>
      signing == SigningCompatibility.notApplicable ||
      signing == SigningCompatibility.matching;
}

typedef ReleaseJsonReader = Future<Object?> Function(Uri uri);

/// Release tags from GitHub's public releases feed, newest first.
typedef ReleaseFeedReader = Future<List<String>> Function();

/// Whether a release file can be downloaded from this address.
typedef ReleaseProbe = Future<bool> Function(Uri uri);

/// GitHub answered with a status other than 200.
class ReleaseHttpException implements Exception {
  const ReleaseHttpException(this.status);
  final int status;

  /// GitHub's API allows 60 requests an hour for each internet address, and
  /// many homes can share one address behind the same ISP.
  bool get limited => status == 403 || status == 429;

  @override
  String toString() => 'Release request failed ($status).';
}

class ReleaseUpdateService {
  /// With no [read], the real GitHub API is used, retried once, and GitHub's
  /// public releases feed takes over when the API refuses or fails. A test
  /// that passes [read] gets the feed only if it also passes [feed].
  ReleaseUpdateService({
    ReleaseJsonReader? read,
    ReleaseFeedReader? feed,
    ReleaseProbe? probe,
  }) : _read = read ?? _readJsonRetrying,
       _feed = feed ?? (read == null ? _readFeed : null),
       _probe = probe ?? _exists;

  final ReleaseJsonReader _read;
  final ReleaseFeedReader? _feed;
  final ReleaseProbe _probe;
  static final _list = Uri.https(
    'api.github.com',
    '/repos/$_repository/releases',
    {'per_page': '15'},
  );
  static final _fingerprint = RegExp(r'^[0-9a-f]{64}$');

  Future<ReleaseUpdate?> check(InstalledRelease installed) async {
    final Object? body;
    try {
      body = await _read(_list);
    } on Exception {
      final feed = _feed;
      if (feed == null) rethrow;
      return _fromFeed(installed, feed);
    }
    if (body is! List) throw const FormatException('Expected a release list.');
    ReleaseVersion? newest;
    String? newestTag;
    Uri? download;
    Uri? signingMetadata;
    var prerelease = false;

    for (final release in body) {
      if (release is! Map<String, Object?> || release['draft'] != false)
        continue;
      final rawTag = release['tag_name'];
      if (rawTag is! String) continue;
      final version = ReleaseVersion.parse(rawTag);
      // Only published tags using the repository's version naming are trusted.
      if (version == null ||
          rawTag != 'v$version' ||
          version.compareTo(installed.version) <= 0 ||
          (newest != null && version.compareTo(newest) <= 0)) {
        continue;
      }

      final file = 'RAR-NetCare-PRO-$version-${installed.platform.suffix}';
      final apkOrInstaller = _assetUrl(release, rawTag, file);
      if (apkOrInstaller == null) continue;
      newest = version;
      newestTag = rawTag;
      download = apkOrInstaller;
      prerelease = release['prerelease'] == true;
      signingMetadata = _assetUrl(
        release,
        rawTag,
        'RAR-NetCare-PRO-$version-android-signing.json',
      );
    }

    if (newest == null || newestTag == null || download == null) return null;
    final signing = await _signing(
      installed,
      signingMetadata,
      newest,
      download.pathSegments.last,
    );
    return ReleaseUpdate(
      version: newest,
      platform: installed.platform,
      prerelease: prerelease,
      page: Uri.https('github.com', '/$_repository/releases/tag/$newestTag'),
      download: download,
      signing: signing,
    );
  }

  /// The same choice as [check], from the releases feed: the feed has no
  /// file list, so each file is checked at its download address instead.
  Future<ReleaseUpdate?> _fromFeed(
    InstalledRelease installed,
    ReleaseFeedReader feed,
  ) async {
    final versions = <ReleaseVersion>[];
    for (final tag in await feed()) {
      final version = ReleaseVersion.parse(tag);
      if (version == null ||
          tag != 'v$version' ||
          version.compareTo(installed.version) <= 0) {
        continue;
      }
      versions.add(version);
    }
    versions.sort((a, b) => b.compareTo(a));
    for (final version in versions.take(5)) {
      final tag = 'v$version';
      final file = _download(
        tag,
        'RAR-NetCare-PRO-$version-${installed.platform.suffix}',
      );
      if (!await _probe(file)) continue;
      Uri? signingMetadata;
      if (installed.platform.androidPackage != null) {
        final metadata = _download(
          tag,
          'RAR-NetCare-PRO-$version-android-signing.json',
        );
        if (await _probe(metadata)) signingMetadata = metadata;
      }
      final signing = await _signing(
        installed,
        signingMetadata,
        version,
        file.pathSegments.last,
      );
      return ReleaseUpdate(
        version: version,
        platform: installed.platform,
        prerelease: false,
        page: Uri.https('github.com', '/$_repository/releases/tag/$tag'),
        download: file,
        signing: signing,
      );
    }
    return null;
  }

  static Uri _download(String tag, String name) =>
      Uri.https('github.com', '/$_repository/releases/download/$tag/$name');

  static Uri? _assetUrl(Map<String, Object?> release, String tag, String name) {
    final assets = release['assets'];
    if (assets is! List) return null;
    final expected = _download(tag, name);
    for (final asset in assets) {
      if (asset is Map<String, Object?> &&
          asset['name'] == name &&
          asset['state'] == 'uploaded' &&
          asset['browser_download_url'] == expected.toString()) {
        return expected;
      }
    }
    return null;
  }

  Future<SigningCompatibility> _signing(
    InstalledRelease installed,
    Uri? metadata,
    ReleaseVersion version,
    String apk,
  ) async {
    final applicationId = installed.platform.androidPackage;
    if (applicationId == null) return SigningCompatibility.notApplicable;
    final installedFingerprint = installed.androidFingerprint?.toLowerCase();
    if (metadata == null ||
        installedFingerprint == null ||
        !_fingerprint.hasMatch(installedFingerprint)) {
      return SigningCompatibility.unknown;
    }
    try {
      final body = await _read(metadata);
      if (body is! Map<String, Object?> ||
          body['version'] != version.toString() ||
          body['package'] != applicationId ||
          body['apk'] != apk) {
        return SigningCompatibility.unknown;
      }
      final offeredFingerprint = body['certificateSha256'];
      if (offeredFingerprint is! String ||
          !_fingerprint.hasMatch(offeredFingerprint.toLowerCase())) {
        return SigningCompatibility.unknown;
      }
      return installedFingerprint == offeredFingerprint.toLowerCase()
          ? SigningCompatibility.matching
          : SigningCompatibility.different;
    } on Exception {
      return SigningCompatibility.unknown;
    }
  }

  static const _connectTimeout = Duration(seconds: 10);
  static const _timeout = Duration(seconds: 20);
  static const _maxBytes = 3 * 1024 * 1024;
  static const _hosts = {
    'api.github.com',
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
  };
  static final _feedUri = Uri.https(
    'github.com',
    '/$_repository/releases.atom',
  );
  static final _feedTag = RegExp(
    'href="https://github\\.com/${RegExp.escape(_repository)}/releases/tag/([^"/?#]+)"',
  );

  static void _checkAddress(Uri uri) {
    if (uri.scheme != 'https' ||
        !_hosts.contains(uri.host) ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443) {
      throw const FormatException('Untrusted release address.');
    }
  }

  static HttpClient _client() => HttpClient()
    ..connectionTimeout = _connectTimeout
    ..userAgent = 'RAR NetCare PRO update checker';

  /// A slow or dropped connection gets one more try; a refusal from GitHub
  /// goes straight to the releases feed instead.
  static Future<Object?> _readJsonRetrying(Uri uri) async {
    try {
      return await _readJson(uri);
    } on ReleaseHttpException catch (error) {
      if (error.limited) rethrow;
    } on IOException {
      // Retried below.
    } on TimeoutException {
      // Retried below.
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    return _readJson(uri);
  }

  static Future<Object?> _readJson(Uri uri) async =>
      jsonDecode(utf8.decode(await _readBytes(uri, 'application/json')));

  static Future<List<String>> _readFeed() async {
    final text = utf8.decode(
      await _readBytes(_feedUri, 'application/atom+xml'),
    );
    return [
      for (final match in _feedTag.allMatches(text))
        Uri.decodeComponent(match[1]!),
    ];
  }

  /// GitHub answers a download address with a redirect to its file storage.
  static Future<bool> _exists(Uri uri) async {
    _checkAddress(uri);
    final client = _client();
    try {
      final request = await client.headUrl(uri).timeout(_timeout);
      request.followRedirects = false;
      final response = await request.close().timeout(_timeout);
      await response.drain<void>().timeout(_timeout);
      if (response.statusCode == HttpStatus.ok) return true;
      if (!response.isRedirect) return false;
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (location == null) return false;
      _checkAddress(uri.resolve(location));
      return true;
    } on FormatException {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  static Future<Uint8List> _readBytes(Uri uri, String accept) async {
    final client = _client();
    try {
      var current = uri;
      for (var redirects = 0; redirects < 4; redirects++) {
        _checkAddress(current);
        final request = await client.getUrl(current).timeout(_timeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, accept);
        final response = await request.close().timeout(_timeout);
        if (response.isRedirect) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          if (location == null) break;
          await response.drain<void>().timeout(_timeout);
          current = current.resolve(location);
          continue;
        }
        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>().timeout(_timeout);
          throw ReleaseHttpException(response.statusCode);
        }
        if (response.contentLength > _maxBytes) {
          throw const HttpException('Release response is too large.');
        }
        final bytes = await response
            .fold(BytesBuilder(copy: false), (buffer, chunk) {
              if (buffer.length + chunk.length > _maxBytes) {
                throw const FormatException('Release response is too large.');
              }
              return buffer..add(chunk);
            })
            .timeout(_timeout);
        return bytes.takeBytes();
      }
      throw const HttpException('Release redirect failed.');
    } finally {
      client.close(force: true);
    }
  }
}
