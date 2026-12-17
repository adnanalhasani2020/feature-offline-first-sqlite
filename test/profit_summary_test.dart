import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/profit_summary.dart';
import 'package:matjari_merchant/chat/assistant_chat.dart';

Map<String,dynamic> sample()=> {
  'company_id':4,'currency':'YER','start_date':'2026-12-01','end_date':'2026-12-17',
  'basis':'posted_account_types','statutory_report':false,
  'totals':{'revenue':100,'other_income':0,'cost_of_revenue':80,'operating_expenses':40,
    'other_expenses':0,'depreciation':0,'gross_profit':20,'net_result':-20},
};
void main(){
  test('profit summary accepts signed results only within exact native scope',(){
    const start='2026-12-01',end='2026-12-17';
    final report=parseProfitSummary(sample(),4,start,end);
    expect(report.totals['net_result'],-20);
    expect(report.totals['gross_profit'],20);
    expect(()=>parseProfitSummary(sample(),5,start,end),throwsFormatException);
    expect(()=>parseProfitSummary({...sample(),'basis':'sales_estimate'},4,start,end),throwsFormatException);
    expect(()=>parseProfitSummary({...sample(),'statutory_report':true},4,start,end),throwsFormatException);
    expect(()=>profitSummaryPayload(4,'2026-02-31',end),throwsFormatException);
    expect(profitSummaryPayload(4,start,end),{'company_id':4,'start_date':start,'end_date':end});
    expect(merchantAssistantTool('الأرباح والخسائر'),MerchantAssistantTool.profitSummary);
  });
}
