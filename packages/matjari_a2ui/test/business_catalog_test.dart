import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matjari_a2ui/business_catalog.dart';

void main() {
  testWidgets('custom A2UI catalog renders FL Chart and preserves values', (tester) async {
    Widget app(List<Map> points) => MaterialApp(home: Scaffold(
      body: SingleChildScrollView(child: MatjariChartSurface(points: points)),
    ));
    await tester.pumpWidget(app([{'label': 'مبيعات', 'value': 500},
      {'label': 'تكاليف', 'value': 250}]));
    await tester.pumpAndSettle();
    expect(find.text('1. مبيعات: 500'), findsOneWidget);
    expect(find.text('2. تكاليف: 250'), findsOneWidget);
    final chart = tester.widget<BarChart>(find.byType(BarChart));
    expect(chart.data.barGroups.map((g) => g.barRods.single.toY).toList(), [1.0, 0.5]);
    await tester.pumpWidget(app([{'label': 'صفر', 'value': 0}]));
    await tester.pumpAndSettle();
    expect(find.text('1. صفر: 0'), findsOneWidget);
    expect(find.text('1. مبيعات: 500'), findsNothing);
    expect(tester.widget<BarChart>(find.byType(BarChart)).data.barGroups.single.barRods.single.toY, 0);
    await tester.pumpWidget(app([{'label': 'invalid', 'value': double.nan}]));
    await tester.pumpAndSettle();
    expect(find.byType(BarChart), findsNothing);
    expect(find.text('بيانات المخطط غير صالحة.'), findsOneWidget);
  });
}
