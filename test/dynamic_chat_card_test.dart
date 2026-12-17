import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'package:matjari_merchant/chat/dynamic_chat_card.dart';

void main() {
  Future<void> show(WidgetTester tester, Map<String, dynamic> document,
      [Map<String, VoidCallback> actions = const {}]) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DynamicChatCard(
      document: document, actions: actions))));
  }

  testWidgets('renders data and dispatches only registered actions', (tester) async {
    var calls = 0;
    await show(tester, {'version': 1, 'root': {'type': 'column', 'children': [
      {'type': 'metric', 'label': 'الرصيد', 'value': '100 YER'},
      {'type': 'progress', 'label': 'الحد', 'value': 0.5},
      {'type': 'button', 'label': 'تحديث', 'action': 'refresh'},
      {'type': 'button', 'label': 'حذف', 'action': 'unknown'},
    ]}}, {'refresh': () => calls++});
    expect(find.text('100 YER'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.5);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'حذف')).onPressed, isNull);
    await tester.tap(find.text('تحديث'));
    expect(calls, 1);
  });

  testWidgets('rejects unknown versions and invalid nodes', (tester) async {
    for (final doc in <Map<String, dynamic>>[
      {'version': 2, 'root': {'type': 'text', 'text': 'hidden'}},
      {'version': 1, 'root': {'type': 'script', 'text': 'hidden'}},
      {'version': 1, 'root': {'type': 'progress', 'label': 'hidden', 'value': 2}},
    ]) {
      await show(tester, doc);
      expect(find.text('محتوى تفاعلي غير مدعوم.'), findsOneWidget);
      expect(find.text('hidden'), findsNothing);
    }
  });

  testWidgets('form controls emit named values and table renders', (tester) async {
    final values = <String, String>{};
    final document = <String, dynamic>{'version': 1, 'root': {
      'type': 'column', 'children': [
        {'type': 'input', 'field': 'product', 'label': 'الصنف'},
        {'type': 'select', 'field': 'unit', 'label': 'الوحدة',
          'options': ['كيلو', 'حبة']},
        {'type': 'table', 'headers': ['الصنف', 'الكمية'],
          'rows': [['سكر', '2']]},
      ]}};
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      StatefulBuilder(builder: (context, update) => DynamicChatCard(
        document: document, values: values,
        onChanged: (field, value) => update(() => values[field] = value),
      )))));
    await tester.enterText(find.byType(TextFormField), 'رز');
    await tester.pump();
    expect(values['product'], 'رز');
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كيلو').last);
    await tester.pumpAndSettle();
    expect(values['unit'], 'كيلو');
    expect(find.text('سكر'), findsOneWidget);
  });

  test('rejects inconsistent table rows and duplicate options', () {
    expect(DynamicChatCard.valid({'type': 'table', 'headers': ['A'],
      'rows': [['A', 'B']]}, 0, [100]), isFalse);
    expect(DynamicChatCard.valid({'type': 'select', 'field': 'unit',
      'label': 'Unit', 'options': ['A', 'A']}, 0, [100]), isFalse);
  });

  testWidgets('bound text follows input and chart scales to maximum', (tester) async {
    final values = <String, String>{};
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      StatefulBuilder(builder: (context, update) => DynamicChatCard(
        document: {'version': 1, 'root': {'type': 'column', 'children': [
          {'type': 'input', 'field': 'name', 'label': 'Name'},
          {'type': 'bound_text', 'field': 'name', 'label': 'Preview'},
          {'type': 'bar_chart', 'points': [
            {'label': 'A', 'value': 5}, {'label': 'B', 'value': 10},
          ]},
        ]}}, values: values,
        onChanged: (field, value) => update(() => values[field] = value),
      )))));
    await tester.enterText(find.byType(TextFormField), 'سكر');
    await tester.pump();
    expect(find.text('Preview: سكر'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('1. A: 5'), findsOneWidget);
    expect(find.text('2. B: 10'), findsOneWidget);
    expect(find.byType(MatjariChartSurface), findsOneWidget);
  });

  test('rejects negative and nonfinite chart values', () {
    for (final value in [-1, double.infinity, double.nan]) {
      expect(DynamicChatCard.valid({'type': 'bar_chart', 'points': [
        {'label': 'A', 'value': value},
      ]}, 0, [100]), isFalse);
    }
  });

  testWidgets('conditional visibility, required fields and computed preview', (tester) async {
    final values = <String, String>{};
    var calls = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child:
      StatefulBuilder(builder: (context, update) => DynamicChatCard(
        document: {'version': 1, 'root': {'type': 'column', 'children': [
          {'type': 'input', 'field': 'qty', 'label': 'Quantity'},
          {'type': 'input', 'field': 'price', 'label': 'Price'},
          {'type': 'product_metric', 'left': 'qty', 'right': 'price', 'label': 'Total'},
          {'type': 'select', 'field': 'method', 'label': 'Method', 'options': ['cash', 'bank']},
          {'type': 'when', 'field': 'method', 'equals': 'bank',
            'child': {'type': 'text', 'text': 'Bank instructions'}},
          {'type': 'button', 'label': 'Confirm', 'action': 'confirm', 'requires': ['qty', 'price']},
        ]}}, values: values, actions: {'confirm': () => calls++},
        onChanged: (field, value) => update(() => values[field] = value),
      ))))));
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Confirm')).onPressed, isNull);
    expect(find.text('Bank instructions'), findsNothing);
    await tester.enterText(find.byType(TextFormField).at(0), '2');
    await tester.enterText(find.byType(TextFormField).at(1), '300');
    await tester.pump();
    expect(find.text('Total: 600.00'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('bank').last);
    await tester.pumpAndSettle();
    expect(find.text('Bank instructions'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirm'));
    await tester.tap(find.text('Confirm'));
    expect(calls, 1);
  });

  test('rejects invalid conditional descendants and required fields', () {
    expect(DynamicChatCard.valid({'type': 'when', 'field': 'method',
      'equals': 'bank', 'child': {'type': 'script'}}, 0, [100]), isFalse);
    expect(DynamicChatCard.valid({'type': 'button', 'label': 'Confirm',
      'action': 'confirm', 'requires': ['invalid field']}, 0, [100]), isFalse);
  });

  test('rejects excessive nesting', () {
    Object root = {'type': 'text', 'text': 'deep'};
    for (var i = 0; i < 10; i++) {
      root = {'type': 'column', 'children': [root]};
    }
    expect(DynamicChatCard.valid(root, 0, [100]), isFalse);
  });
}
