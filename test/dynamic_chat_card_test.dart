import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

  test('rejects excessive nesting', () {
    Object root = {'type': 'text', 'text': 'deep'};
    for (var i = 0; i < 10; i++) {
      root = {'type': 'column', 'children': [root]};
    }
    expect(DynamicChatCard.valid(root, 0, [100]), isFalse);
  });
}
