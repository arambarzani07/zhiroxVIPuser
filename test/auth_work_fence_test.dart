import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/services/auth_work_fence.dart';

void main() {
  test('a late profile result cannot resurrect a signed-out account', () async {
    final fence = AuthWorkFence();
    var name = 'before';
    final pending = Completer<String>();
    final session = fence.session;
    final ticket = fence.beginProfileRead();
    final update = pending.future.then((profile) {
      if (fence.ownsProfileRead(session, ticket)) name = profile;
    });
    fence.rotateSession();
    name = 'signed out';

    pending.complete('stale name');
    await update;
    expect(name, 'signed out');
    expect(fence.ownsSession(session), isFalse);
  });

  test('same-account sign-in still supersedes the old heartbeat', () {
    final fence = AuthWorkFence();
    final previous = fence.session;
    fence.rotateSession();
    expect(fence.ownsSession(previous), isFalse);
    expect(fence.ownsSession(fence.session), isTrue);
  });

  test('new profile requests and realtime updates invalidate older reads', () {
    final fence = AuthWorkFence();
    final session = fence.session;
    final old = fence.beginProfileRead();
    final latest = fence.beginProfileRead();
    expect(fence.ownsProfileRead(session, old), isFalse);
    expect(fence.ownsProfileRead(session, latest), isTrue);
    fence.invalidateProfileReads();
    expect(fence.ownsProfileRead(session, latest), isFalse);
    expect(fence.ownsSession(session), isTrue);
  });
}
