import 'statement_service.dart' show validStatementPeriod, parseStatementDate;

abstract class StockAdminService {
  Future<List<StockWarehouse>> stockWarehouses(int company);
  Future<StockAdminPage> stockAdminList(int company,int warehouse,String query,{int after=0});
}
class StockWarehouse {
  final int id;
  final String name;
  const StockWarehouse(this.id,this.name);
}
class StockBalance {
  final int id;
  final String name,unit,tracking,code;
  final num onHand,reserved,available;
  final bool canCount;
  const StockBalance(this.id,this.name,this.unit,this.tracking,this.code,this.onHand,this.reserved,this.available,{this.canCount=false});
}
class StockAdminPage {
  final List<StockBalance> rows;
  final int? next;
  final String asOf;
  const StockAdminPage(this.rows,this.next,this.asOf);
}
Never _invalid()=>throw const FormatException('Invalid native stock');
bool _id(Object? x)=>x is int&&x>0&&x<=2147483647;
bool _text(Object? x,int max)=>x is String&&x.trim().isNotEmpty&&x.length<=max;
bool _number(Object? x)=>x is num&&x.isFinite;
List<StockWarehouse> parseStockWarehouses(Object? raw,int company){
  if(raw is! Map||raw['company_id']!=company||raw['rows'] is! List||
    (raw['rows'] as List).length>100)_invalid();
  final rows=<StockWarehouse>[];
  var last=0;
  for(final item in raw['rows'] as List){
    if(item is! Map||!_id(item['id'])||(item['id'] as int)<=last||!_text(item['name'],300))_invalid();
    last=item['id'] as int;rows.add(StockWarehouse(last,item['name'] as String));
  }
  return List.unmodifiable(rows);
}
StockAdminPage parseStockAdminPage(Object? raw,int company,int warehouse,int after){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['basis']!='native_internal_owned_quants'||raw['rows'] is! List||
    (raw['rows'] as List).length>25||raw['as_of'] is! String||
    !RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(raw['as_of'] as String)||
    DateTime.tryParse('${raw['as_of']}Z')==null)_invalid();
  final rows=<StockBalance>[];
  var last=after;
  for(final item in raw['rows'] as List){
    if(item is! Map||!_id(item['id'])||(item['id'] as int)<=last||!_text(item['name'],500)||
      !_text(item['unit'],200)||!['none','lot','serial'].contains(item['tracking'])||
      item['code'] is! String||!_number(item['on_hand'])||!_number(item['reserved'])||
      !_number(item['available']))_invalid();
    final q=item['on_hand'] as num,r=item['reserved'] as num,a=item['available'] as num;
    if(r<0||((q-r)-a).abs()>1e-8)_invalid();
    last=item['id'] as int;
    rows.add(StockBalance(last,item['name'] as String,item['unit'] as String,item['tracking'] as String,
      item['code'] as String,q,r,a,canCount:item['can_count']==true&&item['tracking']=='none'));
  }
  final next=raw['next_after_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=last))_invalid();
  return StockAdminPage(List.unmodifiable(rows),next as int?,raw['as_of'] as String);
}

