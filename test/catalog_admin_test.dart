import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/catalog_admin.dart';
import 'package:matjari_merchant/chat/catalog_admin_panel.dart';

Map<String,dynamic> product({num price=300,bool owned=true,bool published=false})=> {
  'id':8,'name':'سكر','unit':'كيلو','currency':'YER','revision':'a'*64,
  'base_price':price,'owned':owned,'published':published,'single_variant':true,
  'can_edit_price':owned,'can_publish':owned,
};
class Stub implements CatalogAdminService{
  final calls=<Map<String,dynamic>>[];
  Map<String,dynamic> value=product();
  @override
  Future<CatalogAdminPage> adminCatalog(int company,String query,String status,{int after=0})async=>
    parseCatalogAdminPage({'company_id':company,'rows':[value]},company,after,status);
  @override
  Future<CatalogAdminProduct> changeCatalog(int company,CatalogAdminProduct row,Map<String,dynamic> change)async{
    calls.add(catalogAdminChange(company,row,change));
    value={...value,...change};
    return parseCatalogAdminChange(value,row,change);
  }
}
void main(){
  test('catalog management rejects shared product writes and foreign company response',(){
    final item=parseCatalogAdminProduct(product());
    expect(catalogAdminChange(2,item,{'base_price':250}),{
      'company_id':2,'product_id':8,'revision':'a'*64,'change':{'base_price':250},
    });
    expect(()=>catalogAdminChange(2,parseCatalogAdminProduct(product(owned:false)),{'base_price':250}),throwsFormatException);
    expect(()=>catalogAdminChange(2,item,{'company_id':3}),throwsFormatException);
    expect(()=>parseCatalogAdminPage({'company_id':3,'rows':[product()]},2,0,'all'),throwsFormatException);
    expect(()=>parseCatalogAdminChange(product(price:400),item,{'base_price':250}),throwsFormatException);
  });
  testWidgets('native price changes only after explicit confirmation',(tester)async{
    final stub=Stub();
    await tester.pumpWidget(MaterialApp(home:CatalogAdminPanel(service:stub,company:2)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعديل السعر'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField),'٢٥٠');
    await tester.pumpAndSettle();
    expect(stub.calls,isEmpty);
    await tester.tap(find.text('تأكيد الحفظ'));
    await tester.pumpAndSettle();
    expect(stub.calls.single['change'],{'base_price':250});
    expect(find.text('250 YER / كيلو'),findsOneWidget);
  });
}
