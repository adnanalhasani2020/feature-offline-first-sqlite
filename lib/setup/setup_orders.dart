part of 'store_setup.dart';

const orderEnabled='matjari_remote_orders';
const orderCash='matjari_remote_cash_requests';
const orderBank='matjari_remote_bank_requests';
const orderDelivery='matjari_remote_delivery';
const orderFlags=[orderEnabled,orderCash,orderBank,orderDelivery];

class OrderSettings {
  final int company;
  final Map<String,bool> flags;
  final int productCount;
  const OrderSettings._(this.company,this.flags,this.productCount);
  factory OrderSettings.read(int company,dynamic row){
    if(!_id(company)||row is! Map||row['id']!=company||row['active']!=true) _invalid();
    final flags=<String,bool>{};
    for(final key in orderFlags){
      if(row[key] is! bool)_invalid();
      flags[key]=row[key] as bool;
    }
    final products=row['matjari_remote_product_ids'];
    if(products is! List||!products.every(_id)||products.toSet().length!=products.length)_invalid();
    return OrderSettings._(company,Map.unmodifiable(flags),products.length);
  }
  bool get enabled=>flags[orderEnabled]!;
  Values changes(Map<String,bool> draft){
    if(draft.length!=orderFlags.length||!orderFlags.every(draft.containsKey))_invalid();
    return {for(final key in orderFlags)if(draft[key]!=flags[key])key:draft[key]};
  }
}

extension StoreOrderSetup on StoreSetup {
  Future<OrderSettings> orderSettings()async{
    await _checkCompany();
    if(!await _group(_adminGroup))throw const ChatFailure('إعدادات الطلبات تتطلب مسؤول إعدادات أودو.');
    final rows=await _call('res.company','read',[[company]],{
      'fields':['id','active',...orderFlags,'matjari_remote_product_ids'],
    });
    if(rows is! List||rows.length!=1)_invalid();
    return OrderSettings.read(company,rows.single);
  }
  Future<void> saveOrderSettings(OrderSettings old,Map<String,bool> draft)async{
    if(old.company!=company)_invalid();
    final patch=old.changes(draft);
    if(patch.isEmpty)return;
    final current=await orderSettings();
    if(orderFlags.any((key)=>old.flags[key]!=current.flags[key])||old.productCount!=current.productCount){
      throw const ChatFailure('تغيرت حالة تجهيز الطلبات. حدّث البيانات قبل الحفظ.');
    }
    if(await _call('res.company','write',[[company],patch])!=true)_invalid();
    final after=await orderSettings();
    if(after.changes(draft).isNotEmpty)throw const ChatFailure('لم يتأكد حفظ خيارات الطلبات.');
  }
}
