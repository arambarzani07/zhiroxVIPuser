import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/widgets/zhirox_shell.dart';

void main() {
  testWidgets('owner navigation is right to left and selects four tabs', (tester) async {
    var selected = 0;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (context, setState) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: ZhiroxAppShell(
            index: selected,
            onSelected: (index) => setState(() => selected = index),
            pages: const [
              Text('page-home'), Text('page-market'),
              Text('page-security'), Text('page-control'),
            ],
            destinations: const [
              ZhiroxDestination(label: 'سەرەکی', icon: Icons.home_outlined, selectedIcon: Icons.home),
              ZhiroxDestination(label: 'مارکێتەکان', icon: Icons.storefront_outlined, selectedIcon: Icons.storefront),
              ZhiroxDestination(label: 'پاراستن', icon: Icons.shield_outlined, selectedIcon: Icons.shield),
              ZhiroxDestination(label: 'کۆنترۆڵ', icon: Icons.tune_outlined, selectedIcon: Icons.tune),
            ],
          ),
        );
      }),
    ));
    const labels = ['سەرەکی', 'مارکێتەکان', 'پاراستن', 'کۆنترۆڵ'];
    for (var index = 0; index < labels.length - 1; index++) {
      expect(tester.getCenter(find.text(labels[index])).dx,
          greaterThan(tester.getCenter(find.text(labels[index + 1])).dx));
    }
    for (var index = 0; index < labels.length; index++) {
      await tester.tap(find.text(labels[index]));
      await tester.pumpAndSettle();
      expect(selected, index);
    }
    expect(find.text('page-control'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
