import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/services/desktop_google.dart';

Future<int> _visit(Uri uri) async {
  final client = HttpClient();
  final response = await (await client.getUrl(uri)).close();
  await response.drain<void>();
  client.close();
  return response.statusCode;
}

void main() {
  test('PKCE challenge matches the RFC 7636 example', () {
    expect(
      codeChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });

  test(
    'signs in through the loopback redirect and ignores strangers',
    () async {
      String? sent;
      final google = DesktopGoogleSignIn(
        clientId: 'client',
        clientSecret: '',
        open: (uri) async {
          final back = Uri.parse(uri.queryParameters['redirect_uri']!);
          final state = uri.queryParameters['state']!;
          Future(() async {
            expect(
              await _visit(back.replace(query: 'code=x&state=wrong')),
              404,
            );
            await _visit(
              back.replace(queryParameters: {'code': 'abc', 'state': state}),
            );
          });
          return true;
        },
        post: (uri, form) async {
          sent = form;
          return (status: 200, body: <String, Object?>{'id_token': 'token'});
        },
      );
      expect(await google.signIn(), 'token');
      expect(sent, contains('code=abc'));
      expect(sent, contains('code_verifier='));
      expect(sent, isNot(contains('client_secret')));
    },
  );

  test('cancel stops waiting for the browser', () async {
    late DesktopGoogleSignIn google;
    google = DesktopGoogleSignIn(
      clientId: 'client',
      clientSecret: '',
      open: (uri) async {
        Future(() => google.cancel());
        return true;
      },
      post: (uri, form) async => fail('no token request after cancel'),
    );
    expect(await google.signIn(), isNull);
    expect(google.cancelled, isTrue);
  });
}
