import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:zhirox/providers/auth_provider.dart';
import 'package:zhirox/screens/auth/login_screen.dart';

class _FakeOwnerAuth extends ChangeNotifier implements AuthProvider {
  final attempts = <Completer<bool>>[];

  @override
  bool get isLoading => false;

  @override
  Future<bool> login(String phone, String password) {
    final attempt = Completer<bool>();
    attempts.add(attempt);
    return attempt.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _fill(WidgetTester tester, _FakeOwnerAuth auth) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: const MaterialApp(home: LoginScreen()),
    ),
  );
  await tester.enterText(
    find.byType(TextFormField).first,
    'fixture@example.test',
  );
  await tester.enterText(find.byType(TextFormField).last, 'fixture password');
}

VoidCallback _send(WidgetTester tester) {
  final field = tester.widget<TextField>(find.byType(TextField).last);
  return () => field.onSubmitted!('fixture password');
}

void main() {
  testWidgets('keyboard submission cannot start a second pending login', (
    tester,
  ) async {
    final auth = _FakeOwnerAuth();
    await _fill(tester, auth);
    final send = _send(tester);
    send();
    send();
    expect(auth.attempts, hasLength(1));
    auth.attempts.single.complete(false);
    await tester.pump();
    send();
    expect(auth.attempts, hasLength(2));
    auth.attempts.last.complete(false);
    await tester.pump();
  });

  testWidgets('lockout countdown is visible in Sorani', (tester) async {
    final auth = _FakeOwnerAuth();
    await _fill(tester, auth);
    _send(tester)();
    const message = 'تکایە 2:51 خولەک چاوەڕێ بکە';
    auth.attempts.single.completeError(message);
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
  });

  testWidgets('unexpected technical errors are not displayed verbatim', (
    tester,
  ) async {
    final auth = _FakeOwnerAuth();
    await _fill(tester, auth);
    _send(tester)();
    const message = 'fixture server diagnostic marker';
    auth.attempts.single.completeError(StateError(message));
    await tester.pumpAndSettle();
    expect(find.text(message), findsNothing);
    expect(
      find.text('نەتوانرا بچیتە ژوورەوە. دووبارە هەوڵ بدە.'),
      findsOneWidget,
    );
  });

  testWidgets('account state stays generic in login feedback', (tester) async {
    final auth = _FakeOwnerAuth();
    await _fill(tester, auth);
    _send(tester)();
    const message = 'ئەم هەژمارە هێشتا پەسەند نەکراوە';
    auth.attempts.single.completeError(message);
    await tester.pumpAndSettle();
    expect(find.text(message), findsNothing);
    expect(
      find.text('نەتوانرا بچیتە ژوورەوە. دووبارە هەوڵ بدە.'),
      findsOneWidget,
    );
  });
}
