import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/screens/auth/owner_permission_center_screen.dart';
import 'package:zhirox/services/owner_permission_service.dart';
import 'package:zhirox/security/owner_permission_registry.dart';
import 'package:zhirox/widgets/app_design.dart';

void main() {
  testWidgets(
    'permission search opens the matching group and preserves details',
    (tester) async {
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
      await tester.pumpWidget(
        MaterialApp(
          theme: AppDesign.ownerLightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OwnerPermissionCenterScreen(
              loadCatalog: () async =>
                  const OwnerPermissionCatalog(count: 1, permissions: [entry]),
            ),
          ),
        ),
      );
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
    },
  );

  testWidgets(
    'all 200 catalog entries load and Sorani search accepts Arabic keyboard letters',
    (tester) async {
      final entries = [
        for (final definition in ownerPermissionDefinitions)
          OwnerPermissionCatalogEntry(
            key: definition.key,
            label: definition.label,
            groupKey: definition.groupKey,
            groupLabel: definition.groupLabel,
            riskLevel: definition.riskLevel,
            scopes: definition.scopes.map((scope) => scope.name).toList(),
            requiresReason: definition.requiresReason,
            requiresReauth: definition.requiresReauth,
            requiresTypedConfirmation: definition.requiresTypedConfirmation,
            requiresTwoPersonApproval: definition.requiresTwoPersonApproval,
            active: true,
            allowedPlatform: false,
          ),
      ];
      expect(entries, hasLength(200));
      expect(entries.map((entry) => entry.key).toSet(), hasLength(200));
      expect(entries.map((entry) => entry.groupKey).toSet(), hasLength(14));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppDesign.ownerLightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OwnerPermissionCenterScreen(
              loadCatalog: () async => OwnerPermissionCatalog(
                count: entries.length,
                permissions: entries,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('200 دەسەڵاتی خاوەن'), findsOneWidget);
      expect(find.text('14 گرووپ • لیستی نوێی دەسەڵاتەکان'), findsOneWidget);

      final search = find.byType(TextField);
      await tester.ensureVisible(search);
      expect(Directionality.of(tester.element(search)), TextDirection.rtl);
      await tester.enterText(search, 'بِينيني داشبۆردي پلاتفۆرم');
      await tester.pumpAndSettle();
      final result = find.text('بینینی داشبۆردی پلاتفۆرم');
      expect(result, findsOneWidget);
      await tester.ensureVisible(result);
      await tester.tap(result);
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
