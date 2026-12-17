import 'statement_service.dart';
import 'voucher_service.dart';

const voucherStates = {'pending':'بانتظار المراجعة','confirmed':'بانتظار المحاسب',
  'accepted':'معتمد','rejected':'مرفوض','withdrawn':'مسحوب','cancelled':'ملغى'};
const voucherKinds = {'receipt':'قبض','disbursement':'صرف'};
const voucherDirections = {'incoming':'وارد','outgoing':'صادر'};
const voucherCancellationStates = {'none':'لا يوجد','pending':'قيد المراجعة',
  'rejected':'مرفوض','agreed':'متفق عليه','resolved':'مغلق','withdrawn':'مسحوب'};

abstract class VoucherReportingService {
  Future<VoucherPage> searchVouchers(int account,int? company,VoucherFilter filter,{int? before});
  Future<VoucherCounts> voucherCounts(int account,int? company);
  Future<VoucherActivity> voucherActivity(int account,int? company,String start,String end);
}

Never _invalid()=>throw const FormatException('Invalid voucher report');
bool _id(Object? v)=>v is int && v>0 && v<=2147483647;
bool _count(Object? v)=>v is int && v>=0 && v<=2147483647;

class VoucherFilter {
  final String? state,kind,direction,cancellation;
  final String query;
  const VoucherFilter({this.state,this.kind,this.direction,this.cancellation,this.query=''});
  bool get active=>state!=null||kind!=null||direction!=null||cancellation!=null||query.trim().isNotEmpty;
  Map<String,dynamic> payload(int account,int? company,{int? before}){
    if(!_id(account)||(company!=null&&!_id(company))||(before!=null&&!_id(before))||
      (state!=null&&!voucherStates.containsKey(state))||
      (kind!=null&&!voucherKinds.containsKey(kind))||
      (direction!=null&&!voucherDirections.containsKey(direction))||
      (cancellation!=null&&!voucherCancellationStates.containsKey(cancellation))||
      query.length>120||query.contains('\u0000')) _invalid();
    return {'account_id':account,if(company!=null)'company_id':company,
      if(before!=null)'before_id':before,if(state!=null)'state':state,
      if(kind!=null)'kind':kind,if(direction!=null)'direction':direction,
      if(cancellation!=null)'cancellation_state':cancellation,'query':query.trim()};
  }
  bool matches(VoucherRow row,int? company)=>
    (state==null||row.state==state)&&(kind==null||row.kind==kind)&&
    (cancellation==null||row.cancellationState==cancellation)&&
    (direction==null||((row.origin==(company==null?'customer':'merchant'))==(direction=='outgoing')));
}

class VoucherCounts {
  final Map<String,int> states;
  final int total,review,accounting,cancellation;
  const VoucherCounts(this.states,this.total,this.review,this.accounting,this.cancellation);
}
VoucherCounts parseVoucherCounts(Object? raw){
  if(raw is! Map||raw['states'] is! Map||
    ['total','awaiting_my_review','awaiting_accounting','awaiting_my_cancellation_decision'].any((k)=>!_count(raw[k]))) _invalid();
  final states=raw['states'] as Map;
  if(states.length!=voucherStates.length||voucherStates.keys.any((k)=>!_count(states[k]))) _invalid();
  final parsed={for(final k in voucherStates.keys)k:states[k] as int};
  final total=raw['total'] as int;
  if(parsed.values.fold<int>(0,(a,b)=>a+b)!=total||
    (raw['awaiting_my_review'] as int)>total||
    (raw['awaiting_accounting'] as int)>total||
    (raw['awaiting_my_cancellation_decision'] as int)>total) _invalid();
  return VoucherCounts(Map.unmodifiable(parsed),total,raw['awaiting_my_review'] as int,
    raw['awaiting_accounting'] as int,raw['awaiting_my_cancellation_decision'] as int);
}

class VoucherActivityRow{
  final int currencyId,count;
  final String currency,kind,state;
  final num amount;
  const VoucherActivityRow(this.currencyId,this.currency,this.kind,this.state,this.count,this.amount);
}
class VoucherActivity{
  final String start,end;
  final List<VoucherActivityRow> rows;
  const VoucherActivity(this.start,this.end,this.rows);
}
VoucherActivity parseVoucherActivity(Object? raw,String start,String end){
  if(!validStatementPeriod(start,end)||raw is! Map||raw['start_date']!=start||raw['end_date']!=end||
    raw['basis']!='request_payment_date_current_state'||raw['accounting_totals']!=false||
    raw['rows'] is! List||(raw['rows'] as List).length>5000) _invalid();
  final rows=<VoucherActivityRow>[],keys=<String>{};
  final currencies=<int,String>{};
  for(final item in raw['rows'] as List){
    if(item is! Map||!_id(item['currency_id'])||item['currency'] is! String||
      (item['currency'] as String).isEmpty||(item['currency'] as String).length>16||
      !voucherKinds.containsKey(item['kind'])||!voucherStates.containsKey(item['state'])||
      !_count(item['count'])||(item['count'] as int)==0||item['requested_amount'] is! num||
      !(item['requested_amount'] as num).isFinite||(item['requested_amount'] as num)<0) _invalid();
    final id=item['currency_id'] as int,code=item['currency'] as String;
    if((currencies.containsKey(id)&&currencies[id]!=code)||
      !keys.add('$id:${item['kind']}:${item['state']}')) _invalid();
    currencies[id]=code;
    rows.add(VoucherActivityRow(id,code,item['kind'] as String,item['state'] as String,
      item['count'] as int,item['requested_amount'] as num));
  }
  return VoucherActivity(start,end,List.unmodifiable(rows));
}
