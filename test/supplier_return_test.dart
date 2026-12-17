import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';

Map<String,dynamic> options()=>{'company_id':2,'warehouse_id':5,'receipt_id':8,
  'revision':'a'*64,'can_create':true,'quantity_precision':3,
  'rows':[{'id':10,'product':'سكر','unit':'كيلو','received':10,'returned':2,'pending':0,'remaining':8}],
  'returns':[{'id':9,'number':'WH/OUT/9','state':'done'}]};
void main(){
  test('dispatch validates available stock and exact native done outcome',(){
    final raw={'company_id':2,'warehouse_id':5,'receipt_id':8,'return_id':11,
      'number':'WH/OUT/11','revision':'a'*64,'can_dispatch':true,
      'rows':[{'id':19,'product':'سكر','unit':'كيلو','quantity':3,'available':5,'eligible':true}]};
    final preview=parseReturnDispatch(raw,2,5,8,11);
    expect(returnDispatchPayload(2,5,8,11,preview)['confirmed'],true);
    expect(()=>parseReturnDispatch(raw,2,6,8,11),throwsFormatException);
    final blocked=parseReturnDispatch({...raw,'can_dispatch':false,'rows':[
      {'id':19,'product':'سكر','unit':'كيلو','quantity':3,'available':2,'eligible':false}
    ]},2,5,8,11);
    expect(()=>returnDispatchPayload(2,5,8,11,blocked),throwsFormatException);
    final result={'company_id':2,'warehouse_id':5,'receipt_id':8,'return_id':11,
      'number':'WH/OUT/11','state':'done','stock_changed':true,'rows':[{'id':19,'quantity':3}]};
    validateReturnDispatched(result,2,5,8,11,preview);
    expect(()=>validateReturnDispatched({...result,'state':'draft'},2,5,8,11,preview),throwsFormatException);
    expect(()=>validateReturnDispatched({...result,'rows':[{'id':19,'quantity':2}]},2,5,8,11,preview),throwsFormatException);
  });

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
