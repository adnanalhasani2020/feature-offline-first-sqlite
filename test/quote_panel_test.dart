import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/quote_panel.dart';

class QuoteStub implements QuoteService {
  final digest = 'a' * 64;
  bool current = true,external=false,feeMissing=false;
  String stage = 'offered';
  int reads = 0;
  num quantity = 2;
  final calls = <List<Object?>>[];
  @override
  Future<Map> quotes(int account, int? company, int? before) async {
    reads++;
    return {'rows': [
      {'id': 9, 'number': 'SO9', 'state': 'draft', 'stage': stage,
        'offer_current': current, 'offer_digest': digest, 'total': 600,
        'currency': 'YER', 'fulfillment': 'pickup', 'payment_method': 'credit',
        'lines': [{'name': 'سكر', 'quantity': quantity, 'unit': 'كيلو', 'price_unit': 300, 'total': 600}]}
    ]};
  }

  @override
  Future<void> decideQuote(int account, int? company, int order, String action, String? digest) async {
    calls.add([account, company, order, action, digest]);
  }
}

class MerchantInboxStub extends QuoteStub implements MerchantOrderInboxService {
  final statuses=<String>[];
  String? payment='credit';
  @override
  Future<Map> merchantOrderInbox(int company,String status,{int? before})async{
    expect(company,2);
    statuses.add(status);
    return parseMerchantOrderInbox({'rows':[
      {'id':9,'account_id':4,'customer':'عميل البقالة','account_state':'active',
       'number':'SO9','state':'draft','stage':stage,'offer_current':current,
       'offer_digest':digest,'preview_digest':digest,'total':600,'currency':'YER',
       'fulfillment':feeMissing?'delivery':'pickup','payment_method':payment,
       if(external)'intermerchant':true,
       if(feeMissing)'delivery_fee_required':true,
       'lines':[{'name':'سكر','quantity':2,'unit':'كيلو','price_unit':300,'total':600}]}
    ]},before);
  }
}

