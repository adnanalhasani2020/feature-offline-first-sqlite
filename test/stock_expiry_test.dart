import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';

Map<String,dynamic> lot(int id,String state,String? expiry,{String? alert,String? removal,bool due=false})=> {
  'id':id,'product':'حليب','lot':'LOT-$id','location':'WH/Stock','unit':'حبة',
  'quantity':10,'reserved':2,'state':state,'expiration':expiry,'alert':alert,
  'best_before':null,'removal':removal,'removal_due':due,
};
Map<String,dynamic> snapshot()=>{'company_id':2,'warehouse_id':5,'status':'attention','days':30,
  'as_of':'2026-12-17 12:00:00','until':'2027-01-16 12:00:00','supported':true,
  'basis':'native_expiry_lot_quants','rows':[
    lot(8,'expired','2026-12-16 12:00:00'),
    lot(9,'soon','2026-12-24 12:00:00'),
    lot(10,'missing',null),
    lot(11,'soon','2027-03-01 12:00:00',alert:'2026-12-17 12:00:00'),
    lot(12,'valid','2027-04-01 12:00:00',removal:'2026-12-17 12:00:00',due:true),
  ]};
void main(){
  test('expiry reports native dates, alert window, removal and missing date separately',(){
    StockExpiryPage parse(Object? raw)=>parseStockExpiry(raw,2,5,'attention',30,0);
    final result=parse(snapshot());
    expect(result.rows.map((r)=>r.state),['expired','soon','missing','soon','valid']);
    expect(result.rows.last.removalDue,isTrue);
    expect(()=>parse({...snapshot(),'warehouse_id':6}),throwsFormatException);
    expect(()=>parse({...snapshot(),'rows':[lot(8,'valid','2026-12-16 12:00:00')]}),throwsFormatException);
    expect(()=>parse({...snapshot(),'rows':[lot(8,'valid','2027-04-01 12:00:00')]}),throwsFormatException);
    expect(()=>parse({...snapshot(),'supported':false}),throwsFormatException);
    expect(parse({...snapshot(),'supported':false,'rows':[]}).supported,isFalse);
    expect(stockExpiryPayload(2,5,'removal',7,' LOT ',after:8)['query'],'LOT');
    expect(()=>stockExpiryPayload(2,5,'all',100,' '),throwsFormatException);
  });
}