abstract class StockCountService {
  Future<StockCountOptions> stockCountOptions(int company,int warehouse,StockBalance product);
  Future<void> applyStockCount(int company,int warehouse,StockBalance product,StockCountRow row,num counted,String reason);
}
class StockCountRow {
  final int id;
  final String location,revision;
  final num quantity,reserved;
  final bool canCount;
  const StockCountRow(this.id,this.location,this.revision,this.quantity,this.reserved,this.canCount);
}
class StockCountOptions {
  final List<StockCountRow> rows;
  final int precision;
  const StockCountOptions(this.rows,this.precision);
}
bool _digest(Object? value)=>value is String&&RegExp(r'^[a-f0-9]{64}$').hasMatch(value);
Map<String,dynamic> stockCountScope(int company,int warehouse,StockBalance product){
  if(!_id(company)||!_id(warehouse)||!_id(product.id)||!product.canCount||product.tracking!='none')_invalid();
  return {'company_id':company,'warehouse_id':warehouse,'product_id':product.id};
}
StockCountOptions parseStockCountOptions(Object? raw,int company,int warehouse,StockBalance product){
  stockCountScope(company,warehouse,product);
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['product_id']!=product.id||raw['unit']!=product.unit||
    raw['quantity_precision'] is! int||(raw['quantity_precision'] as int)<0||
    (raw['quantity_precision'] as int)>15||raw['rows'] is! List||(raw['rows'] as List).length>100)_invalid();
  final rows=<StockCountRow>[];
  var last=0;
  for(final row in raw['rows'] as List){
    if(row is! Map||!_id(row['id'])||(row['id'] as int)<=last||!_text(row['location'],500)||
      !_digest(row['revision'])||!_number(row['quantity'])||!_number(row['reserved'])||
      row['can_count'] is! bool||(row['can_count']==true&&row['reserved']!=0))_invalid();
    last=row['id'] as int;
    rows.add(StockCountRow(last,row['location'] as String,row['revision'] as String,row['quantity'] as num,
      row['reserved'] as num,row['can_count'] as bool));
  }
  return StockCountOptions(List.unmodifiable(rows),raw['quantity_precision'] as int);
}
Map<String,dynamic> stockCountPayload(int company,int warehouse,StockBalance product,StockCountRow row,num counted,String reason){
  if(!_id(row.id)||!row.canCount||row.reserved!=0||!_digest(row.revision)||!counted.isFinite||
    counted<0||counted>100000||counted==row.quantity||reason.trim().isEmpty||reason.trim().length>200)_invalid();
  return {...stockCountScope(company,warehouse,product),'quant_id':row.id,'revision':row.revision,
    'counted':counted,'reason':reason.trim(),'confirmed':true};
}
void validateStockCountResult(Object? raw,int company,int warehouse,StockBalance product,StockCountRow row,num counted){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['product_id']!=product.id||raw['quant_id']!=row.id||raw['applied']!=true||
    raw['before']!=row.quantity||raw['counted']!=counted||!_number(raw['actual'])||
    ((raw['actual'] as num)-counted).abs()>1e-8)_invalid();
}

abstract class StockHistoryService {
  Future<StockHistoryPage> stockHistory(int company,int warehouse,StockBalance product,
    String start,String end,String direction,{int? before});
}
class StockMovement {
  final int id;
  final String date,reference,source,destination,direction;
  final bool inventory;
  final num quantity,delta;
  const StockMovement(this.id,this.date,this.reference,this.source,this.destination,
    this.direction,this.inventory,this.quantity,this.delta);
}
class StockHistoryPage {
  final List<StockMovement> rows;
  final int? next;
  const StockHistoryPage(this.rows,this.next);
}
const stockHistoryDirections=['all','in','out','internal','inventory'];
Map<String,dynamic> stockHistoryPayload(int company,int warehouse,StockBalance product,
  String start,String end,String direction,{int? before}){
  if(!_id(company)||!_id(warehouse)||!_id(product.id)||!validStatementPeriod(start,end)||
    !stockHistoryDirections.contains(direction)||(before!=null&&!_id(before)))_invalid();
  return {'company_id':company,'warehouse_id':warehouse,'product_id':product.id,
    'start_date':start,'end_date':end,'direction':direction,if(before!=null)'before_id':before};
}
StockHistoryPage parseStockHistory(Object? raw,int company,int warehouse,StockBalance product,
  String start,String end,String direction,{int? before}){
  stockHistoryPayload(company,warehouse,product,start,end,direction,before:before);
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['product_id']!=product.id||raw['basis']!='done_native_move_lines'||
    raw['start_date']!=start||raw['end_date']!=end||raw['direction']!=direction||
    raw['rows'] is! List||(raw['rows'] as List).length>25)_invalid();
  final rows=<StockMovement>[];
  var last=before;
  for(final row in raw['rows'] as List){
    if(row is! Map||!_id(row['id'])||(last!=null&&(row['id'] as int)>=last)||
      row['date'] is! String||!RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(row['date'] as String)||
      DateTime.tryParse('${row['date']}Z')==null||
      row['reference'] is! String||(row['reference'] as String).length>500||
      !_text(row['source'],500)||!_text(row['destination'],500)||
      !['in','out','internal'].contains(row['direction'])||row['inventory'] is! bool||
      row['unit']!=product.unit||!_number(row['quantity'])||!_number(row['delta']))_invalid();
    final date=(row['date'] as String).substring(0,10),kind=row['direction'] as String;
    final q=row['quantity'] as num,d=row['delta'] as num;
    if(parseStatementDate(date)==null||date.compareTo(start)<0||date.compareTo(end)>0||q<0||
      d!=(kind=='in'?q:kind=='out'?-q:0)||
      (direction=='inventory'&&row['inventory']!=true)||
      (['in','out','internal'].contains(direction)&&kind!=direction))_invalid();
    last=row['id'] as int;
    rows.add(StockMovement(last,row['date'] as String,row['reference'] as String,
      row['source'] as String,row['destination'] as String,kind,row['inventory'] as bool,q,d));
  }
  final next=raw['next_before_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=last))_invalid();
  return StockHistoryPage(List.unmodifiable(rows),next as int?);
}

