import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/screens/auth/owner_dashboard.dart';
import 'package:zhirox/widgets/app_design.dart';
import 'package:zhirox/widgets/dashboard_design.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'owner groups remain reachable with large Kurdish text ($dark)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppDesign.ownerDarkTheme : AppDesign.ownerLightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
              ),
              child: child!,
            ),
            home: const OwnerDashboard(home: Center(child: Text('health-fixture'))),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('health-fixture'), findsOneWidget);
        expect(find.byType(DashboardAction), findsNothing);
        const tabs = ['سەرەکی', 'مارکێتەکان', 'پاراستن', 'کۆنتڕۆڵ'];
        for (var i = 0; i < tabs.length - 1; i++) {
          expect(tester.getCenter(find.text(tabs[i])).dx,
              greaterThan(tester.getCenter(find.text(tabs[i + 1])).dx));
        }
        final sections = {
          'مارکێتەکان': ['بەڕێوەبەرانی مارکێت', 'پلان و تایبەتمەندی', 'مۆڵەتی هێنانەژوورەوە'],
          'پاراستن': ['دەسەڵاتەکانی خاوەن', 'ناوەندی پاراستن', 'پاشەکەوت و گەڕاندنەوە'],
          'کۆنتڕۆڵ': ['ڕووداوەکان', 'بۆتی تێلەگرام', 'ڕێکخستنی ئەپ و هەژمار'],
        };
        for (final entry in sections.entries) {
          await tester.tap(find.text(entry.key).last);
          await tester.pumpAndSettle();
          for (final label in entry.value) {
            final target = find.text(label);
            await tester.scrollUntilVisible(target, 180,
                scrollable: find.byType(Scrollable).first);
            expect(target, findsOneWidget);
            expect(tester.takeException(), isNull);
          }
        }
        await tester.tap(find.text('سەرەکی'));
        await tester.pumpAndSettle();
        expect(find.text('health-fixture'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
