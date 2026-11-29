import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/screens/auth/owner_permission_center_screen.dart';
import 'package:zhirox/services/owner_permission_service.dart';
import 'package:zhirox/widgets/app_design.dart';

void main() {
  testWidgets('permission search opens the matching group and preserves details', (tester) async {
    const entry = OwnerPermissionCatalogEntry(
      key: 'fixture.read',
      label: 'پشکنینی تاقیکاری',
      groupKey: 'fixture',
      groupLabel: 'گرووپی تاقیکاری',
      riskLevel: 2,
      scopes: ['platform'],
      requiresReason: true,
      requiresReauth: true,
      requiresTypedConfirmation: true,
      requiresTwoPersonApproval: true,
      active: true,
      allowedPlatform: true,
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppDesign.ownerLightTheme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: OwnerPermissionCenterScreen(
          loadCatalog: () async => const OwnerPermissionCatalog(count: 1, permissions: [entry]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('دەسەڵاتی مارکێتەکان'), findsOneWidget);
    final search = find.byType(TextField);
    await tester.ensureVisible(search);
    await tester.enterText(search, 'fixture.read');
    await tester.pumpAndSettle();
    final permission = find.text('پشکنینی تاقیکاری');
    await tester.ensureVisible(permission);
    expect(permission, findsOneWidget);
    expect(find.text('fixture.read'), findsOneWidget); // query only
    await tester.tap(permission);
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('هۆکار پێویستە'), findsOneWidget);
    expect(find.text('پشتڕاستکردنەوەی ناسنامە'), findsOneWidget);
    expect(find.text('پشتڕاستکردنەوەی نووسراو'), findsOneWidget);
    expect(find.text('پەسەندی دوو کەس'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