abstract class StockReceiptService {
  Future<StockReceiptPage> stockReceipts(int company,int warehouse,String status,String query,{int? before});
  Future<StockReceiptDetail> stockReceipt(int company,int warehouse,int receipt);
}
class StockReceipt {
  final int id;
  final String number,supplier,origin,state;
  final String? scheduled,receivedAt;
  final int? backorderOf;
  const StockReceipt(this.id,this.number,this.supplier,this.origin,this.state,
    this.scheduled,this.receivedAt,this.backorderOf);
}
class StockReceiptPage {
  final List<StockReceipt> rows;
  final int? next;
  const StockReceiptPage(this.rows,this.next);
}
class StockReceiptLine {
  final int id;
  final String product,unit,state,tracking;
  final num demand;
  final num? prepared,received;
  const StockReceiptLine(this.id,this.product,this.unit,this.state,this.tracking,this.demand,this.prepared,this.received);
}
class StockReceiptDetail {
  final StockReceipt receipt;
  final String destination;
  final List<StockReceiptLine> lines;
  final List<StockReceipt> backorders;
  final String? revision;
  final int? precision;
  const StockReceiptDetail(this.receipt,this.destination,this.lines,this.backorders,{this.revision,this.precision});
}
bool _optionalDate(Object? v)=>v==null||v is String&&
  RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(v)&&DateTime.tryParse('${v}Z')!=null;
