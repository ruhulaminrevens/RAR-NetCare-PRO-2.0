import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/firebase_config.dart';
import '../models/speed_test_result.dart';
import 'desktop_google.dart';

/// One HTTP answer: the status code and the decoded JSON body.
typedef HttpReply = ({int status, Map<String, Object?> body});

/// Sends one request. [json] goes as a JSON body, [form] as a form body.
typedef HttpSend = Future<HttpReply> Function(
  String method,
  Uri uri, {
  Map<String, Object?>? json,
  String? form,
  String? token,
});

enum AccountState { signedOut, working, signedIn }

/// The signed-in person, as Google and Firebase report them.
class AccountUser {
  const AccountUser({
    required this.uid,
    required this.email,
    this.name,
    this.photo,
  });

  factory AccountUser.fromJson(Map<String, Object?> json) => AccountUser(
    uid: json['uid'] as String? ?? '',
    email: json['email'] as String? ?? '',
    name: json['name'] as String?,
    photo: json['photo'] as String?,
  );

  final String uid;
  final String email;
  final String? name;
  final String? photo;

  Map<String, Object?> toJson() => {
    'uid': uid,
    'email': email,
    'name': name,
    'photo': photo,
  };
}

/// A speed test as it is backed up: the results and the network kind, without
/// IP addresses, the gateway or the raw measurement.
Map<String, Object?> cloudTest(SpeedTestResult result) {
  final json = result.toJson();
  for (final key in [
    'publicInfo',
    'publicIp',
    'localIp',
    'gateway',
    'measurement',
  ]) {
    json.remove(key);
  }
  return json;
}

/// Firestore's typed value for a plain Dart value.
Map<String, Object?> firestoreValue(Object? value) => switch (value) {
  null => {'nullValue': null},
  bool() => {'booleanValue': value},
  int() => {'integerValue': '$value'},
  double() => {'doubleValue': value},
  DateTime() => {'timestampValue': value.toUtc().toIso8601String()},
  _ => {'stringValue': '$value'},
};

/// Accounts: email registration and login on every platform, Google sign-in
/// on Android and on desktop builds that carry a desktop OAuth client, the
/// Firestore backup of speed tests, and account deletion.
///
/// Talks to Firebase over its REST APIs, so the app needs no Firebase SDK and
/// the Windows build stays as it is.
class AccountService extends ChangeNotifier {
  AccountService({
    MethodChannel? channel,
    HttpSend? send,
    bool? supported,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? clock,
    DesktopGoogleSignIn? desktop,
  }) : _desktop = desktop ?? _desktopClient(),
       _channel = channel ?? const MethodChannel('netcare/account'),
       _send = send ?? _httpSend,
       googleSupported =
           supported ??
           (Platform.isAndroid || desktop != null || _desktopClient() != null),
       _preferences = preferences ?? SharedPreferences.getInstance,
       _clock = clock ?? DateTime.now;

