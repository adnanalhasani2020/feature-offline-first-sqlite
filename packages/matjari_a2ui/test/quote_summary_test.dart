import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';

void main() {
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
