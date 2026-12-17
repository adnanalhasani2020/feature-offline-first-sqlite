import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/catalog_admin.dart';

Map<String,dynamic> row()=>{'id':8,'name':'سكر','unit':'كيلو','currency':'YER',
 'revision':'a'*64,'base_price':250,'owned':true,'published':true,'single_variant':true,
 'can_edit_price':true,'can_publish':true,'can_edit_units':true};
Map<String,dynamic> data()=>{'product_id':8,'revision':'a'*64,'base_unit':{'id':5,'name':'كيلو'},
 'configured':[{'id':6,'name':'كيس','base_quantity':25,'enabled':true}],
 'rows':[{'id':6,'name':'كيس','base_quantity':25,'enabled':true},
 {'id':7,'name':'نصف كيلو','base_quantity':0.5,'enabled':false}]};
void main(){
  test('native unit management preserves base unit and validates scoped configuration',(){
    final product=parseCatalogAdminProduct(row());
    final page=parseCatalogSaleUnits(data(),product,0);
    expect(page.base.id,5);
    expect(page.configured.single.id,6);
    expect(page.rows.last.baseQuantity,0.5);
    expect(catalogSaleUnitChange(2,product,7,true)['change'],{'sale_unit':{'unit_id':7,'enabled':true}});
    expect(()=>parseCatalogSaleUnits({...data(),'product_id':9},product,0),throwsFormatException);
    expect(()=>parseCatalogSaleUnits({...data(),'configured':[]},product,0),throwsFormatException);
    expect(()=>catalogSaleUnitChange(2,parseCatalogAdminProduct({...row(),'can_edit_units':false}),7,true),throwsFormatException);
    expect(()=>parseCatalogSaleUnitChanged({...row(),'unit':'كيس'},product),throwsFormatException);
  });
}
