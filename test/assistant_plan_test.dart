import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/assistant_chat.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'discuss_test.dart' show FakeFinancialAssistant;

class _Inbox extends OdooDiscuss {
  _Inbox():super('http://127.0.0.1:8070');
  final statuses=<String>[];
  @override Future<int?> merchantCompany()async=>7;
  @override Future<Map> merchantOrderInbox(int company,String status,{int? before})async{
    statuses.add(status);
    return {'rows':<Map>[],'next_before_id':null};
  }
}

void main() {
  final api=OdooDiscuss('http://127.0.0.1:8070');
  test('Arabic plans preserve order and compound labels',(){
    expect(localAssistantPlan('أشتي الفواتير، ثم المدفوعات',api)?.steps,
        [MerchantAssistantTool.invoices,MerchantAssistantTool.payments]);
    expect(localAssistantPlan('المخزون ثم الأرباح والخسائر',api)?.steps,
        [MerchantAssistantTool.stock,MerchantAssistantTool.profitSummary]);
    expect(localAssistantPlan('الأرباح والخسائر',api),isNull);
    expect(localAssistantPlan('راجع متجري',api)?.steps.length,4);
    expect(localAssistantPlan('راجع حساباتي',api)?.steps.length,3);
    expect(localAssistantPlan('راجع البضاعة',api)?.steps.length,3);
    expect(localAssistantPlan('فواتيري ثم أرسل مبلغاً',api),isNull);
    expect(localAssistantPlan('فواتيري ومدفوعاتي ثم فواتيري',api)?.steps.length,2);
    expect(localAssistantPlan('فواتيري ومدفوعاتي ثم المخزون',FakeFinancialAssistant()),isNull);
  });
  test('validated suggestions cannot add missing or unrecognized actions',(){
    expect(suggestedPlan('dailyBrief,orders',api)?.external,true);
    for(final value in ['orders,delete','orders,orders','orders,','orders,stock,expiry,credit,stores']){
      expect(suggestedPlan(value,api),isNull);
    }
    expect(suggestedPlan('invoices,orders',FakeFinancialAssistant()),isNull);
  });
  test('brief restricts company, hides unauthorized counts and rejects malformed data',(){
    final data={'company_id':7,'company':'النور','incoming':2,'orders':{'requested':3},'expiry':6};
    final brief=MerchantBrief.read(7,data);
    expect(brief.requested,3);
    expect(brief.expiry,isNull);
    expect(brief.vouchers,isNull);
    expect(MerchantBrief.read(7,{...data,'stock':true}).expiry,6);
    expect(()=>MerchantBrief.read(8,data),throwsFormatException);
    expect(()=>MerchantBrief.read(7,{...data,'incoming':-1}),throwsFormatException);
  });
  testWidgets('user opens each tool separately without selecting an account or sending a question',(tester)async{
    final service=FakeFinancialAssistant();
    await tester.pumpWidget(MaterialApp(home:AssistantChatPage(service:service)));
    await tester.enterText(find.byType(TextField),'فواتيري ومدفوعاتي');
    await tester.tap(find.byTooltip('إرسال السؤال'));
    await tester.pumpAndSettle();
    expect(find.text('خطوات طلبك'),findsOneWidget);
    final first=find.widgetWithText(ListTile,'فواتيري');
    await tester.ensureVisible(first);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('الخطوات 1/2'),findsOneWidget);
    await tester.tap(find.text('التالي · مدفوعاتي'));
    await tester.pumpAndSettle();
    expect(find.text('الخطوات 2/2'),findsOneWidget);
    expect(service.account,isNull);
    expect(service.question,isNull);
  });
  testWidgets('order links open the selected inbox filter',(tester)async{
    final service=_Inbox();
    for(final status in ['requested','accepted']){
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(
        child:AssistantMerchantCard(key:ValueKey(status),service:service,
          tool:MerchantAssistantTool.orders,orderStatus:status)))));
      await tester.pumpAndSettle();
      expect(service.statuses.last,status);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
