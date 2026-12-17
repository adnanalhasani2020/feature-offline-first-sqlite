import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';

Map<String,dynamic> options()=>{'company_id':2,'warehouse_id':5,'receipt_id':8,
  'revision':'a'*64,'can_create':true,'quantity_precision':3,
  'rows':[{'id':10,'product':'سكر','unit':'كيلو','received':10,'returned':2,'pending':0,'remaining':8}],
  'returns':[{'id':9,'number':'WH/OUT/9','state':'done'}]};
void main(){
  test('supplier return uses remaining quantity and draft-only result',(){
    final value=parseSupplierReturnOptions(options(),2,5,8);
    expect(value.rows.single.remaining,8);
    expect(supplierReturnPayload(2,5,8,value,{10:3})['quantities'],[{'move_id':10,'quantity':3}]);
    expect(()=>supplierReturnPayload(2,5,8,value,{10:9}),throwsFormatException);
    expect(()=>supplierReturnPayload(2,5,8,value,{10:0}),throwsFormatException);
    expect(()=>parseSupplierReturnOptions(options(),2,6,8),throwsFormatException);
    expect(()=>parseSupplierReturnOptions({...options(),'returns':[{'id':9,'number':'WH/OUT/9','state':'draft'}]},2,5,8),throwsFormatException);
    final result={'company_id':2,'warehouse_id':5,'receipt_id':8,'return_id':11,
      'number':'WH/OUT/11','state':'draft','stock_changed':false,
      'quantities':[{'move_id':10,'quantity':3}]};
    expect(parseSupplierReturnCreated(result,2,5,8,{10:3}),'WH/OUT/11');
    expect(()=>parseSupplierReturnCreated({...result,'stock_changed':true},2,5,8,{10:3}),throwsFormatException);
    expect(()=>parseSupplierReturnCreated(result,2,5,8,{10:4}),throwsFormatException);
  });
}
