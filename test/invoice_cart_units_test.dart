import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/chat/mobile_invoice.dart';

void main() {
  final units = <Map>[
    {'id': 1, 'name': 'حبة', 'price': 10, 'factor': 1},
    {'id': 2, 'name': 'كرتون', 'price': 100, 'factor': 10},
  ];
  Future<void> open(WidgetTester tester, ValueChanged<List<num>?> done, {num stock = 50}) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(child: const Text('فتح'), onPressed: () async {
        done(await showDialog<List<num>>(context: context, builder: (_) =>
          InvoiceCartUnitsDialog(title: 'صنف', currency: 'YER', units: units,
            initial: const [2, 0], available: stock, maxLines: 100, gift: false,
            money: (n) => n.toString(), image: () => const Icon(Icons.inventory_2))));
      }))
    )));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
  }

  testWidgets('saves quantities in multiple units and computes the total', (tester) async {
    List<num>? saved;
    await open(tester, (value) => saved = value);
    final inputs = find.byType(TextField);
    expect(inputs, findsNWidgets(2));
    await tester.enterText(inputs.at(0), '5');
    await tester.enterText(inputs.at(1), '2');
    await tester.pumpAndSettle();
    expect(find.text('الإجمالي: 250 YER'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved, [5, 2]);
  });

  testWidgets('blocks combined quantity beyond available stock; cancel does not save', (tester) async {
    List<num>? saved;
    await open(tester, (value) => saved = value, stock: 12);
    await tester.enterText(find.byType(TextField).at(1), '2');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'حفظ')).onPressed, isNull);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
  });
}
