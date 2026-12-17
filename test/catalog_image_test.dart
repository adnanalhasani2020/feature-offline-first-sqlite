import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/catalog_admin.dart';

Map<String,dynamic> row({bool image=false,bool owned=true})=> {
  'id':8,'name':'سكر','unit':'كيلو','currency':'YER','revision':'a'*64,
  'base_price':250,'owned':owned,'published':false,'single_variant':true,
  'can_edit_price':owned,'can_publish':owned,'has_image':image,'can_edit_image':owned,
};
void main(){
  test('product image requests are bounded and require owned native product',(){
    final product=parseCatalogAdminProduct(row());
    final bytes=Uint8List.fromList([137,80,78,71,13,10,26,10,0]);
    expect(catalogImageChange(2,product,bytes)['change'],{'image':base64Encode(bytes)});
    expect(catalogImageChange(2,product,null)['change'],{'image':false});
    expect(()=>catalogImageChange(2,product,Uint8List.fromList([1,2,3])),throwsFormatException);
    expect(()=>catalogImageChange(2,parseCatalogAdminProduct(row(owned:false)),bytes),throwsFormatException);
    expect(()=>catalogImageChange(0,product,bytes),throwsFormatException);
    expect(parseCatalogImage({'id':8,'revision':'a'*64,'image':null},product),isNull);
    expect(()=>parseCatalogImage({'id':9,'revision':'a'*64,'image':null},product),throwsFormatException);
    expect(parseCatalogImageChanged(row(image:true),product,true).hasImage,isTrue);
    expect(()=>parseCatalogImageChanged(row(),product,true),throwsFormatException);
  });
}
