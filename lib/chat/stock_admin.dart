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
  const StockBalance(this.id,this.name,this.unit,this.tracking,this.code,this.onHand,this.reserved,this.available);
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
      item['code'] as String,q,r,a));
  }
  final next=raw['next_after_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=last))_invalid();
  return StockAdminPage(List.unmodifiable(rows),next as int?,raw['as_of'] as String);
}
