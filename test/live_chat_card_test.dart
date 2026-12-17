import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/live_chat_card.dart';

Map<String, dynamic> card(String value) => {
  'version': 1, 'root': {'type': 'column', 'children': [
    {'type': 'text', 'text': value},
    {'type': 'input', 'field': 'note', 'label': 'Note'},
    {'type': 'button', 'label': 'Submit', 'action': 'submit', 'requires': ['note']},
  ]},
};

void main() {
  testWidgets('dispatch receives a snapshot and reloads confirmed data', (tester) async {
    var reads = 0;
    final received = <Map<String, String>>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LiveChatCard(
      load: () async => card('Revision ${++reads}'),
      actions: {'submit': (values) async {received.add(values);}},
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Revision 1'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'example');
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(received.single, {'note': 'example'});
    expect(find.text('Revision 2'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Submit')).onPressed, isNull);
  });

  testWidgets('uncertain action clears card and requires refresh', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LiveChatCard(
      load: () async => card('Revision'),
      actions: {'submit': (_) async {throw StateError('unknown result');}},
    ))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'example');
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(find.text('Submit'), findsNothing);
    expect(find.text('لم يتأكد الإجراء. حدّث البطاقة قبل إعادة المحاولة.'), findsOneWidget);
    await tester.tap(find.byTooltip('تحديث البطاقة'));
    await tester.pumpAndSettle();
    expect(find.text('Submit'), findsOneWidget);
  });

  testWidgets('late results after disposal are ignored', (tester) async {
    final pending = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LiveChatCard(
      load: () => pending.future,
    ))));
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(card('Late'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
