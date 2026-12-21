import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/chat/assistant_chat.dart';
import '../lib/chat/odoo_discuss.dart';

void main() {
  final api = OdooDiscuss('http://127.0.0.1:8070');
  test('model controls order but cannot supply values or arbitrary operations', () {
    final spec = {'text':'متابعة', 'fields':['expiry','incoming'], 'actions':['stock'], 'panel':'orders'};
    final view = AssistantLayout.parse(spec, api)!;
    expect(view.fields, ['expiry','incoming']);
    expect(view.panel, MerchantAssistantTool.orders);
    expect(view.actions.single, MerchantAssistantTool.stock);
    expect(AssistantLayout.parse({...spec,'amount':30}, api), isNull);
    expect(AssistantLayout.parse({...spec,'actions':['delete']}, api), isNull);
    expect(AssistantLayout.parse({...spec,'fields':['expiry','expiry']}, api), isNull);
  });
  test('context excludes balances and account picks', () {
    expect(assistantContext([
      const AssistantTurn.question('طلباتي'),
      const AssistantTurn.reply(AssistantReply('balance','secret')),
      const AssistantTurn.question('اخترت حساب 99'),
      AssistantTurn.tool(MerchantAssistantTool.orders),
    ]), ['طلباتي','panel=orders']);
  });
  testWidgets('empty chat has no task picker', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: api)));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(ActionChip), findsNothing);
    expect(find.byTooltip('قائمة الأدوات'), findsNothing);
  });
}
