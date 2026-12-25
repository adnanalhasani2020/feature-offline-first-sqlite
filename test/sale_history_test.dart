import 'package:flutter_test/flutter_test.dart';
import '../lib/chat/sale_history_page.dart';

Map<String,dynamic> invoice(int id)=>{'id':id,'number':'INV/$id','customer':'عميل',
  'date':'2026-12-25','state':'posted','payment_state':'partial','currency':'YER','total':1200,'remaining':400};
Map<String,dynamic> list(int company,List<Map<String,dynamic>> rows,{int? next})=>
  {'company_id':company,'rows':rows,'next_before_id':next};

void main(){
  test('sales page is scoped to selected company and ordered by cursor',(){
    expect(parseSaleHistory(list(2,[invoice(12),invoice(11)],next:11),2,null)['rows'],hasLength(2));
    expect(()=>parseSaleHistory(list(3,[invoice(12)]),2,null),throwsFormatException);
    expect(()=>parseSaleHistory(list(2,[invoice(12),invoice(12)]),2,null),throwsFormatException);
    expect(()=>parseSaleHistory(list(2,[invoice(12)],next:15),2,null),throwsFormatException);
    expect(()=>parseSaleHistory(list(2,[invoice(12)]),2,12),throwsFormatException);
  });
  test('invoice detail refuses different company and invoice ids',(){
    final detail={'company_id':2,'invoice':invoice(12),'untaxed':1000,'tax':200,
      'lines':[{'id':1,'name':'صنف','unit':'حبة','quantity':2,'price':500,'discount':0,'subtotal':1000,'total':1200}],
      'next_after_id':1};
    expect(parseSaleDetail(detail,2,12,0)['untaxed'],1000);
    expect(()=>parseSaleDetail(detail,2,13,0),throwsFormatException);
    expect(()=>parseSaleDetail(detail,3,12,0),throwsFormatException);
    expect(()=>parseSaleDetail(detail,2,12,1),throwsFormatException);
  });
}
