import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/models/ip_intelligence.dart';
import 'package:netcare_pro/models/speed_test_result.dart';
import 'package:netcare_pro/services/account_service.dart';
import 'package:netcare_pro/services/storage_service.dart';
import 'package:netcare_pro/widgets/account_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('netcare/account');

SpeedTestResult _test(int minute, double download) => SpeedTestResult(
  timestamp: DateTime.utc(2026, 12, 14, 10, minute),
  downloadMbps: download,
  uploadMbps: 10,
  pingMs: 12,
  jitterMs: 2,
  mode: 'public',
  localIp: '192.168.0.5',
  gateway: '192.168.0.1',
  publicInfo: const PublicIpInfo(ip: '103.1.2.3', isp: 'Link3'),
);

/// A stand-in for Firebase: answers the REST calls and keeps the documents.
class _FakeFirebase {
  final requests = <(String, Uri)>[];
  final documents = <String, Map<String, Object?>>{};
  bool deleteTooOld = false;
  final oob = <String>[];

  Future<HttpReply> send(
    String method,
    Uri uri, {
    Map<String, Object?>? json,
    String? form,
    String? token,
  }) async {
    requests.add((method, uri));
    final path = uri.path;
    if (path.endsWith('accounts:signInWithIdp')) {
      expect(json!['postBody'], contains('id_token=google-token'));
      return (
        status: 200,
        body: <String, Object?>{
          'localId': 'uid-1',
          'idToken': 'firebase-token',
          'refreshToken': 'refresh-1',
          'expiresIn': '3600',
          'email': 'ruhul@example.com',
          'displayName': 'Ruhul',
        },
      );
    }
    if (path.endsWith('accounts:signUp')) {
      if (json!['email'] == 'taken@example.com') {
        return (
          status: 400,
          body: <String, Object?>{
            'error': {'message': 'EMAIL_EXISTS'},
          },
        );
      }
      return (
        status: 200,
        body: <String, Object?>{
          'localId': 'uid-2',
          'idToken': 'firebase-token',
          'refreshToken': 'refresh-2',
          'expiresIn': '3600',
          'email': json['email'],
        },
      );
    }
    if (path.endsWith('accounts:signInWithPassword')) {
      if (json!['password'] != 'secret123') {
        return (
          status: 400,
          body: <String, Object?>{
            'error': {'message': 'INVALID_LOGIN_CREDENTIALS'},
          },
        );
      }
      return (
        status: 200,
        body: <String, Object?>{
          'localId': 'uid-2',
          'idToken': 'firebase-token',
          'refreshToken': 'refresh-2',
          'expiresIn': '3600',
          'email': json['email'],
          'displayName': 'Ruhul',
        },
      );
    }
    if (path.endsWith('accounts:update')) {
      expect(json!['idToken'], 'firebase-token');
      return (status: 200, body: <String, Object?>{});
    }
    if (path.endsWith('accounts:sendOobCode')) {
      oob.add(json!['requestType'] as String);
      return (status: 200, body: <String, Object?>{});
    }
    if (path.endsWith('accounts:delete')) {
      if (deleteTooOld) {
        return (
          status: 400,
          body: <String, Object?>{
            'error': {'message': 'CREDENTIAL_TOO_OLD_LOGIN_AGAIN'},
          },
        );
      }
      return (status: 200, body: <String, Object?>{});
    }
    expect(token, 'firebase-token');
    if (path.endsWith(':commit')) {
      for (final write in json!['writes'] as List) {
        final map = write as Map;
        if (map['update'] case final Map update) {
          documents[update['name'] as String] = (update['fields'] as Map)
              .cast<String, Object?>();
        }
        if (map['delete'] case final String name) documents.remove(name);
      }
      return (status: 200, body: <String, Object?>{});
    }
    if (method == 'GET' && path.endsWith('/tests')) {
      final prefix = path.substring('/v1/'.length);
      return (
        status: 200,
        body: <String, Object?>{
          'documents': [
            for (final entry in documents.entries)
              if (entry.key.startsWith('$prefix/'))
                {'name': entry.key, 'fields': entry.value},
          ],
        },
      );
    }
    return (status: 404, body: <String, Object?>{});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeFirebase firebase;
  final phoneCalls = <String>[];

  setUp(() {
    firebase = _FakeFirebase();
    phoneCalls.clear();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          phoneCalls.add(call.method);
          if (call.method == 'signIn') {
            return {'idToken': 'google-token', 'email': 'ruhul@example.com'};
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  AccountService service() => AccountService(
    channel: _channel,
    send: firebase.send,
    supported: true,
    clock: () => DateTime.utc(2026, 12, 14, 12),
  );

  test('the cloud copy leaves out IP addresses and the gateway', () {
    final json = cloudTest(_test(1, 50));
    expect(json.containsKey('publicInfo'), isFalse);
    expect(json.containsKey('publicIp'), isFalse);
    expect(json.containsKey('localIp'), isFalse);
    expect(json.containsKey('gateway'), isFalse);
    expect(json['downloadMbps'], 50);
    expect(jsonEncode(json), isNot(contains('103.1.2.3')));
  });

  test('mergeTests keeps one test per time, newest first', () {
    final merged = mergeTests([_test(2, 80), _test(1, 50)], [_test(1, 49)]);
    expect(merged.map((test) => test.downloadMbps), [80, 50]);
  });

  test('firestoreValue writes typed values', () {
    expect(firestoreValue(3), {'integerValue': '3'});
    expect(firestoreValue('a'), {'stringValue': 'a'});
    expect(firestoreValue(null), {'nullValue': null});
  });

  test('sign in backs up, a new phone gets the history back', () async {
    final first = service();
    final merged = await first.signIn([_test(1, 50), _test(2, 80)]);
    expect(first.state, AccountState.signedIn);
    expect(first.user?.email, 'ruhul@example.com');
    expect(merged, hasLength(2));
    expect(first.lastBackup, DateTime.utc(2026, 12, 14, 12));
    expect(
      firebase.documents.keys.where((name) => name.contains('/tests/')),
      hasLength(2),
    );

    // The same account on another phone with no tests of its own.
    final second = service();
    final restored = await second.signIn(const []);
    expect(restored?.map((test) => test.downloadMbps), [80, 50]);

    // The sign-in is kept for the next app start.
    final again = service();
    await again.load();
    expect(again.state, AccountState.signedIn);
  });

  test('delete removes the backup, the profile and the account', () async {
    final account = service();
    await account.signIn([_test(1, 50)]);
    expect(firebase.documents, isNotEmpty);
    expect(await account.deleteAccount(), isTrue);
    expect(firebase.documents, isEmpty);
    expect(account.user, isNull);
    expect(account.state, AccountState.signedOut);
    expect(phoneCalls, contains('signOut'));
    expect(
      firebase.requests.any((r) => r.$2.path.endsWith('accounts:delete')),
      isTrue,
    );
  });

  test('an old sign-in asks to sign in again before deleting', () async {
    final account = service();
    await account.signIn([_test(1, 50)]);
    firebase.deleteTooOld = true;
    expect(await account.deleteAccount(), isFalse);
    expect(account.error, 'accountSignInAgain');
    expect(account.user, isNotNull);
  });

  testWidgets('account card signs in and shows the email', (tester) async {
    final account = service();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountCard(
              strings: const AppStrings(false),
              account: account,
              storage: StorageService(),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with Google'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Sign in with Google'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('ruhul@example.com'), findsOneWidget);
    expect(find.text('Delete account'), findsOneWidget);

    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(find.text('Delete your account?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(account.user, isNotNull);
  });

  test(
    'email registration creates the account and sends a verify mail',
    () async {
      final account = service();
      final merged = await account.register(
        name: ' Ruhul ',
        email: 'new@example.com',
        password: 'secret123',
        local: [_test(1, 50)],
      );
      expect(merged, isNotNull);
      expect(account.user?.email, 'new@example.com');
      expect(account.user?.name, 'Ruhul');
      expect(account.state, AccountState.signedIn);
      expect(firebase.oob, ['VERIFY_EMAIL']);
      expect(
        firebase.documents.keys.where((key) => key.contains('uid-2/tests/')),
        hasLength(1),
      );
    },
  );

  test('email login reports a wrong password and a taken email', () async {
    final account = service();
    expect(
      await account.logIn(
        email: 'ruhul@example.com',
        password: 'wrong-one',
        local: const [],
      ),
      isNull,
    );
    expect(account.error, 'accountWrongLogin');
    expect(account.user, isNull);

    await account.register(
      name: '',
      email: 'taken@example.com',
      password: 'secret123',
      local: const [],
    );
    expect(account.error, 'accountEmailExists');

    final merged = await account.logIn(
      email: 'ruhul@example.com',
      password: 'secret123',
      local: const [],
    );
    expect(merged, isNotNull);
    expect(account.user?.name, 'Ruhul');
    expect(account.error, isNull);
  });

  test('the form is checked before anything is sent', () async {
    final account = service();
    await account.logIn(email: 'not-an-email', password: 'x', local: const []);
    expect(account.error, 'accountBadEmail');
    await account.logIn(email: 'a@b.co', password: '123', local: const []);
    expect(account.error, 'accountWeakPassword');
    expect(firebase.requests, isEmpty);
    expect(await account.resetPassword('a@b.co'), isTrue);
    expect(firebase.oob, ['PASSWORD_RESET']);
  });

  test('Firebase errors map to plain messages', () {
    Map<String, Object?> error(String message) => {
      'error': {'message': message},
    };
    expect(authErrorKey(error('EMAIL_NOT_FOUND')), 'accountWrongLogin');
    expect(authErrorKey(error('OPERATION_NOT_ALLOWED')), 'accountEmailOff');
    expect(
      authErrorKey(error('TOO_MANY_ATTEMPTS_TRY_LATER : x')),
      'accountTooMany',
    );
    expect(authErrorKey(error('WEAK_PASSWORD : short')), 'accountWeakPassword');
    expect(authErrorKey(const {}), 'accountSignInFailed');
    expect(validEmail('ruhul@example.com'), isTrue);
    expect(validEmail('ruhul@example'), isFalse);
  });

  testWidgets('the login form registers with email', (tester) async {
    final account = service();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountCard(
              strings: const AppStrings(false),
              account: account,
              storage: StorageService(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('accountRegisterButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('accountName')), 'Ruhul');
    await tester.enterText(
      find.byKey(const ValueKey('accountEmail')),
      'new@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('accountPassword')),
      'secret123',
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('accountSubmit')));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('new@example.com'), findsOneWidget);
    expect(find.text('We sent a link to verify your email.'), findsOneWidget);
  });
}
