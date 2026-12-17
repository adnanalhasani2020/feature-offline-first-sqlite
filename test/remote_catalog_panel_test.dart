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

void main() {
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
