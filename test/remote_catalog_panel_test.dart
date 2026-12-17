import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/remote_catalog_panel.dart';

class CatalogStub implements RemoteCatalogService {
  final calls = <List<Object>>[];
  @override
  Future<RemoteCatalogPage> remoteCatalog(int account, String query, {int after = 0}) async {
    calls.add([account, query, after]);
    return after == 0
      ? const RemoteCatalogPage([AssistantProduct(8, 'سكر', 'كيلو', null)], 8)
      : const RemoteCatalogPage([AssistantProduct(9, 'أرز', 'كيلو', null)], null);
  }
}

class OrderStub extends CatalogStub implements RemoteOrderService {
  final keys = <String>[];
  final requests = <Map<int, int>>[];
  @override
  Future<String> submitRemoteOrder(int account, String key, Map<int, int> quantities) async {
    expect(account, 4);
    keys.add(key);
    requests.add(Map.of(quantities));
    if (keys.length == 1) throw StateError('response lost');
    return 'SO42';
  }
}

void main() {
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
    await tester.tap(find.byTooltip('إضافة سكر'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('زيادة سكر'));
    await tester.pumpAndSettle();
    expect(service.keys, isEmpty);
    await tester.tap(find.text('مراجعة طلب عرض السعر'));
    await tester.pumpAndSettle();
    expect(service.keys, isEmpty);
    await tester.tap(find.text('إرسال طلب عرض السعر'));
    await tester.pumpAndSettle();
    expect(service.requests.single, {8: 2});
    expect(tester.widget<IconButton>(find.byTooltip('زيادة سكر')).onPressed, isNull);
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
