import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/assistant_chat.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'discuss_test.dart' show FakeFinancialAssistant;

class _Accounts extends FakeFinancialAssistant {
  bool changed=false;
  @override Future<MerchantChatAccountsPage> assistantMerchants({int? before})async=>
    MerchantChatAccountsPage([
      MerchantChatAccount(12,changed?8:4,'متجر النور'),
      const MerchantChatAccount(31,4,'متجر النور'),
    ],null);
}

Future<void> send(WidgetTester tester,String value)async{
  await tester.enterText(find.byType(TextField).last,value);
  await tester.tap(find.byTooltip('إرسال السؤال'));
  await tester.pumpAndSettle();
}

void main(){
  testWidgets('Arabic follow-ups navigate locally without contacting a provider',(tester)async{
    final service=FakeFinancialAssistant();
    await tester.pumpWidget(MaterialApp(home:AssistantChatPage(service:service)));
    MerchantAssistantTool current()=>tester.widget<AssistantAccountToolCard>(find.byType(AssistantAccountToolCard)).tool;
    await send(tester,'فواتيري ومدفوعاتي');
    await send(tester,'الخطوة ٢');
    expect(current(),MerchantAssistantTool.payments);
    await send(tester,'السابق');
    expect(current(),MerchantAssistantTool.invoices);
    await send(tester,'التالي');
    expect(current(),MerchantAssistantTool.payments);
    await send(tester,'ارجع للفواتير');
    expect(current(),MerchantAssistantTool.invoices);
    await send(tester,'الخطوة الثالثة');
    expect(find.text('اختر خطوة من 1 إلى 2.'),findsOneWidget);
    await send(tester,'إيش باقي؟');
    expect(find.text('فتحت كل الأدوات. يمكنك الرجوع لأي خطوة.'),findsOneWidget);
    await tester.tap(find.byTooltip('مسح المحادثة'));
    await tester.pumpAndSettle();
    await send(tester,'التالي');
    expect(find.textContaining('لا توجد خطوات نشطة'),findsOneWidget);
    expect(service.question,isNull);
    expect(service.account,isNull);
  });

  testWidgets('same merchant requires fresh exact match and explicit opening',(tester)async{
    final service=_Accounts();
    await tester.pumpWidget(MaterialApp(home:AssistantChatPage(service:service)));
    await send(tester,'فواتيري');
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('متجر النور — 12').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('عرض المستندات'));
    await tester.pumpAndSettle();
    expect(service.account,12);
    service.account=null;
    await send(tester,'ومدفوعاتي عند نفس التاجر؟');
    expect(service.account,isNull);
    await tester.tap(find.text('نفس الحساب · متجر النور — 12'));
    await tester.pumpAndSettle();
    expect(service.account,isNull);
    await tester.tap(find.text('عرض المستندات'));
    await tester.pumpAndSettle();
    expect(service.payments,true);
    expect(service.account,12);
    service.changed=true;
    service.account=null;
    await send(tester,'فواتيري لنفس الحساب');
    expect(find.textContaining('لم يعد الحساب السابق متاحًا'),findsOneWidget);
    expect(find.byType(DropdownButtonFormField<int>),findsNothing);
    expect(service.account,isNull);
    await tester.tap(find.byTooltip('مسح المحادثة'));
    await tester.pumpAndSettle();
    await send(tester,'فواتيري لنفس الحساب');
    expect(find.textContaining('اختر حساب التاجر أولًا'),findsOneWidget);
    expect(service.question,isNull);
  });
}
