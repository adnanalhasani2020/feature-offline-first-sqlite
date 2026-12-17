import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';

const product=StockBalance(8,'سكر','كيلو','none','SUGAR',40,0,40,canCount:true);
const row=StockCountRow(9,'WH/Stock','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',40,0,true);
void main(){
  test('native count requires eligible quant and explicit reason; preserves zero counted quantity',(){
    final payload=stockCountPayload(2,5,product,row,0,'جرد فعلي');
    expect(payload['counted'],0);
    expect(payload['confirmed'],true);
    expect(payload['quant_id'],9);
    expect(()=>stockCountPayload(2,5,product,row,40,'جرد فعلي'),throwsFormatException);
    expect(()=>stockCountPayload(2,5,product,row,25,' '),throwsFormatException);
    const reserved=StockCountRow(9,'WH/Stock','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',40,1,true);
    expect(()=>stockCountPayload(2,5,product,reserved,25,'جرد'),throwsFormatException);
    final result={'company_id':2,'warehouse_id':5,'product_id':8,'quant_id':9,
      'applied':true,'before':40,'counted':0,'actual':0};
    validateStockCountResult(result,2,5,product,row,0);
    expect(()=>validateStockCountResult({...result,'actual':1},2,5,product,row,0),throwsFormatException);
    expect(()=>validateStockCountResult({...result,'warehouse_id':6},2,5,product,row,0),throwsFormatException);
  });
}
