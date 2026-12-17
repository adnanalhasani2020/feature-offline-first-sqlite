import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_reporting.dart';
import 'package:matjari_merchant/chat/voucher_report_panel.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'voucher_panel_test.dart' as fixtures;

Map<String,dynamic> countsData()=>{'states':{
  'pending':2,'confirmed':1,'accepted':3,'rejected':0,'withdrawn':0,'cancelled':1},
  'total':7,'awaiting_my_review':1,'awaiting_accounting':1,'awaiting_my_cancellation_decision':0};
Map<String,dynamic> activityData(String start,String end)=>{'start_date':start,'end_date':end,
  'basis':'request_payment_date_current_state','accounting_totals':false,'rows':[
    {'currency_id':1,'currency':'YER','kind':'receipt','state':'accepted','count':2,'requested_amount':300.5},
    {'currency_id':2,'currency':'USD','kind':'receipt','state':'pending','count':1,'requested_amount':20},
  ]};

class Stub implements VoucherReportingService {
  @override
  Future<VoucherCounts> voucherCounts(int account,int? company) async{
    expect(account,4);return parseVoucherCounts(countsData());
  }
  @override
  Future<VoucherActivity> voucherActivity(int account,int? company,String start,String end) async{
    expect(account,4);return parseVoucherActivity(activityData(start,end),start,end);
  }
  @override
  Future<VoucherPage> searchVouchers(int account,int? company,VoucherFilter filter,{int? before}) async =>
    const VoucherPage([],null);
}

void main(){
  test('server filters preserve account and cursor and validate allowed values',(){
    const filter=VoucherFilter(state:'pending',kind:'receipt',direction:'incoming',query:' bank ');
    expect(filter.payload(4,null,before:20),{
      'account_id':4,'before_id':20,'state':'pending','kind':'receipt','direction':'incoming','query':'bank',
    });
    expect(filter.matches(parseVoucher(fixtures.row(),4,null),null),isTrue);
    expect(filter.matches(parseVoucher(fixtures.row(proposer:'customer'),4,null),null),isFalse);
    expect(()=>const VoucherFilter(state:'invalid').payload(4,null),throwsFormatException);
    expect(()=>filter.payload(0,null),throwsFormatException);
  });
  test('reports preserve currency and reject accounting totals or mismatched scope dates',(){
    const start='2026-12-01',end='2026-12-17';
    final raw=activityData(start,end);
    final report=parseVoucherActivity(raw,start,end);
    expect(report.rows.map((r)=>r.currency),['YER','USD']);
    expect(report.rows.first.amount,300.5);
    expect(()=>parseVoucherActivity({...raw,'accounting_totals':true},start,end),throwsFormatException);
    expect(()=>parseVoucherActivity(raw,'2026-11-01',end),throwsFormatException);
    expect(()=>parseVoucherActivity({...raw,'rows':[...(raw['rows'] as List),(raw['rows'] as List).first]},start,end),throwsFormatException);
    expect(parseVoucherCounts(countsData()).total,7);
    expect(()=>parseVoucherCounts({...countsData(),'total':6}),throwsFormatException);
  });
  testWidgets('report uses existing A2UI chart and keeps currency amounts separate',(tester)async{
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:VoucherReportPanel(
      service:Stub(),account:4,company:null,close:(){},
    ))));
    await tester.tap(find.text('تحميل التقرير'));
    await tester.pumpAndSettle();
    final scroll=find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byType(MatjariChartSurface).first,120,scrollable:scroll);
    expect(find.byType(MatjariChartSurface),findsWidgets);
    final selector=find.byType(DropdownButton<int>);
    await tester.scrollUntilVisible(selector,120,scrollable:scroll);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(MatjariTableSurface),120,scrollable:scroll);
    final table=tester.widget<MatjariTableSurface>(find.byType(MatjariTableSurface));
    expect(table.rows.single.last,'20');
    expect(table.rows.single[2],'1');
  });
}
