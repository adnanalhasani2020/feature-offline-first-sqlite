abstract class CatalogAdminService {
  Future<CatalogAdminPage> adminCatalog(int company,String query,String status,{int after=0});
  Future<CatalogAdminProduct> changeCatalog(int company,CatalogAdminProduct product,Map<String,dynamic> change);
}
class CatalogAdminProduct {
  final int id;
  final String name,unit,currency,revision;
  final num price;
  final bool published,owned,canEditPrice,canPublish;
  const CatalogAdminProduct(this.id,this.name,this.unit,this.currency,this.revision,
    this.price,this.published,this.owned,this.canEditPrice,this.canPublish);
}
class CatalogAdminPage {
  final List<CatalogAdminProduct> rows;
  final int? next;
  const CatalogAdminPage(this.rows,this.next);
}
Never _invalid()=>throw const FormatException('Invalid native catalog');
bool _id(Object? v)=>v is int&&v>0&&v<=2147483647;
bool _label(Object? v,int max)=>v is String&&v.trim().isNotEmpty&&v.length<=max;
bool _price(Object? v)=>v is num&&v.isFinite&&v>=0&&v<=1000000000000;
bool _revision(Object? v)=>v is String&&RegExp(r'^[a-f0-9]{64}$').hasMatch(v);
CatalogAdminProduct parseCatalogAdminProduct(Object? raw) {
  if(raw is! Map||!_id(raw['id'])||!_label(raw['name'],500)||!_label(raw['unit'],120)||
    !_label(raw['currency'],16)||!_revision(raw['revision'])||!_price(raw['base_price'])||
    ['published','owned','single_variant','can_edit_price','can_publish'].any((k)=>raw[k] is! bool)||
    (raw['can_edit_price']==true&&(raw['owned']!=true||raw['single_variant']!=true))||
    (raw['can_publish']==true&&raw['owned']!=true)) _invalid();
  return CatalogAdminProduct(raw['id'] as int,raw['name'] as String,raw['unit'] as String,
    raw['currency'] as String,raw['revision'] as String,raw['base_price'] as num,
    raw['published'] as bool,raw['owned'] as bool,raw['can_edit_price'] as bool,raw['can_publish'] as bool);
}
Map<String,dynamic> catalogAdminQuery(int company,String query,String status,int after) {
  if(!_id(company)||after<0||after>2147483647||query.length>100||
    !['all','published','unpublished'].contains(status))_invalid();
  return {'company_id':company,'query':query.trim(),'status':status,'after_id':after};
}
CatalogAdminPage parseCatalogAdminPage(Object? raw,int company,int after,String status) {
  if(raw is! Map||raw['company_id']!=company||raw['rows'] is! List||
    (raw['rows'] as List).length>25)_invalid();
  final rows=<CatalogAdminProduct>[];
  var last=after;
  for(final item in raw['rows'] as List){
    final row=parseCatalogAdminProduct(item);
    if(row.id<=last||(status=='published'&&!row.published)||(status=='unpublished'&&row.published))_invalid();
    last=row.id;rows.add(row);
  }
  final next=raw['next_after_id'];
  if(next!=null&&(!_id(next)||next!=last||last<=after))_invalid();
  return CatalogAdminPage(List.unmodifiable(rows),next as int?);
}
Map<String,dynamic> catalogAdminChange(int company,CatalogAdminProduct product,Map<String,dynamic> change){
  if(!_id(company)||!_id(product.id)||!_revision(product.revision)||!product.owned||change.length!=1||
      !(change.containsKey('base_price')&&product.canEditPrice&&_price(change['base_price'])||
      change.containsKey('published')&&product.canPublish&&change['published'] is bool))_invalid();
  return {'company_id':company,'product_id':product.id,'revision':product.revision,'change':Map.of(change)};
}
CatalogAdminProduct parseCatalogAdminChange(Object? raw,CatalogAdminProduct old,Map<String,dynamic> change){
  final row=parseCatalogAdminProduct(raw);
  if(row.id!=old.id||!row.owned||row.currency!=old.currency||
    (change.containsKey('base_price')&&(row.price!=change['base_price']||row.published!=old.published))||
    (change.containsKey('published')&&(row.published!=change['published']||row.price!=old.price)))_invalid();
  return row;
}