  static DesktopGoogleSignIn? _desktopClient() {
    if (!(Platform.isWindows || Platform.isLinux) ||
        FirebaseConfig.desktopClientId.isEmpty) {
      return null;
    }
    return DesktopGoogleSignIn(
      clientId: FirebaseConfig.desktopClientId,
      clientSecret: FirebaseConfig.desktopClientSecret,
      open: (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
      post: (uri, form) => _httpSend('POST', uri, form: form),
    );
  }

  final DesktopGoogleSignIn? _desktop;

  /// True while the desktop app is waiting for the browser.
  bool waitingForBrowser = false;

  /// Stops a Google sign-in that is waiting for the browser.
  void cancelSignIn() => _desktop?.cancel();

  static const _key = 'account_v1';
  static const _documents =
      'projects/${FirebaseConfig.projectId}/databases/(default)/documents';

  final MethodChannel _channel;
  final HttpSend _send;

  /// Google sign-in needs the Android host or a desktop OAuth client; email
  /// works everywhere.
  final bool googleSupported;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _clock;

  AccountState state = AccountState.signedOut;
  AccountUser? user;
  DateTime? lastBackup;

  /// A short error key for AppStrings, or null when the last step worked.
  String? error;

  String? _refreshToken;
  String? _idToken;
  DateTime _idTokenExpires = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> load() async {
    final raw = (await _preferences()).getString(_key);
    if (raw == null) return;
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      user = AccountUser.fromJson(
        (json['user'] as Map).cast<String, Object?>(),
      );
      _refreshToken = json['refreshToken'] as String?;
      lastBackup = DateTime.tryParse(json['lastBackup'] as String? ?? '');
      if (user!.uid.isNotEmpty && _refreshToken != null) {
        state = AccountState.signedIn;
      }
    } on Object {
      user = null;
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await _preferences();
    if (user == null) {
      await prefs.remove(_key);
      return;
    }
    await prefs.setString(
      _key,
      jsonEncode({
        'user': user!.toJson(),
        'refreshToken': _refreshToken,
        'lastBackup': lastBackup?.toIso8601String(),
      }),
    );
  }

  void _working() {
    state = AccountState.working;
    error = null;
    notifyListeners();
  }

  void _settle(String? errorKey) {
    error = errorKey;
    state = user == null ? AccountState.signedOut : AccountState.signedIn;
    notifyListeners();
  }

  /// Signs in with Google, then merges the cloud backup with [local] and
  /// returns the merged history for the device to keep.
  Future<List<SpeedTestResult>?> signIn(List<SpeedTestResult> local) async {
    if (!googleSupported || state == AccountState.working) return null;
    _working();
    Map<Object?, Object?>? google;
    final desktop = _desktop;
    if (desktop != null) {
      waitingForBrowser = true;
      notifyListeners();
      final idToken = await desktop.signIn();
      waitingForBrowser = false;
      google = idToken != null
          ? {'idToken': idToken}
          : {'error': desktop.cancelled ? 'cancelled' : 'failed'};
    } else {
      try {
        google = await _channel.invokeMapMethod<Object?, Object?>('signIn', {
          'clientId': FirebaseConfig.webClientId,
        });
      } on PlatformException {
        google = null;
      } on MissingPluginException {
        google = null;
      }
    }
    final googleToken = google?['idToken'] as String?;
    if (googleToken == null) {
      _settle(google?['error'] == 'cancelled' ? null : 'accountSignInFailed');
      return null;
    }
    final reply = await _call(
      'POST',
      Uri.https(
        'identitytoolkit.googleapis.com',
        '/v1/accounts:signInWithIdp',
        {'key': FirebaseConfig.apiKey},
      ),
      json: {
        'postBody': 'id_token=$googleToken&providerId=google.com',
        'requestUri': 'http://localhost',
        'returnSecureToken': true,
        'returnIdpCredential': true,
      },
    );
    final body = reply?.body;
    if (reply == null || reply.status != 200 || body?['localId'] == null) {
      _settle('accountSignInFailed');
      return null;
    }
    _useTokens(
      body!['idToken'] as String?,
      body['refreshToken'] as String?,
      body['expiresIn'],
    );
    user = AccountUser(
      uid: body['localId'] as String,
      email: body['email'] as String? ?? google?['email'] as String? ?? '',
      name: body['displayName'] as String? ?? google?['name'] as String?,
      photo: body['photoUrl'] as String? ?? google?['photo'] as String?,
    );
    await _save();
    final merged = await _sync(local);
    _settle(merged == null ? 'accountCloudFailed' : null);
    return merged;
  }

  /// Creates an account with [email] and [password], sends the address a
  /// verification mail, then backs up [local] and returns the merged history.
  Future<List<SpeedTestResult>?> register({
    required String name,
    required String email,
    required String password,
    required List<SpeedTestResult> local,
  }) => _emailAuth(
    'signUp',
    name: name.trim(),
    email: email,
    password: password,
    local: local,
  );

  /// Logs in with [email] and [password], then merges the cloud backup with
  /// [local] and returns the merged history.
  Future<List<SpeedTestResult>?> logIn({
    required String email,
    required String password,
    required List<SpeedTestResult> local,
  }) => _emailAuth(
    'signInWithPassword',
    email: email,
    password: password,
    local: local,
  );

  Future<List<SpeedTestResult>?> _emailAuth(
    String endpoint, {
    required String email,
    required String password,
    required List<SpeedTestResult> local,
    String? name,
  }) async {
    if (state == AccountState.working) return null;
    final address = email.trim();
    final problem = credentialProblem(address, password);
    if (problem != null) {
      _settle(problem);
      return null;
    }
    _working();
    final reply = await _call(
      'POST',
      Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:$endpoint', {
        'key': FirebaseConfig.apiKey,
      }),
      json: {'email': address, 'password': password, 'returnSecureToken': true},
    );
    final body = reply?.body;
    if (reply == null || body == null) {
      _settle('accountOffline');
      return null;
    }
    if (reply.status != 200 || body['localId'] == null) {
      _settle(authErrorKey(body));
      return null;
    }
    _useTokens(
      body['idToken'] as String?,
      body['refreshToken'] as String?,
      body['expiresIn'],
    );
    var displayName = body['displayName'] as String?;
    if (displayName == null || displayName.isEmpty) displayName = null;
    if (endpoint == 'signUp') {
      if (name != null && name.isNotEmpty) {
        await _call(
          'POST',
          Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:update', {
            'key': FirebaseConfig.apiKey,
          }),
          json: {'idToken': _idToken, 'displayName': name},
        );
        displayName = name;
      }
      await _call(
        'POST',
        Uri.https(
          'identitytoolkit.googleapis.com',
          '/v1/accounts:sendOobCode',
          {'key': FirebaseConfig.apiKey},
        ),
        json: {'requestType': 'VERIFY_EMAIL', 'idToken': _idToken},
      );
    }
    user = AccountUser(
      uid: body['localId'] as String,
      email: body['email'] as String? ?? address,
      name: displayName,
    );
    await _save();
    final merged = await _sync(local);
    _settle(merged == null ? 'accountCloudFailed' : null);
    return merged;
  }

  /// Sends a password reset mail to [email]. Returns true when it was sent.
  Future<bool> resetPassword(String email) async {
    final address = email.trim();
    if (!validEmail(address)) {
      _settle('accountBadEmail');
      return false;
    }
    _working();
    final reply = await _call(
      'POST',
      Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:sendOobCode', {
        'key': FirebaseConfig.apiKey,
      }),
      json: {'requestType': 'PASSWORD_RESET', 'email': address},
    );
    if (reply == null) {
      _settle('accountOffline');
      return false;
    }
    if (reply.status != 200) {
      _settle(authErrorKey(reply.body));
      return false;
    }
    _settle(null);
    return true;
  }

  /// Forgets the last error, for example when a form is opened again.
  void clearError() {
    if (error == null) return;
    error = null;
    notifyListeners();
  }

  /// Uploads [local] and returns it merged with what the cloud already had.
  Future<List<SpeedTestResult>?> backUp(List<SpeedTestResult> local) async {
    if (user == null || state == AccountState.working) return null;
    _working();
    final merged = await _sync(local);
    _settle(merged == null ? 'accountCloudFailed' : null);
    return merged;
  }

  Future<List<SpeedTestResult>?> _sync(List<SpeedTestResult> local) async {
    final cloud = await _cloudTests();
    if (cloud == null) return null;
    final merged = mergeTests(local, cloud);
    final account = user!;
    final now = _clock();
    final writes = <Map<String, Object?>>[
      {
        'update': {
          'name': '$_documents/users/${account.uid}',
          'fields': {
            'email': firestoreValue(account.email),
            'name': firestoreValue(account.name),
            'lastBackup': firestoreValue(now),
            'tests': firestoreValue(merged.length),
          },
        },
      },
      for (final result in merged)
        {
          'update': {
            'name':
                '$_documents/users/${account.uid}/tests/'
                '${result.timestamp.millisecondsSinceEpoch}',
            'fields': {
              'at': firestoreValue(result.timestamp),
              'data': firestoreValue(jsonEncode(cloudTest(result))),
            },
          },
        },
    ];
    if (!await _commit(writes)) return null;
    lastBackup = now;
    await _save();
    return merged;
  }

  Future<List<String>?> _testNames() async {
    final reply = await _call(
      'GET',
      Uri.https(
        'firestore.googleapis.com',
        '/v1/$_documents/users/${user!.uid}/tests',
        {'pageSize': '300'},
      ),
      authorized: true,
    );
    if (reply == null || reply.status != 200) return null;
    final documents = reply.body['documents'] as List? ?? const [];
    return [
      for (final document in documents)
        if (document is Map && document['name'] is String)
          document['name'] as String,
    ];
  }

  Future<List<SpeedTestResult>?> _cloudTests() async {
    final reply = await _call(
      'GET',
      Uri.https(
        'firestore.googleapis.com',
        '/v1/$_documents/users/${user!.uid}/tests',
        {'pageSize': '300'},
      ),
      authorized: true,
    );
    if (reply == null || reply.status != 200) return null;
    final results = <SpeedTestResult>[];
    for (final document in reply.body['documents'] as List? ?? const []) {
      final data =
          (((document as Map)['fields'] as Map?)?['data']
              as Map?)?['stringValue'];
      if (data is! String) continue;
      try {
        results.add(
          SpeedTestResult.fromJson(jsonDecode(data) as Map<String, dynamic>),
        );
      } on Object {
        continue;
      }
    }
    return results;
  }

  Future<bool> _commit(List<Map<String, Object?>> writes) async {
    // Firestore takes at most 500 writes in one commit.
    for (var start = 0; start < writes.length; start += 450) {
      final end = start + 450 < writes.length ? start + 450 : writes.length;
      final reply = await _call(
        'POST',
        Uri.https('firestore.googleapis.com', '/v1/$_documents:commit'),
        json: {'writes': writes.sublist(start, end)},
        authorized: true,
      );
      if (reply == null || reply.status != 200) return false;
    }
    return true;
  }

  /// Deletes the backed-up tests, the profile and the Firebase account.
  /// Speed tests saved on this device stay.
  Future<bool> deleteAccount() async {
    final account = user;
    if (account == null || state == AccountState.working) return false;
    _working();
    final names = await _testNames();
    if (names == null) {
      _settle('accountDeleteFailed');
      return false;
    }
    final cleared = await _commit([
      for (final name in names) {'delete': name},
      {'delete': '$_documents/users/${account.uid}'},
    ]);
    if (!cleared) {
      _settle('accountDeleteFailed');
      return false;
    }
    final token = await _token();
    final reply = token == null
        ? null
        : await _call(
            'POST',
            Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:delete', {
              'key': FirebaseConfig.apiKey,
            }),
            json: {'idToken': token},
          );
    if (reply == null || reply.status != 200) {
      final message = '${(reply?.body['error'] as Map?)?['message'] ?? ''}';
      _settle(
        message.contains('CREDENTIAL_TOO_OLD')
            ? 'accountSignInAgain'
            : 'accountDeleteFailed',
      );
      return false;
    }
    await _forget();
    _settle(null);
    return true;
  }

  Future<void> signOut() async {
    if (user == null) return;
    await _forget();
    _settle(null);
  }

  Future<void> _forget() async {
    try {
      await _channel.invokeMethod<void>('signOut');
    } on PlatformException {
      // Nothing to clear on the phone side.
    } on MissingPluginException {
      // Same.
    }
    user = null;
    lastBackup = null;
    _refreshToken = null;
    _idToken = null;
    await _save();
  }

  void _useTokens(String? idToken, String? refreshToken, Object? expiresIn) {
    _idToken = idToken;
    if (refreshToken != null) _refreshToken = refreshToken;
    final seconds = int.tryParse('${expiresIn ?? ''}') ?? 3600;
    // Refresh a little early so a request never carries a stale token.
    _idTokenExpires = _clock().add(Duration(seconds: seconds - 120));
  }

  Future<String?> _token() async {
    if (_idToken != null && _clock().isBefore(_idTokenExpires)) {
      return _idToken;
    }
    final refresh = _refreshToken;
    if (refresh == null) return null;
    final reply = await _call(
      'POST',
      Uri.https('securetoken.googleapis.com', '/v1/token', {
        'key': FirebaseConfig.apiKey,
      }),
      form:
          'grant_type=refresh_token&refresh_token=${Uri.encodeQueryComponent(refresh)}',
    );
    if (reply == null || reply.status != 200) return null;
    _useTokens(
      reply.body['id_token'] as String?,
      reply.body['refresh_token'] as String?,
      reply.body['expires_in'],
    );
    return _idToken;
  }

  Future<HttpReply?> _call(
    String method,
    Uri uri, {
    Map<String, Object?>? json,
    String? form,
    bool authorized = false,
  }) async {
    String? token;
    if (authorized) {
      token = await _token();
      if (token == null) return null;
    }
    try {
      return await _send(method, uri, json: json, form: form, token: token);
    } on Object {
      return null;
    }
  }
}

