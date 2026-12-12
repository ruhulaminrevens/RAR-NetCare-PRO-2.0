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

class ReleaseUpdateService {
  ReleaseUpdateService({ReleaseJsonReader? read}) : _read = read ?? _readJson;

  final ReleaseJsonReader _read;
  static final _list = Uri.https(
    'api.github.com',
    '/repos/$_repository/releases',
    {'per_page': '40'},
  );
  static final _fingerprint = RegExp(r'^[0-9a-f]{64}$');

  Future<ReleaseUpdate?> check(InstalledRelease installed) async {
    final body = await _read(_list);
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

  static Uri? _assetUrl(Map<String, Object?> release, String tag, String name) {
    final assets = release['assets'];
    if (assets is! List) return null;
    final expected = Uri.https(
      'github.com',
      '/$_repository/releases/download/$tag/$name',
    );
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

  static const _timeout = Duration(seconds: 6);
  static const _maxBytes = 3 * 1024 * 1024;
  static const _hosts = {
    'api.github.com',
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
  };

  static Future<Object?> _readJson(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..userAgent = 'RAR NetCare PRO update checker';
    try {
      var current = uri;
      for (var redirects = 0; redirects < 4; redirects++) {
        if (current.scheme != 'https' ||
            !_hosts.contains(current.host) ||
            current.userInfo.isNotEmpty ||
            current.port != 443) {
          throw const FormatException('Untrusted release address.');
        }
        final request = await client.getUrl(current).timeout(_timeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final response = await request.close().timeout(_timeout);
        if (response.isRedirect) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          if (location == null) break;
          await response.drain<void>().timeout(_timeout);
          current = current.resolve(location);
          continue;
        }
        if (response.statusCode != HttpStatus.ok ||
            response.contentLength > _maxBytes) {
          throw const HttpException('Release request failed.');
        }
        final bytes = await response
            .fold(BytesBuilder(copy: false), (buffer, chunk) {
              if (buffer.length + chunk.length > _maxBytes) {
                throw const FormatException('Release response is too large.');
              }
              return buffer..add(chunk);
            })
            .timeout(_timeout);
        return jsonDecode(utf8.decode(bytes.takeBytes()));
      }
      throw const HttpException('Release redirect failed.');
    } finally {
      client.close(force: true);
    }
  }
}
