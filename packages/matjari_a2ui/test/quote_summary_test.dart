import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';

void main() {
  testWidgets('accounting summary displays scoped values without financial actions', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MatjariBalanceSummary(
      merchant: 'متجر النور', label: 'رصيد لصالحك', amount: '250 YER',
      date: '2026-12-17', account: '4',
    )))));
    await tester.pumpAndSettle();
    expect(find.text('متجر النور'), findsOneWidget);
    expect(find.text('250 YER'), findsOneWidget);
    expect(find.text('رقم الحساب: 4'), findsOneWidget);
    expect(find.text('رصيد محاسبي من أودو؛ ليس حد ائتمان أو إذناً بالشراء.'), findsOneWidget);
    expect(find.text('تحديث العرض'), findsNothing);
  });

  testWidgets('shared surface updates its visible rows', (tester) async {
    Widget app(List<String> lines) => MaterialApp(home: Scaffold(body: MatjariTextCard(lines: lines)));
    await tester.pumpWidget(app(['سكر', 'كيلو', 'بيانات إضافية']));
    await tester.pumpAndSettle();
    expect(find.text('سكر'), findsOneWidget);
    await tester.pumpWidget(app(['أرز', 'كيلو']));
    await tester.pumpAndSettle();
    expect(find.text('أرز'), findsOneWidget);
    expect(find.text('سكر'), findsNothing);
    expect(find.text('بيانات إضافية'), findsNothing);
  });

  testWidgets('official A2UI renders quote and dispatches only local refresh', (tester) async {
    var refreshes = 0;
    Widget app(String total) => MaterialApp(home: Scaffold(body: MatjariQuoteSummary(
      number: 'SO42', total: total, status: 'عرض سعر',
      onRefresh: () => refreshes++,
    )));
    await tester.pumpWidget(app('600 YER'));
    await tester.pumpAndSettle();
    expect(find.text('SO42'), findsOneWidget);
    expect(find.text('600 YER'), findsOneWidget);
    await tester.tap(find.text('تحديث العرض'));
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    await tester.pumpWidget(app('750 YER'));
    await tester.pumpAndSettle();
    expect(find.text('750 YER'), findsOneWidget);
    expect(find.text('600 YER'), findsNothing);
  });
}