/// Joins two histories, one entry per test time, newest first, at most 50,
/// the same limit the device keeps.
List<SpeedTestResult> mergeTests(
  List<SpeedTestResult> local,
  List<SpeedTestResult> cloud,
) {
  final byTime = <int, SpeedTestResult>{
    for (final result in cloud) result.timestamp.millisecondsSinceEpoch: result,
    // The device's copy wins: it still has the IP details.
    for (final result in local) result.timestamp.millisecondsSinceEpoch: result,
  };
  final merged = byTime.values.toList()
    ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return merged.take(50).toList();
}

Future<HttpReply> _httpSend(
  String method,
  Uri uri, {
  Map<String, Object?>? json,
  String? form,
  String? token,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.openUrl(method, uri);
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (json != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(json)));
    } else if (form != null) {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      request.add(utf8.encode(form));
    }
    final response = await request.close().timeout(const Duration(seconds: 30));
    final text = await response.transform(utf8.decoder).join();
    final decoded = text.isEmpty ? null : jsonDecode(text);
    return (
      status: response.statusCode,
      body: decoded is Map
          ? decoded.cast<String, Object?>()
          : const <String, Object?>{},
    );
  } finally {
    client.close();
  }
}

/// True when [email] looks like an address: one @ and a dot after it.
bool validEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

