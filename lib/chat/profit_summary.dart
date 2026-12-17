import 'statement_service.dart';

abstract class ProfitSummaryService {
  Future<ProfitSummary> profitSummary(int company, String start, String end);
}
const profitKeys = ['revenue','other_income','cost_of_revenue','operating_expenses',
  'other_expenses','depreciation','gross_profit','net_result'];

Map<String,dynamic> profitSummaryPayload(int company, String start, String end) {
  if (company <= 0 || company > 2147483647 || !validStatementPeriod(start,end)) {
    throw const FormatException('Invalid profit summary scope');
  }
  return {'company_id':company,'start_date':start,'end_date':end};
}
class ProfitSummary {
  final String currency, start, end;
  final Map<String,num> totals;
  const ProfitSummary(this.currency,this.start,this.end,this.totals);
}
ProfitSummary parseProfitSummary(Object? raw,int company,String start,String end) {
  profitSummaryPayload(company,start,end);
  Never invalid() => throw const FormatException('Invalid native profit summary');
  if(raw is! Map || raw['company_id']!=company || raw['start_date']!=start ||
      raw['end_date']!=end || raw['basis']!='posted_account_types' ||
      raw['statutory_report']!=false || raw['currency'] is! String ||
      (raw['currency'] as String).trim().isEmpty || (raw['currency'] as String).length>16 ||
      raw['totals'] is! Map) invalid();
  final data=raw['totals'] as Map;
  if(data.length!=profitKeys.length || profitKeys.any((key)=>data[key] is! num ||
      !(data[key] as num).isFinite)) invalid();
  return ProfitSummary(raw['currency'] as String,start,end,
    Map.unmodifiable({for(final key in profitKeys)key:data[key] as num}));
}
