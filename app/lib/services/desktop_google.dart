import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Opens [uri] in the person's own browser. Returns false when it could not.
typedef OpenBrowser = Future<bool> Function(Uri uri);

/// Posts a form body and returns the status code and the decoded JSON.
typedef PostForm = Future<({int status, Map<String, Object?> body})> Function(
  Uri uri,
  String form,
);

/// Google sign-in for the Windows and Linux app: the person signs in in their
/// browser and Google sends the answer to a short-lived listener on this
/// computer (OAuth loopback redirect with PKCE).
class DesktopGoogleSignIn {
  DesktopGoogleSignIn({
    required this.clientId,
    required this.clientSecret,
    required this.open,
    required this.post,
    this.timeout = const Duration(minutes: 3),
  });

  final String clientId;

  /// Google's "Desktop app" clients have a secret that ships inside the app and
  /// is not confidential. It is left out of the request when empty.
  final String clientSecret;
  final OpenBrowser open;
  final PostForm post;
  final Duration timeout;

  Completer<String?>? _code;

  /// True after [cancel] stopped the last sign-in.
  bool cancelled = false;

  /// Stops waiting for the browser.
  void cancel() {
    final code = _code;
    if (code == null || code.isCompleted) return;
    cancelled = true;
    code.complete(null);
  }

  /// Returns a Google ID token, or null when sign-in did not finish.
  Future<String?> signIn() async {
    cancelled = false;
    final code = _code = Completer<String?>();
    final state = _random();
    final verifier = _random();
    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final redirect = 'http://127.0.0.1:${server.port}';
      server.listen((request) async {
        final query = request.uri.queryParameters;
        // Anything without our state (a favicon, another program) is ignored.
        final ours = query['state'] == state;
        final answered = ours && query['code'] != null;
        request.response
          ..statusCode = ours ? HttpStatus.ok : HttpStatus.notFound
          ..headers.contentType = ContentType.html
          ..write(ours ? _page(answered) : '');
        await request.response.close();
        if (ours && !code.isCompleted) code.complete(query['code']);
      });
      final opened = await open(
        Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
          'client_id': clientId,
          'redirect_uri': redirect,
          'response_type': 'code',
          'scope': 'openid email profile',
          'state': state,
          'code_challenge': codeChallenge(verifier),
          'code_challenge_method': 'S256',
          'prompt': 'select_account',
        }),
      );
      if (!opened) return null;
      final answer = await code.future.timeout(timeout, onTimeout: () => null);
      if (answer == null) return null;
      final reply = await post(
        Uri.https('oauth2.googleapis.com', '/token'),
        Uri(
          queryParameters: {
            'client_id': clientId,
            if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
            'code': answer,
            'code_verifier': verifier,
            'grant_type': 'authorization_code',
            'redirect_uri': redirect,
          },
        ).query,
      );
      return reply.status == 200 ? reply.body['id_token'] as String? : null;
    } on Object {
      return null;
    } finally {
      await server?.close();
      _code = null;
    }
  }

  static String _random() {
    final random = Random.secure();
    return _base64(List.generate(32, (_) => random.nextInt(256)));
  }

  static String _page(bool ok) =>
      '<!doctype html><meta charset="utf-8"><title>RAR NetCare PRO</title>'
      '<body style="font-family:sans-serif;text-align:center;padding-top:20vh">'
      '<h2>${ok ? 'Done' : 'Sign-in was not completed'}</h2>'
      '<p>Close this tab and go back to RAR NetCare PRO.</p>';
}

String _base64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// The PKCE S256 challenge for [verifier].
String codeChallenge(String verifier) =>
    _base64(_sha256(ascii.encode(verifier)));

/// SHA-256 (FIPS 180-4), so the app needs no extra package for PKCE.
List<int> _sha256(List<int> message) {
  const k = [
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];
  final hash = <int>[
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];
  int rotate(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
  final length = message.length;
  final data = Uint8List(((length + 9 + 63) ~/ 64) * 64)
    ..setAll(0, message)
    ..[length] = 0x80;
  final view = ByteData.sublistView(data)
    ..setUint32(data.length - 4, (length * 8) & 0xffffffff)
    ..setUint32(data.length - 8, (length * 8) >> 32);
  final w = List<int>.filled(64, 0);
  for (var block = 0; block < data.length; block += 64) {
    for (var i = 0; i < 64; i++) {
      if (i < 16) {
        w[i] = view.getUint32(block + i * 4);
      } else {
        final s0 =
            rotate(w[i - 15], 7) ^ rotate(w[i - 15], 18) ^ (w[i - 15] >> 3);
        final s1 =
            rotate(w[i - 2], 17) ^ rotate(w[i - 2], 19) ^ (w[i - 2] >> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }
    }
    var [a, b, c, d, e, f, g, h] = hash;
    for (var i = 0; i < 64; i++) {
      final s1 = rotate(e, 6) ^ rotate(e, 11) ^ rotate(e, 25);
      final choose = (e & f) ^ ((~e & 0xffffffff) & g);
      final t1 = (h + s1 + choose + k[i] + w[i]) & 0xffffffff;
      final s0 = rotate(a, 2) ^ rotate(a, 13) ^ rotate(a, 22);
      final majority = (a & b) ^ (a & c) ^ (b & c);
      h = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + s0 + majority) & 0xffffffff;
    }
    final next = [a, b, c, d, e, f, g, h];
    for (var i = 0; i < 8; i++) {
      hash[i] = (hash[i] + next[i]) & 0xffffffff;
    }
  }
  final out = ByteData(32);
  for (var i = 0; i < 8; i++) {
    out.setUint32(i * 4, hash[i]);
  }
  return out.buffer.asUint8List();
}
