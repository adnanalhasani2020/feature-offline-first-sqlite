import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';
import 'package:matjari_merchant/chat/stock_admin_panel.dart';

Map<String,dynamic> snapshot()=>{'company_id':2,'warehouse_id':5,
  'basis':'native_internal_owned_quants','as_of':'2026-12-17 12:00:00',
  'rows':[{'id':8,'name':'سكر','unit':'كيلو','code':'SUGAR','tracking':'none',
    'on_hand':40,'reserved':10,'available':30},
    {'id':9,'name':'أرز','unit':'كيلو','code':'RICE','tracking':'lot',
    'on_hand':-2,'reserved':0,'available':-2}]};
class Stub implements StockAdminService{
  @override
  Future<List<StockWarehouse>> stockWarehouses(int company)async=>parseStockWarehouses(
    {'company_id':2,'rows':[{'id':5,'name':'المخزن'}]},company);
  @override
  Future<StockAdminPage> stockAdminList(int company,int warehouse,String query,{int after=0})async=>
    parseStockAdminPage(snapshot(),company,warehouse,after);
}
void main(){
  test('native stock preserves negative availability and validates warehouse scope',(){
    final page=parseStockAdminPage(snapshot(),2,5,0);
    expect(page.rows.first.available,30);
    expect(page.rows.last.available,-2);
    expect(()=>parseStockAdminPage(snapshot(),2,6,0),throwsFormatException);
    expect(()=>parseStockAdminPage(snapshot(),3,5,0),throwsFormatException);
    expect(()=>parseStockAdminPage({...snapshot(),'rows':[
      {'id':8,'name':'سكر','unit':'كيلو','code':'SUGAR','tracking':'none',
        'on_hand':40,'reserved':10,'available':40},
    ]},2,5,0),throwsFormatException);
  });
  testWidgets('inventory reads native balances and filters current page',(tester)async{
    await tester.pumpWidget(MaterialApp(home:StockAdminPanel(service:Stub(),company:2)));
    await tester.pumpAndSettle();
    expect(find.text('سكر'),findsOneWidget);
    expect(find.text('30'),findsOneWidget);
    await tester.tap(find.text('غير متاح'));
    await tester.pumpAndSettle();
    expect(find.text('سكر'),findsNothing);
    expect(find.text('أرز'),findsOneWidget);
    expect(find.text('رصيد متاح سالب — يحتاج مراجعة.'),findsOneWidget);
  });
}