/// The AppStrings key for what is wrong with a login form, or null.
String? credentialProblem(String email, String password) {
  if (!validEmail(email)) return 'accountBadEmail';
  if (password.length < 6) return 'accountWeakPassword';
  return null;
}

/// The AppStrings key for a Firebase Auth error answer.
String authErrorKey(Map<String, Object?> body) {
  final message = '${(body['error'] as Map?)?['message'] ?? ''}';
  if (message.startsWith('EMAIL_EXISTS')) return 'accountEmailExists';
  if (message.startsWith('EMAIL_NOT_FOUND') ||
      message.startsWith('INVALID_PASSWORD') ||
      message.startsWith('INVALID_LOGIN_CREDENTIALS')) {
    return 'accountWrongLogin';
  }
  if (message.startsWith('WEAK_PASSWORD')) return 'accountWeakPassword';
  if (message.startsWith('INVALID_EMAIL')) return 'accountBadEmail';
  if (message.startsWith('USER_DISABLED')) return 'accountDisabled';
  if (message.startsWith('TOO_MANY_ATTEMPTS')) return 'accountTooMany';
  if (message.startsWith('OPERATION_NOT_ALLOWED') ||
      message.startsWith('CONFIGURATION_NOT_FOUND') ||
      message.startsWith('PASSWORD_LOGIN_DISABLED')) {
    return 'accountEmailOff';
  }
  return 'accountSignInFailed';
}
