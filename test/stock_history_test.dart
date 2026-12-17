import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';

const product=StockBalance(8,'سكر','كيلو','none','SUGAR',40,0,40);
Map<String,dynamic> movement(int id,String direction,num delta,{bool inventory=false})=> {
  'id':id,'date':'2026-12-17 12:00:00','reference':'REF-$id',
  'source':'Source','destination':'Destination','direction':direction,
  'inventory':inventory,'quantity':5,'unit':'كيلو','delta':delta,
};
Map<String,dynamic> snapshot()=>{'company_id':2,'warehouse_id':5,'product_id':8,
  'basis':'done_native_move_lines','start_date':'2026-12-01','end_date':'2026-12-17',
  'direction':'all','rows':[movement(10,'in',5),movement(9,'out',-5,inventory:true),
    movement(8,'internal',0)]};
void main(){
  test('native movements preserve warehouse-relative delta and distinguish inventory',(){
    StockHistoryPage parse(Object? raw)=>parseStockHistory(raw,2,5,product,'2026-12-01','2026-12-17','all');
    final result=parse(snapshot());
    expect(result.rows.map((r)=>r.delta),[5,-5,0]);
    expect(result.rows[1].inventory,isTrue);
    expect(()=>parse({...snapshot(),'warehouse_id':6}),throwsFormatException);
    expect(()=>parse({...snapshot(),'rows':[movement(8,'internal',5)]}),throwsFormatException);
    expect(()=>parse({...snapshot(),'rows':[movement(8,'out',5)]}),throwsFormatException);
    expect(()=>parse({...snapshot(),'rows':[movement(8,'in',5),movement(8,'in',5)]}),throwsFormatException);
    expect(()=>stockHistoryPayload(2,5,product,'2026-02-30','2026-12-17','all'),throwsFormatException);
    expect(stockHistoryPayload(2,5,product,'2026-12-01','2026-12-17','inventory',before:8)['before_id'],8);
  });
}
