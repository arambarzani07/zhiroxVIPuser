import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/widgets/owner_push_route_gate.dart';

const dashboard = Key('owner-dashboard');
const alerts = Key('critical-alerts');
const alert = {'zhirox_route': 'owner_critical_alerts'};

Widget app(
  Stream<Map<String, dynamic>> clicks,
  Map<String, dynamic>? Function() takePending,
) => MaterialApp(
  home: OwnerPushRouteGate(
    clicks: clicks,
    takePendingClick: takePending,
    criticalAlertsBuilder: (_) => const Scaffold(key: alerts),
    child: const Scaffold(key: dashboard),
  ),
);

void main() {
  testWidgets('a pending cold-start alert schedules navigation on its own', (
    tester,
  ) async {
    var pending = alert;
    await tester.pumpWidget(
      app(const Stream.empty(), () {
        if (pending.isEmpty) return null;
        final next = pending;
        pending = {};
        return next;
      }),
    );
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(alerts), findsOneWidget);
  });

  testWidgets('a live click schedules a frame on an idle owner dashboard', (
    tester,
  ) async {
    final clicks = StreamController<Map<String, dynamic>>(sync: true);
    addTearDown(() => unawaited(clicks.close()));
    await tester.pumpWidget(app(clicks.stream, () => null));
    await tester.pumpAndSettle();
    expect(find.byKey(dashboard), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    clicks.add({'type': 'not_an_owner_alert'});
    expect(tester.binding.hasScheduledFrame, isFalse);
    clicks.add({'type': 'owner_autopilot_recovery'});
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(alerts), findsOneWidget);
  });
}
