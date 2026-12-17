import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';

const product=StockBalance(8,'سكر','كيلو','none','SUGAR',40,0,40,canCount:true);
Map<String,dynamic> options()=>{'company_id':2,'warehouse_id':5,'product_id':8,'unit':'كيلو',
  'destination':'Scrap','quantity_precision':3,
  'rows':[{'id':9,'location':'WH/Stock','available':40,'eligible':true,'revision':'a'*64}],
  'reasons':[{'id':4,'name':'تالف'}]};
void main(){
  test('native scrap requires eligible balance, reason and reviewed positive amount',(){
    final value=parseStockScrap(options(),2,5,product);
    final row=value.rows.single;
    expect(stockScrapPayload(2,5,product,row,3,4)['confirmed'],true);
    expect(()=>stockScrapPayload(2,5,product,row,41,4),throwsFormatException);
    expect(()=>stockScrapPayload(2,5,product,row,0,4),throwsFormatException);
    expect(()=>stockScrapPayload(2,5,product,row,3,0),throwsFormatException);
    expect(()=>parseStockScrap(options(),2,6,product),throwsFormatException);
    expect(()=>parseStockScrap({...options(),'reasons':[]},2,5,product),throwsFormatException);
    final result={'company_id':2,'warehouse_id':5,'product_id':8,'quant_id':9,
      'move_id':11,'reference':'SCRAP/001','quantity':3,'reason_id':4,'state':'done','stock_changed':true};
    expect(parseStockScrapped(result,2,5,product,row,3,4),'SCRAP/001');
    expect(()=>parseStockScrapped({...result,'quantity':4},2,5,product,row,3,4),throwsFormatException);
    expect(()=>parseStockScrapped({...result,'state':'draft'},2,5,product,row,3,4),throwsFormatException);
  });
}