void main() {
  test('merchant inbox rejects foreign or malformed account and cursor data',(){
    expect(()=>parseMerchantOrderInbox({'rows':[{'id':9,'account_id':0,'customer':'A','lines':[]}]},null),
      throwsA(isA<ChatFailure>()));
    expect(()=>parseMerchantOrderInbox({'rows':[],'next_before_id':10},10),throwsA(isA<ChatFailure>()));
  });
  testWidgets('merchant queue reuses quote review with scoped publish and confirm', (tester) async {
    final stub=MerchantInboxStub()..stage='requested'..current=false;
    int? opened;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:QuotePanel(
      service:stub,account:0,company:2,merchantInbox:true,close:(){},draft:(_){},
      openCustomer:(id,name){opened=id;},
    ))));
    await tester.pumpAndSettle();
    expect(stub.statuses,['open']);
    expect(find.text('عميل البقالة'),findsOneWidget);
    await tester.tap(find.byTooltip('محادثة العميل'));
    expect(opened,4);
    final scroll=find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('نشر عرض السعر'),120,scrollable:scroll);
    await tester.tap(find.text('نشر عرض السعر'));
    await tester.pumpAndSettle();
    expect(stub.calls,isEmpty);
    await tester.scrollUntilVisible(find.text('تأكيد نشر عرض السعر'),120,scrollable:scroll);
    await tester.tap(find.text('تأكيد نشر عرض السعر'));
    await tester.pumpAndSettle();
    expect(stub.calls.single,[4,2,9,'publish',stub.digest]);
    stub.stage='accepted';stub.current=true;
    await tester.tap(find.byTooltip('تحديث العروض'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('تأكيد البيع الآجل'),120,scrollable:scroll);
    expect(find.text('تأكيد البيع الآجل'),findsOneWidget);
    stub.payment='cash';
    await tester.tap(find.byTooltip('تحديث العروض'));
    await tester.pumpAndSettle();
    expect(find.text('تأكيد البيع الآجل'),findsNothing);
  });

  testWidgets('narrow merchant quote never confirms a partner offer or missing delivery fee',(tester)async{
    tester.view.physicalSize=const Size(360,820);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final stub=MerchantInboxStub()..external=true..stage='accepted';
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:QuotePanel(
      service:stub,account:0,company:2,merchantInbox:true,close:(){},draft:(_){},
    ))));
    await tester.pumpAndSettle();
    expect(find.text('عرض شريك غير ملزم'),findsOneWidget);
    expect(find.byType(MatjariBusinessTable),findsNothing);
    expect(find.text('تأكيد البيع الآجل'),findsNothing);
    expect(tester.takeException(),isNull);
    stub..external=false..feeMissing=true..stage='requested';
    await tester.tap(find.byTooltip('تحديث العروض'));
    await tester.pumpAndSettle();
    expect(find.textContaining('بانتظار اختيار الناقل'),findsOneWidget);
    expect(find.text('نشر عرض السعر'),findsNothing);
    expect(stub.calls,isEmpty);
  });

  late QuoteStub service;
  String? draft;
  Future<void> open(WidgetTester tester, {int? company, bool current = true, Duration? interval}) async {
    service = QuoteStub()..current = current;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: QuotePanel(
      service: service, account: 4, company: company, close: () {}, refreshInterval: interval,
      draft: (text) => draft = text))));
    await tester.pumpAndSettle();
  }

  testWidgets('automatic refresh updates stage but pauses during confirmation', (tester) async {
    await open(tester, interval: const Duration(seconds: 20));
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.ensureVisible(find.text('قبول العرض'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قبول العرض'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    expect(service.reads, 1);
    await tester.ensureVisible(find.text('تراجع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    service.stage = 'accepted';
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    expect(service.reads, 2);
    expect(find.text('SO9'), findsOneWidget);
    expect(find.text('وافق العميل'), findsOneWidget);
    expect(find.text('600 YER'), findsWidgets);
    expect(find.text('توجد تحديثات جديدة على الطلبات.'), findsOneWidget);
    expect(find.text('قبول العرض'), findsNothing);
    expect(service.calls, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('accept only after confirmation and reload exact quote', (tester) async {
    await open(tester);
    expect(find.text('رفض الطلب'), findsNothing);
    expect(find.text('SO9'), findsOneWidget);
    expect(find.text('600 YER'), findsWidgets);
    await tester.ensureVisible(find.text('قبول العرض'));
    await tester.ensureVisible(find.text('قبول العرض'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قبول العرض'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
    await tester.ensureVisible(find.text('تأكيد قبول العرض'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد قبول العرض'));
    await tester.pumpAndSettle();
    expect(service.calls.single, [4, null, 9, 'accept', service.digest]);
    expect(service.reads, 2);
  });

  testWidgets('quote table shows fractional Odoo quantity without local calculation', (tester) async {
    await open(tester);
    service.quantity = 2.75;
    await tester.tap(find.byTooltip('تحديث العروض'));
    await tester.pumpAndSettle();
    expect(find.byType(MatjariBusinessTable), findsOneWidget);
    expect(find.text('2.75'), findsOneWidget);
    expect(find.text('300'), findsOneWidget);
    expect(find.text('600 YER'), findsWidgets);
    expect(service.calls, isEmpty);
  });

  testWidgets('stale quote permits negotiation without a write', (tester) async {
    await open(tester, current: false);
    expect(find.text('قبول العرض'), findsNothing);
    await tester.ensureVisible(find.text('طلب تعديل الكمية برسالة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('طلب تعديل الكمية برسالة'));
    expect(draft, contains('SO9'));
    expect(service.calls, isEmpty);
  });

  testWidgets('merchant rejection can be cancelled', (tester) async {
    await open(tester, company: 2);
    expect(find.text('قبول العرض'), findsNothing);
    expect(find.text('سحب الطلب'), findsNothing);
    await tester.ensureVisible(find.text('رفض الطلب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رفض الطلب'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('تراجع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
    expect(find.text('تأكيد رفض الطلب'), findsNothing);
  });
}
