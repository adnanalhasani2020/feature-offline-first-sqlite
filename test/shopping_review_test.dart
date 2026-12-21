import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/assistant_intents.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/remote_catalog_panel.dart';

class _Shop implements RemoteCatalogService, RemoteOrderService {
  final queries=<String>[];
  bool fail=true;
  int writes=0;
  @override Future<RemoteCatalogPage> remoteCatalog(int account,String query,{int after=0})async{
    queries.add('$account/$query');
    if(query=='تونة'&&fail){fail=false;throw StateError('offline');}
    return RemoteCatalogPage([query=='سكر'?
      const AssistantProduct(1,'سكر','كجم','available',availableQuantity:5):
      const AssistantProduct(2,'تونة','علبة','available',availableQuantity:8)],null);
  }
  @override Future<RemoteOrderOptions> remoteOrderOptions(int account)=>throw StateError('unexpected review');
  @override Future<String> submitRemoteOrder(int account,String key,Map<int,num> quantities,
      {String fulfillment='pickup',String paymentMethod='credit'})async{writes++;return 'unexpected';}
}
void main(){
  test('Arabic dual, implicit and counted units preserve item names',(){
    final hints=shoppingHints('أشتي كيلوين سكر وعلبتين تونة، وثلاث حبات تفاح وكيس دقيق');
    expect(hints.map((h)=>h.label),['2 كيلو سكر','2 علبة تونة','3 حبات تفاح','1 كيس دقيق']);
    expect(shoppingHints('أشتي كيلو أرز و٢ كرتون حليب').length,2);
    expect(shoppingHints('أريد ٣ أكياس دقيق').single.matchesUnit('كيس'),true);
    expect(shoppingHints('أريد ٠ كيلو سكر'),isEmpty);
  });
  test('matching requires a unique exact name and unit and checks converted stock',(){
    const h=ShoppingHint('حليب','كراتين',2);
    const p=AssistantProduct(3,'حليب','حبة','available',baseUnitId:1,availableQuantity:18,
      saleUnits:[SaleUnit(1,'حبة',1),SaleUnit(2,'كرتون',12)]);
    ShoppingMatch match(List<AssistantProduct> rows,{int? cursor,bool units=true,Set<int> cart=const {}})=>
      ShoppingMatch.find(h,RemoteCatalogPage(rows,cursor),allowUnits:units,inCart:cart);
    final hit=match([p]);
    expect(hit.unit!.id,2);
    expect(hit.enough(2),false);
    expect(hit.enough(1),true);
    for(final blocked in [match([p,p]),match([p],cursor:3),match([p],units:false),match([p],cart:{3}),
      match([const AssistantProduct(4,'حليب جديد','كرتون','available')]),
      match([const AssistantProduct(5,'حليب','كرتون','out_of_stock')])]){
      expect(blocked.product,isNull);
    }
  });
  testWidgets('review reuses first search, retries only errors and requires cart approval',(tester)async{
    final api=_Shop();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:RemoteCatalogPanel(
      service:api,account:12,autoLoad:true,hints:shoppingHints('أشتي كيلوين سكر وعلبتين تونة'),close:(){}))));
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder)async{
      await tester.ensureVisible(finder);await tester.tap(finder);await tester.pumpAndSettle();
    }
    await tap(find.text('طابق القائمة مع الكتالوج'));
    expect(api.queries,['12/سكر','12/تونة']);
    expect(find.text('إضافة المحدد للسلة (1)'),findsOneWidget);
    await tap(find.text('إعادة البحث عن المتعذّر فقط'));
    expect(api.queries,['12/سكر','12/تونة','12/تونة']);
    await tap(find.byTooltip('زيادة كمية سكر'));
    await tap(find.text('إضافة المحدد للسلة (2)'));
    expect(find.text('الأصناف المختارة'),findsOneWidget);
    expect(find.text('3 كجم'),findsOneWidget);
    expect(find.text('2 علبة'),findsOneWidget);
    await tap(find.text('طابق القائمة مع الكتالوج'));
    expect(find.text('إضافة المحدد للسلة (0)'),findsOneWidget);
    await tester.pageBack();await tester.pumpAndSettle();
    expect(find.text('3 كجم'),findsOneWidget);
    expect(api.writes,0);
  });
}