const stockReceiptStates=['waiting','confirmed','assigned','done'];
StockReceipt _receipt(Object? raw,{bool backorder=false}){
  if(raw is! Map||!_id(raw['id'])||!_text(raw['number'],300)||
    raw['supplier'] is! String||raw['origin'] is! String||
    !(backorder?[...stockReceiptStates,'draft']:stockReceiptStates).contains(raw['state'])||
    !_optionalDate(raw['scheduled'])||!_optionalDate(raw['received_at'])||
    (raw['backorder_of']!=null&&!_id(raw['backorder_of']))||
    (raw['state']=='done'&&raw['received_at']==null)||
    (raw['state']!='done'&&raw['received_at']!=null))_invalid();
  return StockReceipt(raw['id'] as int,raw['number'] as String,raw['supplier'] as String,
    raw['origin'] as String,raw['state'] as String,raw['scheduled'] as String?,
    raw['received_at'] as String?,raw['backorder_of'] as int?);
}
Map<String,dynamic> stockReceiptScope(int company,int warehouse){
  if(!_id(company)||!_id(warehouse))_invalid();
  return {'company_id':company,'warehouse_id':warehouse};
}
Map<String,dynamic> stockReceiptsPayload(int company,int warehouse,String status,String query,{int? before}){
  if(!['open','done','all'].contains(status)||query.length>100||(before!=null&&!_id(before)))_invalid();
  return {...stockReceiptScope(company,warehouse),'status':status,'query':query.trim(),
    if(before!=null)'before_id':before};
}
StockReceiptPage parseStockReceipts(Object? raw,int company,int warehouse,String status,{int? before}){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['status']!=status||raw['rows'] is! List||(raw['rows'] as List).length>25)_invalid();
  final rows=<StockReceipt>[];
  var last=before;
  for(final item in raw['rows'] as List){
    final row=_receipt(item);
    if((last!=null&&row.id>=last)||(status=='done'&&row.state!='done')||
      (status=='open'&&row.state=='done'))_invalid();
    last=row.id;rows.add(row);
  }
  final next=raw['next_before_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=last))_invalid();
  return StockReceiptPage(List.unmodifiable(rows),next as int?);
}
StockReceiptDetail parseStockReceipt(Object? raw,int company,int warehouse,int id){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['basis']!='native_supplier_receipt'||raw['validation_supported'] is! bool||
    !_text(raw['destination'],500)||raw['lines'] is! List||(raw['lines'] as List).length>100||
    raw['backorders'] is! List||(raw['backorders'] as List).length>50)_invalid();
  final receipt=_receipt(raw['receipt']);
  if(receipt.id!=id)_invalid();
  final lines=<StockReceiptLine>[];
  var last=0;
  for(final row in raw['lines'] as List){
    if(row is! Map||!_id(row['id'])||(row['id'] as int)<=last||!_text(row['product'],500)||
      !_text(row['unit'],200)||!['draft','waiting','confirmed','partially_available','assigned','done'].contains(row['state'])||
      !['none','lot','serial'].contains(row['tracking'])||!_number(row['demand'])||
      (row['demand'] as num)<0)_invalid();
    final done=row['state']=='done';
    final qty=row[done?'received':'prepared'];
    if(!_number(qty)||(qty as num)<0||row[done?'prepared':'received']!=null||
      (receipt.state=='done'&&!done))_invalid();
    last=row['id'] as int;
    lines.add(StockReceiptLine(last,row['product'] as String,row['unit'] as String,row['state'] as String,
      row['tracking'] as String,row['demand'] as num,row['prepared'] as num?,row['received'] as num?));
  }
  final backorders=<StockReceipt>[];
  last=0;
  for(final item in raw['backorders'] as List){
    final row=_receipt(item,backorder:true);
    if(row.id<=last||row.backorderOf!=id)_invalid();
    last=row.id;backorders.add(row);
  }
  final supported=raw['validation_supported']==true;
  final revision=raw['revision'],precision=raw['quantity_precision'];
  if(supported&&(!_digest(revision)||precision is! int||precision<0||precision>15||
      receipt.state!='assigned'||lines.isEmpty||lines.length>50||backorders.isNotEmpty||
      lines.any((l)=>l.state!='assigned'||l.tracking!='none'||l.demand<=0||l.demand>100000)))_invalid();
  if(!supported&&revision!=null)_invalid();
  return StockReceiptDetail(receipt,raw['destination'] as String,List.unmodifiable(lines),List.unmodifiable(backorders),
    revision:supported?revision as String:null,precision:supported?precision as int:null);
}

abstract class StockReceiptValidationService {
  Future<StockReceiptDetail> validateReceipt(int company,int warehouse,StockReceiptDetail detail,Map<int,num> quantities);
}
Map<String,dynamic> stockReceiptValidationPayload(int company,int warehouse,StockReceiptDetail detail,Map<int,num> quantities){
  if(!_digest(detail.revision)||detail.receipt.state!='assigned'||detail.precision==null||
    detail.lines.isEmpty||detail.lines.length>50||quantities.length!=detail.lines.length||
    !quantities.values.any((v)=>v>0))_invalid();
  for(final line in detail.lines){
    final qty=quantities[line.id];
    if(qty==null||!qty.isFinite||qty<0||qty>line.demand||line.tracking!='none')_invalid();
  }
  return {...stockReceiptScope(company,warehouse),'picking_id':detail.receipt.id,
    'revision':detail.revision,'confirmed':true,'quantities':[
      for(final line in detail.lines){'move_id':line.id,'quantity':quantities[line.id]},
    ]};
}
StockReceiptDetail parseValidatedReceipt(Object? raw,int company,int warehouse,StockReceiptDetail old,Map<int,num> quantities){
  final result=parseStockReceipt(raw,company,warehouse,old.receipt.id);
  if(result.receipt.state!='done'||result.revision!=null)_invalid();
  // The backend verifies exact quantities by native product/unit, including
  // split backorders. Verify the original move IDs and visible quantities here.
  for(final line in old.lines){
    final matching=result.lines.where((l)=>l.id==line.id).toList();
    final expected=quantities[line.id]!;
    if(expected>0&&(matching.length!=1||matching.single.received!=expected||
      matching.single.product!=line.product||matching.single.unit!=line.unit))_invalid();
    if(expected==0&&matching.any((l)=>(l.received??0)!=0))_invalid();
  }
  if(old.lines.any((l)=>quantities[l.id]!<l.demand)&&result.backorders.isEmpty)_invalid();
  return result;
}

