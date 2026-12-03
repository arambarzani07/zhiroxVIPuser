import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zhirox/services/password_login_client.dart';

final _origin = Uri.parse('https://fixture.invalid');
const _short = Duration(milliseconds: 30);
const _long = Duration(seconds: 2);

String _sessionJson(String id) => jsonEncode({
  'access_token': 'fixture-token-$id',
  'refresh_token': 'fixture-refresh-$id',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': {
    'id': id,
    'aud': 'authenticated',
    'app_metadata': <String, Object>{},
    'user_metadata': <String, Object>{},
    'created_at': '2026-01-01T00:00:00Z',
  },
});

http.Response _success(String id) => http.Response(
  _sessionJson(id),
  200,
  headers: {'content-type': 'application/json'},
);

GoTrueClient _auth(http.Client client) => GoTrueClient(
  url: '${_origin.origin}/auth/v1',
  autoRefreshToken: false,
  httpClient: client,
);

Future<AuthResponse> _login(
  GoTrueClient auth,
  Duration timeout, {
  bool Function()? isCurrent,
}) => PasswordLoginBudget(timeout, isCurrent: isCurrent ?? () => true).inScope(
  () => auth.signInWithPassword(
    email: 'account@fixture.invalid',
    password: 'fixture-test-password',
  ),
);

PasswordLoginClient _bounded(
  http.Client Function() factory, {
  int size = 1024 * 1024,
}) => PasswordLoginClient(
  supabaseOrigin: _origin,
  baseClient: MockClient((_) async => http.Response('base', 200)),
  passwordClientFactory: factory,
  maximumResponseBytes: size,
);

class _CloseFailureClient extends http.BaseClient {
  _CloseFailureClient(this.delegate);
  final http.Client delegate;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      delegate.send(request);

  @override
  void close() => throw StateError('fixture close error');
}

