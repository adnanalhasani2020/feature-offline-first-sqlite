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

  test('unit scales use exact conversion and largest available unit stock', () {
    final hierarchy = <Map>[
      {'factor': 1}, {'factor': 12}, {'factor': 120}, {'factor': 1200},
    ];
    final scales = invoiceUnitScales(hierarchy, 370);
    expect(scales.map((s) => s.limit), [11, 9, 3, 0]);
    expect(invoiceCarryQuantities([12, 9, 0, 0], hierarchy, scales), [0, 0, 1, 0]);
    expect(invoiceUnitScales(hierarchy, 7).map((s) => s.limit), [7, 0, 0, 0]);
    expect(invoiceUnitScales(hierarchy, 0).map((s) => s.limit), [0, 0, 0, 0]);
  });

  test('untracked and non-integral conversions are not falsely capped', () {
    final unusual = <Map>[{'factor': 1}, {'factor': 5}, {'factor': 12}];
    expect(invoiceUnitScales(unusual, 50).map((s) => s.limit), [4, 10, 4]);
    expect(invoiceUnitScales(unusual, null).map((s) => s.limit), [4, null, null]);
  });

  testWidgets('typing a full carton carries the smaller unit to the carton', (tester) async {
    List<num>? saved;
    await open(tester, (value) => saved = value);
    await tester.enterText(find.byType(TextField).at(0), '10');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text, '0');
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text, '1');
    await tester.ensureVisible(find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved, [0, 1]);
  });

  testWidgets('saves quantities in multiple units and computes the total', (tester) async {
    List<num>? saved;
    await open(tester, (value) => saved = value);
    final inputs = find.byType(TextField);
    expect(inputs, findsNWidgets(2));
    await tester.enterText(inputs.at(0), '5');
    await tester.enterText(inputs.at(1), '2');
    await tester.pumpAndSettle();
    expect(find.text('الإجمالي: 250 YER'), findsOneWidget);
    await tester.ensureVisible(find.text('حفظ'));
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