abstract class SupplierReturnService {
  Future<SupplierReturnOptions> supplierReturnOptions(int company,int warehouse,int receipt);
  Future<String> createSupplierReturn(int company,int warehouse,int receipt,SupplierReturnOptions options,Map<int,num> quantities);
}
class SupplierReturnLine {
  final int id;
  final String product,unit;
  final num received,returned,pending,remaining;
  const SupplierReturnLine(this.id,this.product,this.unit,this.received,this.returned,this.pending,this.remaining);
}
class SupplierReturnRef {
  final int id;
  final String number,state;
  const SupplierReturnRef(this.id,this.number,this.state);
}
class SupplierReturnOptions {
  final String revision;
  final bool canCreate;
  final int precision;
  final List<SupplierReturnLine> rows;
  final List<String> returns;
  final List<SupplierReturnRef> refs;
  const SupplierReturnOptions(this.revision,this.canCreate,this.precision,this.rows,this.returns,{this.refs=const []});
}
SupplierReturnOptions parseSupplierReturnOptions(Object? raw,int company,int warehouse,int receipt){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||raw['receipt_id']!=receipt||
    !_digest(raw['revision'])||raw['can_create'] is! bool||raw['quantity_precision'] is! int||
    (raw['quantity_precision'] as int)<0||(raw['quantity_precision'] as int)>15||
    raw['rows'] is! List||(raw['rows'] as List).isEmpty||(raw['rows'] as List).length>50||
    raw['returns'] is! List||(raw['returns'] as List).length>50)_invalid();
  final rows=<SupplierReturnLine>[];
  var last=0;
  for(final r in raw['rows'] as List){
    if(r is! Map||!_id(r['id'])||(r['id'] as int)<=last||!_text(r['product'],500)||!_text(r['unit'],200)||
      ['received','returned','pending','remaining'].any((k)=>!_number(r[k])||(r[k] as num)<0))_invalid();
    final received=r['received'] as num,returned=r['returned'] as num,pending=r['pending'] as num,remaining=r['remaining'] as num;
    if((received-returned-pending-remaining).abs()>1e-8)_invalid();
    last=r['id'] as int;
    rows.add(SupplierReturnLine(last,r['product'] as String,r['unit'] as String,received,returned,pending,remaining));
  }
  final returns=<String>[],refs=<SupplierReturnRef>[];
  last=0;var open=false;
  for(final r in raw['returns'] as List){
    if(r is! Map||!_id(r['id'])||(r['id'] as int)<=last||!_text(r['number'],300)||
      !['draft','waiting','confirmed','assigned','done'].contains(r['state']))_invalid();
    last=r['id'] as int;open=open||r['state']!='done';
    refs.add(SupplierReturnRef(last,r['number'] as String,r['state'] as String));
    returns.add('${r['number']} — ${r['state']=='done'?'منفذ':'غير منفذ'}');
  }
  if(raw['can_create']==true&&(open||!rows.any((r)=>r.remaining>0)))_invalid();
  return SupplierReturnOptions(raw['revision'] as String,raw['can_create'] as bool,
    raw['quantity_precision'] as int,List.unmodifiable(rows),List.unmodifiable(returns),refs:List.unmodifiable(refs));
}
Map<String,dynamic> supplierReturnPayload(int company,int warehouse,int receipt,SupplierReturnOptions options,Map<int,num> quantities){
  if(!_id(receipt)||!options.canCreate||!_digest(options.revision)||quantities.length!=options.rows.length||
      !quantities.values.any((q)=>q>0))_invalid();
  for(final r in options.rows){
    final qty=quantities[r.id];
    if(qty==null||!qty.isFinite||qty<0||qty>r.remaining||qty>100000)_invalid();
  }
  return {...stockReceiptScope(company,warehouse),'picking_id':receipt,'revision':options.revision,'confirmed':true,
    'quantities':[for(final r in options.rows){'move_id':r.id,'quantity':quantities[r.id]}]};
}
String parseSupplierReturnCreated(Object? raw,int company,int warehouse,int receipt,Map<int,num> quantities){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||raw['receipt_id']!=receipt||
    !_id(raw['return_id'])||raw['return_id']==receipt||!_text(raw['number'],300)||raw['state']!='draft'||
    raw['stock_changed']!=false||raw['quantities'] is! List)_invalid();
  final expected=quantities.entries.where((e)=>e.value>0).toList()..sort((a,b)=>a.key.compareTo(b.key));
  final rows=raw['quantities'] as List;
  if(rows.length!=expected.length)_invalid();
  for(var i=0;i<rows.length;i++){
    final r=rows[i];
    if(r is! Map||r['move_id']!=expected[i].key||r['quantity']!=expected[i].value)_invalid();
  }
  return raw['number'] as String;
}

