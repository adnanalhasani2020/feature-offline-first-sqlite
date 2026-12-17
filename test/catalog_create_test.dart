import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/catalog_admin.dart';
import 'package:matjari_merchant/chat/catalog_create_panel.dart';

Map<String,dynamic> draft()=>{'name':'سكر','code':'sugar-01','barcode':'12345678','unit_id':5,'base_price':250};
Map<String,dynamic> result()=>{'created':true,'product':{
  'id':8,'name':'سكر','unit':'كيلو','currency':'YER','revision':'a'*64,
  'base_price':250,'owned':true,'published':false,'single_variant':true,
  'can_edit_price':true,'can_publish':true,'code':'SUGAR-01','barcode':'12345678',
}};
class Stub implements CatalogCreateService {
  final calls=<Map<String,dynamic>>[];
  @override
  Future<CatalogUnitsPage> catalogUnits(int company,String query,{int after=0})async=>
    parseCatalogUnits({'company_id':company,'rows':[{'id':5,'name':'كيلو'}]},company,after);
  @override
  Future<CatalogAdminProduct> createCatalogProduct(int company,Map<String,dynamic> data)async{
    calls.add(catalogCreatePayload(company,data));
    if(calls.length==1)throw StateError('response lost');
    return parseCatalogCreated(result(),data);
  }
}
void main(){
  test('native creation canonicalizes reference and validates exact fields',(){
    expect(catalogCreatePayload(2,draft())['draft']['code'],'SUGAR-01');
    expect(()=>catalogCreatePayload(2,{...draft(),'code':'bad%'}),throwsFormatException);
    expect(()=>catalogCreatePayload(2,{...draft(),'unit_id':0}),throwsFormatException);
    expect(()=>catalogCreatePayload(2,{...draft(),'company_id':3}),throwsFormatException);
    expect(()=>parseCatalogUnits({'company_id':3,'rows':[]},2,0),throwsFormatException);
    expect(parseCatalogCreated(result(),draft()).code,'SUGAR-01');
  });
  testWidgets('create reviews native unit and retries the same frozen data',(tester)async{
    final stub=Stub();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      FilledButton(onPressed:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>
        CatalogCreatePanel(service:stub,company:2))),child:const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final fields=find.byType(TextField);
    await tester.enterText(fields.at(0),'سكر');
    await tester.enterText(fields.at(1),'sugar-01');
    await tester.enterText(fields.at(2),'12345678');
    await tester.enterText(fields.at(3),'٢٥٠');
    await tester.pumpAndSettle();
    final scroll=find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('كيلو'),150,scrollable:scroll);
    await tester.tap(find.text('كيلو'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('مراجعة وحفظ'),150,scrollable:scroll);
    await tester.tap(find.text('مراجعة وحفظ'));
    await tester.pumpAndSettle();
    expect(stub.calls,isEmpty);
    await tester.tap(find.text('تأكيد إضافة الصنف'));
    await tester.pumpAndSettle();
    expect(stub.calls.length,1);
    await tester.scrollUntilVisible(find.text('إعادة المحاولة بنفس البيانات'),150,scrollable:scroll);
    await tester.ensureVisible(find.text('إعادة المحاولة بنفس البيانات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة المحاولة بنفس البيانات'));
    await tester.pumpAndSettle();
    expect(stub.calls.length,2);
    expect(stub.calls.first,stub.calls.last);
    expect(find.text('open'),findsOneWidget);
  });
}
