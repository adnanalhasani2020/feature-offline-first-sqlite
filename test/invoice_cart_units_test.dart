import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/chat/mobile_invoice.dart';

import '../lib/chat/odoo_discuss.dart';

class _CartApi extends OdooDiscuss {
  _CartApi(this.units) : super('http://127.0.0.1:8070') {
    workspace = (id: 7, name: 'متجر', manager: true, invoice: true);
  }
  final List<Map> units;
  @override
  Future<Map> saleList({bool customers = false, String query = '', int after = 0}) async =>
      {'company': 7, 'currency': 'YER', 'more': false, 'rows': [
        if (!customers) {'id': 6, 'name': 'صابون', 'stock': 60, 'units': units},
      ]};
}

void main() {
  final units = <Map>[
    {'id': 1, 'name': 'حبة', 'price': 10, 'factor': 1},
    {'id': 2, 'name': 'كرتون', 'price': 100, 'factor': 10},
  ];
  Future<void> open(WidgetTester tester, ValueChanged<List<num>?> done, {num? stock = 50, List<num> initial = const [2, 0], List<Map>? choices}) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(child: const Text('فتح'), onPressed: () async {
        done(await showDialog<List<num>>(context: context, builder: (_) =>
          InvoiceCartUnitsDialog(title: 'صنف', currency: 'YER', units: choices ?? units,
            initial: initial, available: stock, maxLines: 100, gift: false,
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

  testWidgets('packing a full carton requires explicit confirmation', (tester) async {
    List<num>? saved;
    await open(tester, (value) => saved = value);
    await tester.enterText(find.byType(TextField).at(0), '10');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '10');
    final pack = find.text('تجميع في وحدات أكبر');
    await tester.ensureVisible(pack);
    await tester.pumpAndSettle();
    await tester.tap(pack);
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

  testWidgets('existing quantities stay in the requested units and Arabic digits edit independently', (tester) async {
    List<num>? saved;
    await open(tester, (v) => saved = v, initial: [12, 1]);
    final pieces = find.byKey(const ValueKey('invoice-qty-1'));
    final cartons = find.byKey(const ValueKey('invoice-qty-2'));
    expect(tester.widget<TextField>(pieces).controller!.text, '12');
    await tester.enterText(cartons, '٢');
    await tester.enterText(pieces, '١٥');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(cartons).controller!.text, '٢');
    expect(find.text('الإجمالي: 350 YER'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved, [15, 2]);
  });

  testWidgets('partial carton is editable when stock is below one full carton', (tester) async {
    List<num>? saved;
    await open(tester, (v) => saved = v, stock: 7);
    final cartons = find.byKey(const ValueKey('invoice-qty-2'));
    expect(tester.widget<TextField>(cartons).enabled, isTrue);
    await tester.enterText(cartons, '١');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'حفظ')).onPressed, isNull);
    await tester.enterText(cartons, '٠٫٥');
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved, [2, .5]);
  });

  testWidgets('plus works beyond the chart scale on untracked items', (tester) async {
    List<num>? saved;
    await open(tester, (v) => saved = v, stock: null, initial: [9, 24]);
    for (final button in [find.byTooltip('زيادة وحدة').first, find.byTooltip('زيادة وحدة').last]) {
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved, [10, 25]);
  });

  testWidgets('last column remains editable after scrolling on a small phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    List<num>? saved;
    await open(tester, (v) => saved = v, stock: 1000, initial: [2, 1, 0, 0],
      choices: [...units, {'id': 3, 'name': 'صندوق', 'price': 500, 'factor': 50},
        {'id': 4, 'name': 'حزمة', 'price': 1000, 'factor': 100}]);
    final last = find.byKey(const ValueKey('invoice-qty-4'));
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.enterText(last, '3');
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved, [2, 1, 0, 3]);
    expect(tester.takeException(), isNull);
  });

  test('invalid quantities cannot silently become a different number', () {
    for (final s in ['', 'NaN', '-1', '0x12', '١٫٢٫٣', '1,000', '10000000001']) {
      expect(parseInvoiceQuantity(s), isNull);
    }
    expect(parseInvoiceQuantity('۲۵٫۵'), 25.5);
  });

  testWidgets('invoice reopens both cart lines and counts them in base units', (t) async {
    t.view.physicalSize = const Size(1080, 2280);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = _CartApi(units);
    addTearDown(api.close);
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: MobileInvoice(api))));
    await t.pumpAndSettle();
    await t.tap(find.text('صابون'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('1 حبة  ·'));
    await t.pumpAndSettle();
    final pieces = find.byKey(const ValueKey('invoice-qty-1'));
    final cartons = find.byKey(const ValueKey('invoice-qty-2'));
    await t.enterText(pieces, '15');
    await t.enterText(cartons, '2');
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(InvoiceCartUnitsDialog), matching: find.text('حفظ')));
    await t.pumpAndSettle();
    expect(find.byTooltip('35 حبة'), findsOneWidget);
    expect(find.textContaining('15 حبة  ·'), findsOneWidget);
    await t.tap(find.textContaining('2 كرتون  ·'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(pieces).controller!.text, '15');
    expect(t.widget<TextField>(cartons).controller!.text, '2');
    await t.enterText(cartons, '3');
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(InvoiceCartUnitsDialog), matching: find.text('حفظ')));
    await t.pumpAndSettle();
    expect(find.byTooltip('45 حبة'), findsOneWidget);
    expect(find.textContaining('15 حبة  ·'), findsOneWidget);
    expect(find.textContaining('3 كرتون  ·'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