abstract class SupplierReturnDispatchService {
  Future<ReturnDispatchPreview> returnDispatchOptions(int company,int warehouse,int receipt,int returned);
  Future<void> dispatchSupplierReturn(int company,int warehouse,int receipt,int returned,ReturnDispatchPreview preview);
}
class ReturnDispatchLine {
  final int id;
  final String product,unit;
  final num quantity,available;
  final bool eligible;
  const ReturnDispatchLine(this.id,this.product,this.unit,this.quantity,this.available,this.eligible);
}
class ReturnDispatchPreview {
  final int returnId;
  final String number,revision;
  final bool canDispatch;
  final List<ReturnDispatchLine> rows;
  const ReturnDispatchPreview(this.returnId,this.number,this.revision,this.canDispatch,this.rows);
}
Map<String,dynamic> returnDispatchScope(int company,int warehouse,int receipt,int returned){
  if(!_id(receipt)||!_id(returned)||receipt==returned)_invalid();
  return {...stockReceiptScope(company,warehouse),'picking_id':receipt,'return_id':returned};
}
ReturnDispatchPreview parseReturnDispatch(Object? raw,int company,int warehouse,int receipt,int returned){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['receipt_id']!=receipt||raw['return_id']!=returned||!_text(raw['number'],300)||
    !_digest(raw['revision'])||raw['can_dispatch'] is! bool||raw['rows'] is! List||
    (raw['rows'] as List).isEmpty||(raw['rows'] as List).length>50)_invalid();
  final rows=<ReturnDispatchLine>[];
  var last=0;
  for(final r in raw['rows'] as List){
    if(r is! Map||!_id(r['id'])||(r['id'] as int)<=last||!_text(r['product'],500)||
      !_text(r['unit'],200)||!_number(r['quantity'])||!_number(r['available'])||
      (r['quantity'] as num)<=0||(r['quantity'] as num)>100000||r['eligible'] is! bool||
      (r['eligible']==true&&(r['available'] as num)<(r['quantity'] as num)))_invalid();
    last=r['id'] as int;
    rows.add(ReturnDispatchLine(last,r['product'] as String,r['unit'] as String,r['quantity'] as num,
      r['available'] as num,r['eligible'] as bool));
  }
  if(raw['can_dispatch']!=rows.every((r)=>r.eligible))_invalid();
  return ReturnDispatchPreview(returned,raw['number'] as String,raw['revision'] as String,
    raw['can_dispatch'] as bool,List.unmodifiable(rows));
}
Map<String,dynamic> returnDispatchPayload(int company,int warehouse,int receipt,int returned,ReturnDispatchPreview preview){
  if(preview.returnId!=returned||!preview.canDispatch||!_digest(preview.revision)||
    preview.rows.isEmpty||preview.rows.any((r)=>!r.eligible))_invalid();
  return {...returnDispatchScope(company,warehouse,receipt,returned),'revision':preview.revision,'confirmed':true};
}
void validateReturnDispatched(Object? raw,int company,int warehouse,int receipt,int returned,ReturnDispatchPreview preview){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['receipt_id']!=receipt||raw['return_id']!=returned||raw['number']!=preview.number||
    raw['state']!='done'||raw['stock_changed']!=true||raw['rows'] is! List||
    (raw['rows'] as List).length!=preview.rows.length)_invalid();
  final rows=raw['rows'] as List;
  for(var i=0;i<rows.length;i++){
    final r=rows[i];
    if(r is! Map||r['id']!=preview.rows[i].id||r['quantity']!=preview.rows[i].quantity)_invalid();
  }
}

