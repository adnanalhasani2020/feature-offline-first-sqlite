import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/remote_catalog_panel.dart';

class CatalogStub implements RemoteCatalogService {
  final calls = <List<Object>>[];
  @override
  Future<RemoteCatalogPage> remoteCatalog(int account, String query, {int after = 0}) async {
    calls.add([account, query, after]);
    return after == 0
      ? const RemoteCatalogPage([AssistantProduct(8, 'سكر', 'كيلو', null)], 8, quantityPrecision: 3)
      : const RemoteCatalogPage([AssistantProduct(9, 'أرز', 'كيلو', null)], null, quantityPrecision: 3);
  }
}

class OrderStub extends CatalogStub implements RemoteOrderService {
  final keys = <String>[];
  final requests = <Map<int, num>>[];
  @override
  Future<RemoteOrderOptions> remoteOrderOptions(int account) async {
    expect(account, 4);
    return const RemoteOrderOptions(['pickup'], ['credit'], null);
  }
  @override
  Future<String> submitRemoteOrder(int account, String key, Map<int, num> quantities,
      {String fulfillment = 'pickup', String paymentMethod = 'credit'}) async {
    expect(fulfillment, 'pickup');
    expect(paymentMethod, 'credit');
    expect(account, 4);
    keys.add(key);
    requests.add(Map.of(quantities));
    if (keys.length == 1) throw StateError('response lost');
    return 'SO42';
  }
}

