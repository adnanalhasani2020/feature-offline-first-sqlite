import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';

Map<String,dynamic> receipt({int id=8,String state='assigned',int? parent})=> {
  'id':id,'number':'WH/IN/$id','supplier':'Supplier','origin':'PO001','state':state,
  'scheduled':'2026-12-17 12:00:00','received_at':state=='done'?'2026-12-17 12:30:00':null,
  'backorder_of':parent,
};
Map<String,dynamic> detail({bool done=false})=> {
  'company_id':2,'warehouse_id':5,'basis':'native_supplier_receipt','validation_supported':false,
  'receipt':receipt(state:done?'done':'assigned'),'destination':'WH/Stock',
  'lines':[{'id':10,'product':'سكر','unit':'كيلو','demand':10,'prepared':done?null:6,
    'received':done?6:null,'state':done?'done':'assigned','tracking':'none'}],
  'backorders':done?[receipt(id:9,parent:8)]:[],
};
void main(){
  test('explicit partial receipt requires every line and preserves native shortage',(){
    final old=parseStockReceipt({...detail(),'validation_supported':true,
      'revision':'a'*64,'quantity_precision':3},2,5,8);
    final payload=stockReceiptValidationPayload(2,5,old,{10:6});
    expect(payload['confirmed'],true);
    expect(payload['quantities'],[{'move_id':10,'quantity':6}]);
    expect(()=>stockReceiptValidationPayload(2,5,old,{10:11}),throwsFormatException);
    expect(()=>stockReceiptValidationPayload(2,5,old,{10:0}),throwsFormatException);
    expect(()=>stockReceiptValidationPayload(2,5,old,{11:6}),throwsFormatException);
    expect(()=>stockReceiptValidationPayload(2,5,parseStockReceipt(detail(),2,5,8),{10:6}),throwsFormatException);
    final result=parseValidatedReceipt(detail(done:true),2,5,old,{10:6});
    expect(result.receipt.state,'done');
    expect(result.backorders.single.backorderOf,8);
    expect(()=>parseValidatedReceipt({...detail(done:true),'backorders':[]},2,5,old,{10:6}),throwsFormatException);
    expect(()=>parseValidatedReceipt(detail(done:true),2,5,old,{10:5}),throwsFormatException);
  });

  test('native receipt distinguishes prepared and validated quantities',(){
    final open=parseStockReceipt(detail(),2,5,8);
    expect(open.lines.single.prepared,6);
    expect(open.lines.single.received,isNull);
    final done=parseStockReceipt(detail(done:true),2,5,8);
    expect(done.lines.single.received,6);
    expect(done.lines.single.prepared,isNull);
    expect(done.backorders.single.backorderOf,8);
    expect(()=>parseStockReceipt(detail(),3,5,8),throwsFormatException);
    expect(()=>parseStockReceipt(detail(),2,6,8),throwsFormatException);
    expect(()=>parseStockReceipt({...detail(),'validation_supported':true},2,5,8),throwsFormatException);
    expect(()=>parseStockReceipt({...detail(),'backorders':[receipt(id:9,parent:7)]},2,5,8),throwsFormatException);
  });
  test('receipt list validates filter and descending cursor',(){
    final data={'company_id':2,'warehouse_id':5,'status':'open','rows':[receipt(id:9),receipt(id:8)]};
    expect(parseStockReceipts(data,2,5,'open').rows.length,2);
    expect(()=>parseStockReceipts(data,2,5,'open',before:9),throwsFormatException);
    expect(()=>parseStockReceipts({...data,'rows':[receipt(state:'done')]},2,5,'open'),throwsFormatException);
    expect(stockReceiptsPayload(2,5,'open',' PO001 ',before:8)['query'],'PO001');
  });
}