abstract class StockScrapService {
  Future<StockScrapOptions> stockScrapOptions(int company,int warehouse,StockBalance product);
  Future<String> applyStockScrap(int company,int warehouse,StockBalance product,ScrapLocation row,num quantity,int reason);
}
class ScrapLocation {
  final int id;
  final String location,revision;
  final num available;
  final bool eligible;
  const ScrapLocation(this.id,this.location,this.revision,this.available,this.eligible);
}
class ScrapReason {
  final int id;
  final String name;
  const ScrapReason(this.id,this.name);
}
class StockScrapOptions {
  final String destination;
  final int precision;
  final List<ScrapLocation> rows;
  final List<ScrapReason> reasons;
  const StockScrapOptions(this.destination,this.precision,this.rows,this.reasons);
}
StockScrapOptions parseStockScrap(Object? raw,int company,int warehouse,StockBalance product){
  stockCountScope(company,warehouse,product);
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['product_id']!=product.id||raw['unit']!=product.unit||!_text(raw['destination'],500)||
    raw['quantity_precision'] is! int||(raw['quantity_precision'] as int)<0||
    (raw['quantity_precision'] as int)>15||raw['rows'] is! List||(raw['rows'] as List).length>100||
    raw['reasons'] is! List||(raw['reasons'] as List).length>100)_invalid();
  final rows=<ScrapLocation>[];
  var last=0;
  for(final r in raw['rows'] as List){
    if(r is! Map||!_id(r['id'])||(r['id'] as int)<=last||!_text(r['location'],500)||
      !_digest(r['revision'])||!_number(r['available'])||r['eligible'] is! bool||
      (r['eligible']==true&&(r['available'] as num)<=0))_invalid();
    last=r['id'] as int;
    rows.add(ScrapLocation(last,r['location'] as String,r['revision'] as String,r['available'] as num,r['eligible'] as bool));
  }
  final reasons=<ScrapReason>[];
  last=0;
  for(final r in raw['reasons'] as List){
    if(r is! Map||!_id(r['id'])||(r['id'] as int)<=last||!_text(r['name'],300))_invalid();
    last=r['id'] as int;reasons.add(ScrapReason(last,r['name'] as String));
  }
  if(reasons.isEmpty&&rows.any((r)=>r.eligible))_invalid();
  return StockScrapOptions(raw['destination'] as String,raw['quantity_precision'] as int,
    List.unmodifiable(rows),List.unmodifiable(reasons));
}
Map<String,dynamic> stockScrapPayload(int company,int warehouse,StockBalance product,ScrapLocation row,num quantity,int reason){
  if(!_id(row.id)||!row.eligible||!_digest(row.revision)||!quantity.isFinite||
    quantity<=0||quantity>100000||quantity>row.available||!_id(reason))_invalid();
  return {...stockCountScope(company,warehouse,product),'quant_id':row.id,'revision':row.revision,
    'quantity':quantity,'reason_id':reason,'confirmed':true};
}
String parseStockScrapped(Object? raw,int company,int warehouse,StockBalance product,ScrapLocation row,num quantity,int reason){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||raw['product_id']!=product.id||
    raw['quant_id']!=row.id||!_id(raw['move_id'])||!_text(raw['reference'],500)||raw['quantity']!=quantity||
    raw['reason_id']!=reason||raw['state']!='done'||raw['stock_changed']!=true)_invalid();
  return raw['reference'] as String;
}

