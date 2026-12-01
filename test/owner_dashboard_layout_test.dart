import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/screens/auth/owner_dashboard.dart';
import 'package:zhirox/widgets/app_design.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('Owner home mirrors every row and tab ($dark)', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppDesign.ownerDarkTheme : AppDesign.ownerLightTheme,
        home: const OwnerDashboard(),
      ));
      await tester.pumpAndSettle();
      const tabs = ['سەرەکی', 'چاودێری', 'فرمان', 'ڕێکخستن'];
      for (var i = 0; i < tabs.length - 1; i++) {
        expect(tester.getCenter(find.text(tabs[i])).dx,
            greaterThan(tester.getCenter(find.text(tabs[i + 1])).dx));
      }
      for (final id in ['monitor', 'markets', 'accounts', 'security', 'commands', 'database', 'automation', 'update']) {
        final row = find.byKey(ValueKey('owner-row-$id'));
        await tester.scrollUntilVisible(row, 120, scrollable: find.byType(Scrollable).first);
        final icon = tester.getCenter(find.byKey(ValueKey('owner-icon-$id'))).dx;
        final textFinder = find.byKey(ValueKey('owner-label-$id'));
        final label = tester.getCenter(textFinder).dx;
        expect(tester.widget<Text>(textFinder).textAlign, TextAlign.right);
        expect(Directionality.of(tester.element(textFinder)), TextDirection.rtl);
        final chevron = tester.getCenter(find.byKey(ValueKey('owner-chevron-$id'))).dx;
        expect(icon, greaterThan(label));
        expect(label, greaterThan(chevron));
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('چاودێری'));
      await tester.pumpAndSettle();
      expect(find.text('تەندروستی و تۆماری سیستەم'), findsOneWidget);
      expect(find.text('ژێرخانی سیستەم'), findsOneWidget);
      await tester.tap(find.text('فرمان'));
      await tester.pumpAndSettle();
      expect(find.text('ڕووداوەکان'), findsOneWidget);
      expect(find.text('بەڕێوەبردنی کردارەکان'), findsOneWidget);
      final query = find.byKey(const ValueKey('owner-command-query'));
      await tester.enterText(query, 'پاشەکەوت بپشکنە');
      await tester.pumpAndSettle();
      expect(find.text('کۆنترۆڵی داتابەیس'), findsOneWidget);
      expect(find.text('ڕووداوەکان'), findsNothing);
      await tester.enterText(query, 'سڕینەوەی هەموو داتا');
      await tester.pumpAndSettle();
      expect(find.text('ئەنجامەکان: 0'), findsOneWidget);
      expect(find.text('کۆنترۆڵی داتابەیس'), findsNothing);
      await tester.tap(find.byTooltip('سڕینەوەی گەڕان'));
      await tester.pumpAndSettle();
      expect(find.text('ڕووداوەکان'), findsOneWidget);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('سەرەکی'));
      await tester.pumpAndSettle();
      final markets = find.byKey(const ValueKey('owner-row-markets'));
      await tester.scrollUntilVisible(markets, -120, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(markets);
      await tester.tap(markets);
      await tester.pumpAndSettle();
      expect(find.text('بەڕێوەبەرانی مارکێت'), findsOneWidget);
      expect(find.text('پلان و تایبەتمەندی'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Owner home remains scrollable with large Kurdish text ($dark)', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppDesign.ownerDarkTheme : AppDesign.ownerLightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const OwnerDashboard(),
      ));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('owner-row-update')), 180,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('نوێکردنەوەی سیستەم'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
