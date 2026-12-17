import 'dart:convert';
import 'dart:typed_data';
import 'voucher_proofs.dart' show maxVoucherProofBytes, voucherProofMime;

abstract class CatalogAdminService {
  Future<CatalogAdminPage> adminCatalog(int company,String query,String status,{int after=0});
  Future<CatalogAdminProduct> changeCatalog(int company,CatalogAdminProduct product,Map<String,dynamic> change);
}
class CatalogAdminProduct {
  final int id;
  final String name,unit,currency,revision,code,barcode;
  final num price;
  final bool published,owned,canEditPrice,canPublish,hasImage,canEditImage,canEditUnits;
  const CatalogAdminProduct(this.id,this.name,this.unit,this.currency,this.revision,
    this.price,this.published,this.owned,this.canEditPrice,this.canPublish,{this.code='',this.barcode='',this.hasImage=false,this.canEditImage=false,this.canEditUnits=false});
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
    raw['published'] as bool,raw['owned'] as bool,raw['can_edit_price'] as bool,raw['can_publish'] as bool,
    code:raw['code'] is String?raw['code'] as String:'',barcode:raw['barcode'] is String?raw['barcode'] as String:'',
    hasImage:raw['has_image']==true,canEditImage:raw['can_edit_image']==true&&raw['owned']==true&&raw['single_variant']==true,
    canEditUnits:raw['can_edit_units']==true&&raw['owned']==true&&raw['single_variant']==true);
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

abstract class CatalogCreateService {
  Future<CatalogUnitsPage> catalogUnits(int company,String query,{int after=0});
  Future<CatalogAdminProduct> createCatalogProduct(int company,Map<String,dynamic> draft);
}
class CatalogUnit {
  final int id;
  final String name;
  const CatalogUnit(this.id,this.name);
}
class CatalogUnitsPage {
  final List<CatalogUnit> rows;
  final int? next;
  const CatalogUnitsPage(this.rows,this.next);
}
CatalogUnitsPage parseCatalogUnits(Object? raw,int company,int after){
  if(raw is! Map||raw['company_id']!=company||raw['rows'] is! List||(raw['rows'] as List).length>50)_invalid();
  final rows=<CatalogUnit>[];
  var last=after;
  for(final item in raw['rows'] as List){
    if(item is! Map||!_id(item['id'])||(item['id'] as int)<=last||!_label(item['name'],200))_invalid();
    last=item['id'] as int;
    rows.add(CatalogUnit(last,item['name'] as String));
  }
  final next=raw['next_after_id'];
  if(next!=null&&(!_id(next)||next!=last||last<=after))_invalid();
  return CatalogUnitsPage(List.unmodifiable(rows),next as int?);
}
Map<String,dynamic> catalogCreatePayload(int company,Map<String,dynamic> draft){
  final keys={'name','code','barcode','unit_id','base_price'};
  if(!_id(company)||draft.length!=keys.length||!keys.every(draft.containsKey)||
    !_label(draft['name'],120)||(draft['name'] as String).contains('\u0000')||
    draft['code'] is! String||!RegExp(r'^[A-Za-z0-9][A-Za-z0-9./-]{0,63}$').hasMatch(draft['code'] as String)||
    draft['barcode'] is! String||!RegExp(r'^[A-Za-z0-9-]{0,64}$').hasMatch(draft['barcode'] as String)||
    !_id(draft['unit_id'])||!_price(draft['base_price']))_invalid();
  return {'company_id':company,'draft':{...draft,'name':(draft['name'] as String).trim(),
    'code':(draft['code'] as String).toUpperCase()}};
}
CatalogAdminProduct parseCatalogCreated(Object? raw,Map<String,dynamic> draft){
  if(raw is! Map||raw['created'] is! bool)_invalid();
  final product=parseCatalogAdminProduct(raw['product']);
  if(!product.owned||product.code!=(draft['code'] as String).toUpperCase()||
    product.barcode!=draft['barcode']||product.price!=draft['base_price'])_invalid();
  return product;
}

abstract class CatalogImageService {
  Future<Uint8List?> catalogImage(int company,CatalogAdminProduct product);
  Future<CatalogAdminProduct> changeCatalogImage(int company,CatalogAdminProduct product,Uint8List? bytes);
}

