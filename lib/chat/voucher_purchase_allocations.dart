import 'voucher_service.dart';

abstract class VoucherPurchaseAllocationService {
  Future<List<OwnedVoucherFamily>> voucherFamilies(int account,VoucherRow row);
  Future<PurchaseAllocations> familyVoucherAllocations(int account,VoucherRow row,int family);
  Future<PurchaseAllocations> posVoucherAllocations(int account,int? company,VoucherRow row);
}

class OwnedVoucherFamily {
  final int id;
  final String name;
  final bool archived;
  const OwnedVoucherFamily(this.id,this.name,this.archived);
}

class PurchaseAllocations {
  final String status;
  final bool excluded;
  final List<List<String>> rows;
  const PurchaseAllocations(this.status,this.excluded,this.rows);
}

Never _invalid()=>throw const FormatException('Invalid purchase allocations');
bool _id(Object? value)=>value is int && value>0 && value<=2147483647;
bool _name(Object? value,[int limit=200])=>value is String&&value.trim().isNotEmpty&&value.length<=limit;
bool _amount(Object? value)=>value is num&&value.isFinite&&value>=0;

void checkPurchaseScope(int account,int? company,VoucherRow row) {
  if(!_id(account)||row.account!=account||
      (company!=null&&(!_id(company)||row.company!=company))||row.kind!='receipt') _invalid();
}

List<OwnedVoucherFamily> parseOwnedVoucherFamilies(Object? raw) {
  if(raw is! Map||raw['owned'] is! List||(raw['owned'] as List).length>500) _invalid();
  final ids=<int>{},rows=<OwnedVoucherFamily>[];
  for(final item in raw['owned'] as List) {
    if(item is! Map||!_id(item['id'])||!_name(item['name'],120)||
        item['archived'] is! bool||!ids.add(item['id'] as int)) _invalid();
    rows.add(OwnedVoucherFamily(item['id'] as int,item['name'] as String,item['archived'] as bool));
  }
  return List.unmodifiable(rows);
}

PurchaseAllocations parsePurchaseAllocations(Object? raw,VoucherRow row,{int? family}) {
  if(raw is! Map||!_id(raw['currency_id'])||
    !['linked','unlinked','cancelled','reversed','needs_review'].contains(raw['status'])||
    raw['basis']!='current_native_invoice_allocations'||
    raw['other_allocations_excluded'] is! bool||
    raw['rows'] is! List||(raw['rows'] as List).length>5000||
    (family!=null&&(!_id(family)||raw['family_id']!=family||raw['voucher_id']!=row.id))) _invalid();
  if(raw['status']!='linked'&&(raw['rows'] as List).isNotEmpty) _invalid();
  final ids=<int>{},rows=<List<String>>[];
  for(final item in raw['rows'] as List) {
    if(item is! Map||!_id(item['invoice_id'])||!ids.add(item['invoice_id'] as int)||
      !_name(item['name'])||item['kind']!='out_invoice'||
      item['payment_currency_id']!=raw['currency_id']||item['payment_currency']!=row.currency||
      item['invoice_currency_id']!=raw['currency_id']||item['invoice_currency']!=row.currency||
      !_amount(item['amount'])||!_amount(item['invoice_amount'])) _invalid();
    final references=<String>[];
    String source;
    if(family==null){
      if(!_id(item['pos_order_id'])||!_name(item['pos_reference'])) _invalid();
      source='نقطة بيع';
      references.add(item['pos_reference'] as String);
    }else{
      if(!['sale','pos'].contains(item['source'])||item['orders'] is! List||
          (item['orders'] as List).isEmpty||(item['orders'] as List).length>500) _invalid();
      source=item['source']=='pos'?'نقطة بيع':'طلب بيع';
      final orderIds=<int>{};
      for(final order in item['orders'] as List){
        if(order is! Map||!_id(order['id'])||!_name(order['reference'])||
          !orderIds.add(order['id'] as int)) _invalid();
        references.add(order['reference'] as String);
      }
    }
    // Keep complete order references separate from bounded A2UI table cells.
    for(var i=0;i<references.length;i++){
      rows.add(List.unmodifiable([
        item['name'] as String,source,references[i],
        if(i==0) '${item['amount']} ${row.currency}' else '—',
      ]));
    }
    if(rows.length>10000) _invalid();
  }
  return PurchaseAllocations(raw['status'] as String,raw['other_allocations_excluded'] as bool,List.unmodifiable(rows));
}
