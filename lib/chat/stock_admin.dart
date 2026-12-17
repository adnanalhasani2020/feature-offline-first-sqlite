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