Map<String,dynamic> catalogImageScope(int company,CatalogAdminProduct product){
  if(!_id(company)||!_id(product.id)||!_revision(product.revision))_invalid();
  return {'company_id':company,'product_id':product.id,'revision':product.revision};
}
Map<String,dynamic> catalogImageChange(int company,CatalogAdminProduct product,Uint8List? bytes){
  if(!product.owned||!product.canEditImage||
    (bytes!=null&&(bytes.isEmpty||bytes.length>maxVoucherProofBytes||voucherProofMime(bytes)==null)))_invalid();
  return {...catalogImageScope(company,product),'change':{'image':bytes==null?false:base64Encode(bytes)}};
}
Uint8List? parseCatalogImage(Object? raw,CatalogAdminProduct product){
  if(raw is! Map||raw['id']!=product.id||raw['revision']!=product.revision)_invalid();
  final encoded=raw['image'];
  if(encoded==null){if(product.hasImage)_invalid();return null;}
  if(!product.hasImage||encoded is! String||encoded.length>350000)_invalid();
  final bytes=base64Decode(encoded);
  if(bytes.isEmpty||bytes.length>256*1024||voucherProofMime(bytes)==null)_invalid();
  return bytes;
}
CatalogAdminProduct parseCatalogImageChanged(Object? raw,CatalogAdminProduct old,bool expectedImage){
  final row=parseCatalogAdminProduct(raw);
  if(row.id!=old.id||!row.owned||row.price!=old.price||row.currency!=old.currency||
    row.published!=old.published||row.hasImage!=expectedImage)_invalid();
  return row;
}

abstract class CatalogSaleUnitService {
  Future<CatalogSaleUnitPage> catalogSaleUnits(int company,CatalogAdminProduct product,String query,{int after=0});
  Future<CatalogAdminProduct> changeCatalogSaleUnit(int company,CatalogAdminProduct product,int unit,bool enabled);
}
class CatalogSaleUnit {
  final int id;
  final String name;
  final num? baseQuantity;
  final bool enabled;
  const CatalogSaleUnit(this.id,this.name,this.baseQuantity,this.enabled);
}
class CatalogSaleUnitPage {
  final CatalogUnit base;
  final List<CatalogSaleUnit> configured,rows;
  final int? next;
  const CatalogSaleUnitPage(this.base,this.configured,this.rows,this.next);
}
CatalogSaleUnitPage parseCatalogSaleUnits(Object? raw,CatalogAdminProduct product,int after){
  if(raw is! Map||raw['product_id']!=product.id||raw['revision']!=product.revision||
    raw['base_unit'] is! Map||raw['configured'] is! List||raw['rows'] is! List||
    (raw['configured'] as List).length>100||(raw['rows'] as List).length>50)_invalid();
  final base=raw['base_unit'] as Map;
  if(!_id(base['id'])||!_label(base['name'],200)||base['name']!=product.unit)_invalid();
  List<CatalogSaleUnit> parse(List data,{required bool configured}){
    final units=<CatalogSaleUnit>[];
    var last=configured?0:after;
    for(final row in data){
      if(row is! Map||!_id(row['id'])||(row['id'] as int)<=last||
        row['id']==base['id']||!_label(row['name'],200)||row['enabled'] is! bool||
        (configured&&row['enabled']!=true))_invalid();
      final q=row['base_quantity'];
      if(q!=null&&!(q is num&&q.isFinite&&q>0))_invalid();
      last=row['id'] as int;
      units.add(CatalogSaleUnit(last,row['name'] as String,q as num?,row['enabled'] as bool));
    }
    return List.unmodifiable(units);
  }
  final configured=parse(raw['configured'] as List,configured:true);
  final rows=parse(raw['rows'] as List,configured:false);
  for(final row in rows){
    if(row.enabled!=configured.any((u)=>u.id==row.id))_invalid();
  }
  final next=raw['next_after_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=rows.last.id))_invalid();
  return CatalogSaleUnitPage(CatalogUnit(base['id'] as int,base['name'] as String),configured,rows,next as int?);
}
Map<String,dynamic> catalogSaleUnitChange(int company,CatalogAdminProduct product,int unit,bool enabled){
  if(!product.owned||!product.canEditUnits||!_id(unit))_invalid();
  return {...catalogImageScope(company,product),'change':{'sale_unit':{'unit_id':unit,'enabled':enabled}}};
}
CatalogAdminProduct parseCatalogSaleUnitChanged(Object? raw,CatalogAdminProduct old){
  final row=parseCatalogAdminProduct(raw);
  if(row.id!=old.id||!row.owned||row.unit!=old.unit||row.currency!=old.currency||
    row.price!=old.price||row.published!=old.published||row.hasImage!=old.hasImage)_invalid();
  return row;
}
