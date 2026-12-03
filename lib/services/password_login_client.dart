import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Budget shared by the credential exchange and subsequent profile reads.
class PasswordLoginBudget {
  PasswordLoginBudget(this.limit, {required bool Function() isCurrent})
    : _isCurrent = isCurrent;

  static final _zoneKey = Object();
  final Duration limit;
  final bool Function() _isCurrent;
  final Stopwatch _elapsed = Stopwatch()..start();

  static PasswordLoginBudget? get current =>
      Zone.current[_zoneKey] as PasswordLoginBudget?;
  Duration get remaining => limit - _elapsed.elapsed;

  void check() {
    if (!_isCurrent() || remaining <= Duration.zero) {
      throw TimeoutException('Password sign-in is no longer current.', limit);
    }
  }

  Future<T> inScope<T>(Future<T> Function() call) {
    check();
    return runZoned(call, zoneValues: {_zoneKey: this});
  }

  Future<T> waitFor<T>(Future<T> Function() call) async {
    check();
    final value = await call().timeout(remaining);
    check();
    return value;
  }
}

/// Bounds the full password response *before* GoTrue can set its shared session.
/// Every other Supabase request continues through the normal pooled client.
class PasswordLoginClient extends http.BaseClient {
  PasswordLoginClient({
    required Uri supabaseOrigin,
    required http.Client baseClient,
    required http.Client Function() passwordClientFactory,
    this.maximumResponseBytes = 1024 * 1024,
  }) : _origin = supabaseOrigin.origin,
       _baseClient = baseClient,
       _passwordClientFactory = passwordClientFactory;

  final String _origin;
  final http.Client _baseClient;
  final http.Client Function() _passwordClientFactory;
  final int maximumResponseBytes;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final budget = PasswordLoginBudget.current;
    final url = request.url;
    if (budget == null ||
        request.method != 'POST' ||
        url.origin != _origin ||
        url.path != '/auth/v1/token' ||
        url.queryParameters['grant_type'] != 'password') {
      return _baseClient.send(request);
    }

    budget.check();
    final client = _passwordClientFactory();
    try {
      return await budget.waitFor(() async {
        final response = await client.send(request);
        if ((response.contentLength ?? 0) > maximumResponseBytes) {
          throw const FormatException(
            'Password sign-in response is too large.',
          );
        }
        final body = BytesBuilder(copy: false);
        await for (final chunk in response.stream) {
          if (chunk.length > maximumResponseBytes - body.length) {
            throw const FormatException(
              'Password sign-in response is too large.',
            );
          }
          body.add(chunk);
        }
        return http.StreamedResponse(
          Stream.value(body.takeBytes()),
          response.statusCode,
          contentLength: response.contentLength,
          request: response.request,
          headers: response.headers,
          isRedirect: response.isRedirect,
          persistentConnection: response.persistentConnection,
          reasonPhrase: response.reasonPhrase,
        );
      });
    } finally {
      try {
        client.close();
      } catch (_) {
        // Cleanup must not replace the accepted response or the original error.
      }
    }
  }

  @override
  void close() {
    _baseClient.close();
    super.close();
  }
}

/// Clear only an exact rejected credential session, not another account or
/// a new sign-in for the same account. The callback must clear local SDK
/// state synchronously before it awaits any remote revocation.
Future<void> discardRejectedPasswordSession({
  required String issuedToken,
  required String? Function() currentToken,
  required Future<void> Function() signOut,
  Duration limit = const Duration(seconds: 2),
}) async {
  try {
    if (currentToken() == issuedToken) {
      await signOut().timeout(limit);
    }
  } catch (_) {
    // Remote cleanup cannot extend the application's login deadline.
  }
}
