import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

/// HTTP client that attaches a *fresh* Google access token to every request.
/// Google access tokens expire after ~1h; `currentUser.authentication`
/// transparently refreshes them on Android. On 401 we clear the cached token
/// and retry once.
class GsiHttpClient extends http.BaseClient {
  final GoogleSignIn gsi;
  final http.Client _inner = http.Client();

  GsiHttpClient(this.gsi);

  Future<String> _token({bool forceRefresh = false}) async {
    final user = gsi.currentUser ?? await gsi.signInSilently();
    if (user == null) throw Exception('Googleにログインしていません');
    if (forceRefresh) {
      await user.clearAuthCache().catchError((_) {});
    }
    final auth = await user.authentication;
    final t = auth.accessToken;
    if (t == null) throw Exception('アクセストークンを取得できませんでした');
    return t;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Buffer body so we can replay it on retry.
    final body = await request.finalize().toBytes();

    Future<http.StreamedResponse> doSend(String token) {
      final r = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..headers['Authorization'] = 'Bearer $token'
        ..bodyBytes = body
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..persistentConnection = request.persistentConnection;
      return _inner.send(r);
    }

    var res = await doSend(await _token());
    if (res.statusCode == 401) {
      await res.stream.drain<void>();
      res = await doSend(await _token(forceRefresh: true));
    }
    return res;
  }

  @override
  void close() => _inner.close();
}