abstract class StockExpiryService {
  Future<StockExpiryPage> stockExpiry(int company,int warehouse,String status,int days,String query,{int after=0});
}
class StockExpiryRow {
  final int id;
  final String product,lot,location,unit,state;
  final num quantity,reserved;
  final String? expiration,bestBefore,removal,alert;
  final bool removalDue;
  const StockExpiryRow(this.id,this.product,this.lot,this.location,this.unit,this.state,
    this.quantity,this.reserved,this.expiration,this.bestBefore,this.removal,this.alert,this.removalDue);
}
class StockExpiryPage {
  final bool supported;
  final String asOf,until;
  final List<StockExpiryRow> rows;
  final int? next;
  const StockExpiryPage(this.supported,this.asOf,this.until,this.rows,this.next);
}
const expiryStatuses=['attention','expired','soon','missing','removal','all'];
const expiryDays=[7,15,30,60,90];
Map<String,dynamic> stockExpiryPayload(int company,int warehouse,String status,int days,String query,{int after=0}){
  if(!expiryStatuses.contains(status)||!expiryDays.contains(days)||query.length>100||
    after<0||after>2147483647)_invalid();
  return {...stockReceiptScope(company,warehouse),'status':status,'days':days,'query':query.trim(),'after_id':after};
}
StockExpiryPage parseStockExpiry(Object? raw,int company,int warehouse,String status,int days,int after){
  if(raw is! Map||raw['company_id']!=company||raw['warehouse_id']!=warehouse||
    raw['status']!=status||raw['days']!=days||raw['basis']!='native_expiry_lot_quants'||
    raw['supported'] is! bool||raw['as_of']==null||raw['until']==null||
    !_optionalDate(raw['as_of'])||!_optionalDate(raw['until'])||
    raw['rows'] is! List||(raw['rows'] as List).length>25)_invalid();
  final now=raw['as_of'] as String,until=raw['until'] as String;
  if(DateTime.parse('${until}Z').difference(DateTime.parse('${now}Z'))!=Duration(days:days))_invalid();
  final rows=<StockExpiryRow>[];
  var last=after;
  for(final r in raw['rows'] as List){
    if(r is! Map||!_id(r['id'])||(r['id'] as int)<=last||!_text(r['product'],500)||
      r['lot'] is! String||!_text(r['location'],500)||!_text(r['unit'],200)||
      !_number(r['quantity'])||(r['quantity'] as num)<=0||!_number(r['reserved'])||
      (r['reserved'] as num)<0||r['removal_due'] is! bool||
      !['expiration','best_before','removal','alert'].every((k)=>_optionalDate(r[k])))_invalid();
    final expires=r['expiration'] as String?,alert=r['alert'] as String?,removal=r['removal'] as String?;
    final state=expires==null?'missing':expires.compareTo(now)<=0?'expired':
      expires.compareTo(until)<=0||(alert!=null&&alert.compareTo(now)<=0)?'soon':'valid';
    if(r['state']!=state||r['removal_due']!=(removal!=null&&removal.compareTo(now)<=0)||
      (status=='attention'&&state=='valid'&&r['removal_due']!=true)||
      (status=='removal'&&r['removal_due']!=true)||(!['all','attention','removal'].contains(status)&&state!=status))_invalid();
    last=r['id'] as int;
    rows.add(StockExpiryRow(last,r['product'] as String,r['lot'] as String,r['location'] as String,
      r['unit'] as String,state,r['quantity'] as num,r['reserved'] as num,expires,
      r['best_before'] as String?,removal,alert,r['removal_due'] as bool));
  }
  final next=raw['next_after_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=last))_invalid();
  if(raw['supported']==false&&(rows.isNotEmpty||next!=null))_invalid();
  return StockExpiryPage(raw['supported'] as bool,now,until,List.unmodifiable(rows),next as int?);
}
