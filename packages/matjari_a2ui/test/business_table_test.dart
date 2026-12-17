import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_a2ui/business_catalog.dart';

void main() {
  testWidgets('A2UI table renders Arabic rows and updates without stale values', (tester) async {
    Widget app(List<List<String>> rows) => MaterialApp(home: Scaffold(
      body: SingleChildScrollView(child: MatjariTableSurface(
        headers: const ['الصنف', 'الكمية', 'الإجمالي'], rows: rows,
      )),
    ));
    await tester.pumpWidget(app([['سكر', '2.75', '1925 YER']]));
    await tester.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('سكر'), findsOneWidget);
    expect(find.text('2.75'), findsOneWidget);
    expect(find.text('1925 YER'), findsOneWidget);
    await tester.pumpWidget(app([['أرز', '1', '700 YER']]));
    await tester.pumpAndSettle();
    expect(find.text('سكر'), findsNothing);
    expect(find.text('أرز'), findsOneWidget);
    await tester.pumpWidget(app([]));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد بيانات.'), findsOneWidget);
    await tester.pumpWidget(app([['invalid']]));
    await tester.pumpAndSettle();
    expect(find.text('بيانات الجدول غير صالحة.'), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
  });

  test('rejects oversized, ragged and non-string table data', () {
    expect(MatjariBusinessTable.valid(['A'], [[1]]), isFalse);
    expect(MatjariBusinessTable.valid(['A'], [['x', 'y']]), isFalse);
    expect(MatjariBusinessTable.valid(['A'], List.generate(31, (_) => ['x'])), isFalse);
    expect(MatjariBusinessTable.valid(['A'], [['2.75']]), isTrue);
  });
}