void main() {
  test(
    'pinned SDK baseline: timing out a Future does not cancel a shared login',
    () async {
      final pending = Completer<http.Response>();
      final auth = _auth(MockClient((_) => pending.future));
      addTearDown(auth.dispose);
      final future = auth.signInWithPassword(
        email: 'account@fixture.invalid',
        password: 'fixture-test-password',
      );

      await expectLater(
        future.timeout(_short),
        throwsA(isA<TimeoutException>()),
      );
      expect(auth.currentSession, isNull);

      pending.complete(_success('late'));
      await future;
      expect(auth.currentUser?.id, 'late');
    },
  );

  test(
    'late headers cannot replace a legitimate retry even for the same user',
    () async {
      final pending = Completer<http.Response>();
      var attempts = 0;
      final transport = _bounded(
        () => MockClient((_) {
          attempts++;
          return attempts == 1
              ? pending.future
              : Future.value(_success('fixture-user'));
        }),
      );
      final auth = _auth(transport);
      addTearDown(transport.close);
      addTearDown(auth.dispose);

      await expectLater(
        _login(auth, _short),
        throwsA(isA<AuthRetryableFetchException>()),
      );
      expect(auth.currentSession, isNull);
      await _login(auth, _long);
      final legitimateToken = auth.currentSession!.accessToken;

      pending.complete(
        http.Response(
          _sessionJson(
            'fixture-user',
          ).replaceFirst('fixture-token-', 'old-token-'),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(auth.currentSession!.accessToken, legitimateToken);
      expect(attempts, 2);
    },
  );

  test('deadline also covers a body arriving after early headers', () async {
    final body = StreamController<List<int>>();
    final headersSent = Completer<void>();
    final transport = _bounded(
      () => MockClient.streaming((_, _) async {
        headersSent.complete();
        return http.StreamedResponse(
          body.stream,
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final auth = _auth(transport);
    addTearDown(transport.close);
    addTearDown(auth.dispose);

    final future = _login(auth, _short);
    await headersSent.future;
    await expectLater(future, throwsA(isA<AuthRetryableFetchException>()));
    body.add(utf8.encode(_sessionJson('too-late')));
    await body.close();
    await Future<void>.delayed(Duration.zero);
    expect(auth.currentSession, isNull);
  });

  test(
    'a logout or superseding operation before response discards it',
    () async {
      final pending = Completer<http.Response>();
      var current = true;
      final transport = _bounded(() => MockClient((_) => pending.future));
      final auth = _auth(transport);
      addTearDown(transport.close);
      addTearDown(auth.dispose);

      final future = _login(auth, _long, isCurrent: () => current);
      current = false;
      pending.complete(_success('obsolete'));
      await expectLater(future, throwsA(isA<AuthRetryableFetchException>()));
      expect(auth.currentSession, isNull);
    },
  );

  test('unrelated requests bypass the isolated password transport', () async {
    final transport = _bounded(
      () => throw StateError('not a password request'),
    );
    addTearDown(transport.close);
    final scope = PasswordLoginBudget(_long, isCurrent: () => true);
    final outcome = await scope.inScope(
      () => transport.get(_origin.resolve('/rest/v1/fixture')),
    );
    expect(outcome.body, 'base');
  });

  test(
    'oversized password response is refused before reaching the SDK',
    () async {
      final transport = _bounded(
        () => MockClient((_) async => _success('oversize')),
        size: 40,
      );
      final auth = _auth(transport);
      addTearDown(transport.close);
      addTearDown(auth.dispose);
      await expectLater(
        _login(auth, _long),
        throwsA(isA<AuthRetryableFetchException>()),
      );
      expect(auth.currentSession, isNull);
    },
  );

  test(
    'failed transport cleanup does not mask a response or timeout',
    () async {
      final pending = Completer<http.Response>();
      var call = 0;
      final transport = _bounded(
        () => _CloseFailureClient(
          MockClient((_) async {
            if (call++ == 0) return _success('accepted');
            return pending.future;
          }),
        ),
      );
      final auth = _auth(transport);
      addTearDown(transport.close);
      addTearDown(auth.dispose);
      await _login(auth, _long);
      expect(auth.currentUser?.id, 'accepted');
      await expectLater(
        _login(auth, _short),
        throwsA(
          isA<AuthRetryableFetchException>().having(
            (error) => error.message,
            'message',
            contains('TimeoutException'),
          ),
        ),
      );
      pending.complete(_success('not-accepted'));
      await Future<void>.delayed(Duration.zero);
      expect(auth.currentUser?.id, 'accepted');
    },
  );

  test('cleanup will not clear a newer sign-in for the same user', () async {
    var attempt = 0;
    var signOuts = 0;
    final transport = PasswordLoginClient(
      supabaseOrigin: _origin,
      baseClient: MockClient((request) async {
        expect(request.url.path, '/auth/v1/logout');
        signOuts++;
        return http.Response('', 204);
      }),
      passwordClientFactory: () => MockClient(
        (_) async => http.Response(
          _sessionJson(
            'fixture-user',
          ).replaceFirst('fixture-token-', 'fixture-token-${++attempt}-'),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    final auth = _auth(transport);
    addTearDown(transport.close);
    addTearDown(auth.dispose);
    await _login(auth, _long);
    final rejected = auth.currentSession!.accessToken;
    await _login(auth, _long);
    final current = auth.currentSession!.accessToken;
    expect(current, isNot(rejected));

    Future<void> cleanup(String token) => discardRejectedPasswordSession(
      issuedToken: token,
      currentToken: () => auth.currentSession?.accessToken,
      signOut: () => auth.signOut(scope: SignOutScope.local),
    );
    await cleanup(rejected);
    expect(auth.currentSession!.accessToken, current);
    expect(signOuts, 0);
    await cleanup(current);
    expect(auth.currentSession, isNull);
    expect(signOuts, 1);
  });
}