void main() {
  test('native sale units preserve base stock unit and explicit selected unit in request',(){
    final raw={'pricing':'native_quotation','quantity_precision':3,'rows':[
      {'id':8,'name':'سكر','unit':'كيلو','base_unit_id':5,'sale_units':[
        {'id':5,'name':'كيلو','base_quantity':1},
        {'id':6,'name':'كيس','base_quantity':25},
      ]},
    ]};
    final product=parseRemoteCatalog(raw,0).products.single;
    expect(product.baseUnitId,5);
    expect(product.saleUnits.last.baseQuantity,25);
    expect(remoteOrderPayload(4,'a'*32,{8:2},units:{8:6})['lines'],
      [{'product_id':8,'quantity':2,'unit_id':6}]);
    expect(()=>remoteOrderPayload(4,'a'*32,{8:2},units:{9:6}),throwsA(isA<ChatFailure>()));
    expect(()=>parseRemoteCatalog({...raw,'rows':[
      {'id':8,'name':'سكر','unit':'كيلو','base_unit_id':5,'sale_units':[
        {'id':6,'name':'كيس','base_quantity':25},
      ]},
    ]},0),throwsA(isA<ChatFailure>()));
  });

  test('stock snapshot honors optional quantity publication and never infers availability', () {
    final raw=<String,dynamic>{
      'pricing':'native_quotation','quantity_precision':3,
      'availability_source':'warehouse_snapshot','availability_guaranteed':false,
      'availability_as_of':'2026-12-17 10:00:00','rows':[
        {'id':8,'name':'سكر','unit':'كيلو','availability':'available','available_quantity':2.5},
        {'id':9,'name':'رز','unit':'كيلو','availability':'out_of_stock'},
        {'id':10,'name':'شاي','unit':'علبة','availability':'not_tracked'},
      ],
    };
    final page=parseRemoteCatalog(raw,0);
    expect(page.availabilityAsOf,'2026-12-17 10:00:00');
    expect(page.products.first.availability,'available');
    expect(page.products.first.availableQuantity,2.5);
    expect(page.products[1].availability,'out_of_stock');
    expect(page.products[1].availableQuantity,isNull);
    expect(page.products.last.availability,'not_tracked');
    expect(parseRemoteCatalog({...raw,'availability_guaranteed':true},0).products.first.availability,isNull);
    expect(parseRemoteCatalog({...raw,'availability_as_of':null},0).products.first.availableQuantity,isNull);
    final wrong=parseRemoteCatalog({...raw,'rows':[
      {'id':8,'name':'سكر','unit':'كيلو','availability':'out_of_stock','available_quantity':10},
    ]},0);
    expect(wrong.products.first.availableQuantity,isNull);
  });

  test('native options require approved methods and complete delivery address', () {
    final data = <String, dynamic>{
      'fulfillment': ['pickup', 'delivery'], 'payment_methods': ['credit', 'bank'],
      'cash_checkout_supported': false, 'bank_checkout_supported': false,
      'delivery_address': {'street': 'شارع 1', 'city': 'إب', 'country': 'اليمن'},
    };
    final options = parseRemoteOrderOptions(data);
    expect(options.paymentMethods, ['credit', 'bank']);
    expect(options.address, contains('إب'));
    expect(() => parseRemoteOrderOptions({...data, 'delivery_address': null}), throwsA(isA<ChatFailure>()));
    expect(() => parseRemoteOrderOptions({...data, 'payment_methods': ['unknown']}), throwsA(isA<ChatFailure>()));
    expect(remoteOrderPayload(4, 'a' * 32, {8: 0.5}, fulfillment: 'delivery', paymentMethod: 'bank'),
      {'account_id': 4, 'key': 'a' * 32, 'fulfillment': 'delivery',
       'payment_method': 'bank', 'lines': [{'product_id': 8, 'quantity': 0.5}]});
  });

  test('Odoo quantity precision accepts exact decimals and Arabic digits', () {
    expect(parseOdooQuantity('٥', 0), 5);
    expect(parseOdooQuantity('٢٫٧٥', 2), 2.75);
    expect(parseOdooQuantity('0.125', 3), 0.125);
    expect(parseOdooQuantity('0.125', 2), isNull);
    expect(parseOdooQuantity('1.00', 0), 1);
    expect(parseOdooQuantity('0.5', null), isNull);
    expect(parseOdooQuantity('NaN', 3), isNull);
    expect(parseOdooQuantity('0', 3), isNull);
    expect(parseOdooQuantity('0002.7500', 3), 2.75);
    expect(parseOdooQuantity('99999.999999999999999', 15), isNull);
    expect(parseOdooQuantity('0.000000000000001', 15), 0.000000000000001);
    expect(formatOdooQuantity(5.0), '5');
    expect(formatOdooQuantity(2.75), '2.75');
    final payload = remoteOrderPayload(4, 'a' * 32, {8: 0.25, 9: 2});
    expect(payload['lines'], [{'product_id': 8, 'quantity': 0.25}, {'product_id': 9, 'quantity': 2}]);
    expect(() => remoteOrderPayload(4, 'a' * 32, {8: double.nan}), throwsA(isA<ChatFailure>()));
  });

  testWidgets('cart edits decimal quantity using catalog precision', (tester) async {
    final service = OrderStub();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      RemoteCatalogPanel(service: service, account: 4, close: () {}))));
    await tester.tap(find.byTooltip('بحث في أصناف التاجر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة سكر'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('تعديل كمية سكر'));
    await tester.tap(find.byTooltip('تعديل كمية سكر'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '0.1234');
    await tester.tap(find.text('حفظ الكمية'));
    await tester.pumpAndSettle();
    expect(find.text('كمية غير صالحة أو تتجاوز دقة أودو'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '٠٫٢٥');
    await tester.tap(find.text('حفظ الكمية'));
    await tester.pumpAndSettle();
    expect(find.text('0.25 كيلو'), findsOneWidget);
  });

  test('native request sends only product IDs and quantities', () {
    final key = 'a' * 32;
    expect(remoteOrderPayload(4, key, {8: 2, 9: 1}), {
      'account_id': 4, 'key': key, 'lines': [
        {'product_id': 8, 'quantity': 2},
        {'product_id': 9, 'quantity': 1},
      ],
    });
    expect(() => remoteOrderPayload(4, key, {8: 0}), throwsA(isA<ChatFailure>()));
    expect(() => remoteOrderPayload(4, 'invalid', {8: 1}), throwsA(isA<ChatFailure>()));
  });

  testWidgets('cart requires review and retries exact request', (tester) async {
    final service = OrderStub();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      RemoteCatalogPanel(service: service, account: 4, close: () {}))));
    await tester.tap(find.byTooltip('بحث في أصناف التاجر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة سكر'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('زيادة سكر'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('زيادة سكر'));
    await tester.pumpAndSettle();
    expect(service.keys, isEmpty);
    await tester.ensureVisible(find.text('مراجعة طلب عرض السعر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مراجعة طلب عرض السعر'));
    await tester.pumpAndSettle();
    expect(service.keys, isEmpty);
    expect(find.byType(MatjariBusinessTable), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.byTooltip('تعديل كمية سكر'), findsNothing);
    await tester.ensureVisible(find.text('إرسال طلب عرض السعر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال طلب عرض السعر'));
    await tester.pumpAndSettle();
    expect(service.requests.single, {8: 2});
    expect(find.byTooltip('زيادة سكر'), findsNothing);
    expect(find.byType(MatjariBusinessTable), findsOneWidget);
    await tester.ensureVisible(find.text('إعادة إرسال الطلب نفسه'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة إرسال الطلب نفسه'));
    await tester.pumpAndSettle();
    expect(service.keys.length, 2);
    expect(service.keys.first, service.keys.last);
    expect(service.requests.last, {8: 2});
    expect(find.text('تم تسجيل طلب عرض السعر: SO42'), findsOneWidget);
  });


  test('native catalog contract rejects unordered and invalid cursors', () {
    final good = {'pricing': 'native_quotation', 'rows': [
      {'id': 8, 'name': 'سكر', 'unit': 'كيلو'},
    ], 'next_after_id': 8};
    expect(parseRemoteCatalog(good, 0).products.single.name, 'سكر');
    expect(() => parseRemoteCatalog(good, 8), throwsA(isA<ChatFailure>()));
    expect(() => parseRemoteCatalog({...good, 'next_after_id': 9}, 0),
      throwsA(isA<ChatFailure>()));
    expect(() => parseRemoteCatalog({...good, 'pricing': 'client'}, 0),
      throwsA(isA<ChatFailure>()));
  });

  testWidgets('search and page use the same explicit account and query', (tester) async {
    final service = CatalogStub();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      RemoteCatalogPanel(service: service, account: 4, close: () {}))));
    await tester.enterText(find.byType(TextField), 'حبوب');
    await tester.tap(find.byTooltip('بحث في أصناف التاجر'));
    await tester.pumpAndSettle();
    expect(find.text('سكر'), findsOneWidget);
    await tester.ensureVisible(find.text('الصفحة التالية'));
    await tester.tap(find.text('الصفحة التالية'));
    await tester.pumpAndSettle();
    expect(find.text('أرز'), findsOneWidget);
    expect(service.calls, [[4, 'حبوب', 0], [4, 'حبوب', 8]]);
  });
}
