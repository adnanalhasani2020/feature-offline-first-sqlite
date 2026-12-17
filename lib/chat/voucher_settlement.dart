import 'voucher_service.dart';

abstract class VoucherSettlementService {
  Future<SettlementOptions> settlementOptions(int account, int company, VoucherRow row, {int? before});
  Future<SettlementPlan> previewSettlement(int account, int company, VoucherRow row,
      SettlementOptions options, List<int> invoices);
  Future<VoucherRow> confirmSettlement(int account, int company, VoucherRow row,
      SettlementPlan plan, {required bool confirmed});
}

class SettlementInvoice {
  final int id;
  final String name;
  final num residual;
  const SettlementInvoice(this.id, this.name, this.residual);
}

class SettlementOptions {
  final int voucher, revision, currencyId;
  final String currency;
  final num available;
  final List<SettlementInvoice> invoices;
  final int? next;
  const SettlementOptions(this.voucher, this.revision, this.currencyId, this.currency,
    this.available, this.invoices, this.next);
}

class SettlementAllocation {
  final int invoice;
  final String name, amountText;
  final num residual, amount;
  const SettlementAllocation(this.invoice, this.name, this.residual, this.amount, this.amountText);
}

class SettlementPlan {
  final int voucher, revision, currencyId;
  final String currency;
  final num available, allocated, remaining;
  final List<SettlementAllocation> rows;
  const SettlementPlan(this.voucher, this.revision, this.currencyId, this.currency,
    this.available, this.allocated, this.remaining, this.rows);
}

Never _invalid() => throw const FormatException('Invalid settlement');
bool _id(Object? v) => v is int && v > 0 && v <= 2147483647;
bool _amount(Object? v) => v is num && v.isFinite && v >= 0;
bool _name(Object? v) => v is String && v.isNotEmpty && v.length <= 200;

bool canSettleVoucher(VoucherRow row, int? company) =>
  company != null && row.company == company && row.state == 'accepted' &&
  row.paymentStatus == 'linked' && row.kind == 'receipt' &&
  ['none','rejected','withdrawn'].contains(row.cancellationState);

void checkSettlementScope(int account, int company, VoucherRow row) {
  if (!_id(account) || !_id(company) || row.account != account ||
      !canSettleVoucher(row, company)) _invalid();
}

SettlementOptions parseSettlementOptions(Object? raw, VoucherRow row, {int? before}) {
  if (raw is! Map || raw['revision'] != row.revision || !_id(raw['currency_id']) ||
      raw['currency'] != row.currency || !_amount(raw['available']) ||
      raw['rows'] is! List || (raw['rows'] as List).length > 50) _invalid();
  final invoices = <SettlementInvoice>[];
  var last = before;
  for (final item in raw['rows'] as List) {
    if (item is! Map || !_id(item['invoice_id']) || !_name(item['name']) ||
        !_amount(item['residual']) || (item['residual'] as num) <= 0 ||
        (last != null && (item['invoice_id'] as int) >= last)) _invalid();
    last = item['invoice_id'] as int;
    invoices.add(SettlementInvoice(last, item['name'] as String, item['residual'] as num));
  }
  final next = raw['next_before_id'];
  if (next != null && (!_id(next) ||
      (last != null && (next as int) > last) ||
      (before != null && (next as int) >= before))) _invalid();
  return SettlementOptions(row.id,row.revision,raw['currency_id'] as int,row.currency,
    raw['available'] as num,List.unmodifiable(invoices),next as int?);
}

Map<String,dynamic> settlementPreviewPayload(int account,int company,VoucherRow row,
    SettlementOptions options,List<int> invoices) {
  checkSettlementScope(account,company,row);
  if (options.voucher != row.id || options.revision != row.revision ||
      options.currency != row.currency || invoices.isEmpty || invoices.length > 20 ||
      invoices.toSet().length != invoices.length ||
      invoices.any((id) => !options.invoices.any((i) => i.id == id))) _invalid();
  return {'voucher_id':row.id,'company_id':company,'invoice_ids':List<int>.of(invoices)};
}

SettlementPlan parseSettlementPlan(Object? raw,VoucherRow row,List<int> invoices,int currencyId) {
  if (raw is! Map || raw['revision'] != row.revision ||
      raw['currency_id'] != currencyId || raw['currency'] != row.currency ||
      ['available','allocated','remaining'].any((k) => !_amount(raw[k])) ||
      raw['rows'] is! List || (raw['rows'] as List).length != invoices.length ||
      invoices.isEmpty || invoices.length > 20 || invoices.toSet().length != invoices.length) _invalid();
  final rows = <SettlementAllocation>[];
  for (final item in raw['rows'] as List) {
    if (item is! Map || item['invoice_id'] != invoices[rows.length] ||
        !_name(item['name']) || !_amount(item['residual']) ||
        !_amount(item['amount']) || (item['amount'] as num) <= 0 ||
        item['amount_text'] is! String ||
        !RegExp(r'^[0-9]{1,12}(\.[0-9]{1,6})?$').hasMatch(item['amount_text'] as String) ||
        num.tryParse(item['amount_text'] as String) != item['amount'] ||
        (item['amount'] as num) > (item['residual'] as num)) _invalid();
    rows.add(SettlementAllocation(item['invoice_id'] as int,item['name'] as String,
      item['residual'] as num,item['amount'] as num,item['amount_text'] as String));
  }
  return SettlementPlan(row.id,row.revision,currencyId,row.currency,
    raw['available'] as num,raw['allocated'] as num,raw['remaining'] as num,List.unmodifiable(rows));
}

Map<String,dynamic> settlementConfirmPayload(int account,int company,VoucherRow row,
    SettlementPlan plan,{required bool confirmed}) {
  checkSettlementScope(account,company,row);
  if (!confirmed || plan.voucher != row.id || plan.revision != row.revision ||
      plan.currency != row.currency || plan.rows.isEmpty || plan.rows.length > 20 ||
      plan.rows.map((r) => r.invoice).toSet().length != plan.rows.length) _invalid();
  return {'voucher_id':row.id,'company_id':company,'revision':row.revision,'confirmed':true,
    'allocations':[for (final r in plan.rows) {'invoice_id':r.invoice,'amount':r.amountText}]};
}

VoucherRow parseSettlementResult(Object? raw,int account,int company,VoucherRow row,SettlementPlan plan) {
  if (raw is! Map) _invalid();
  final updated = parseVoucher(raw['voucher'],account,company);
  if (updated.id != row.id || updated.revision != row.revision + 1 ||
      updated.state != 'accepted' || updated.paymentStatus != 'linked' ||
      updated.amount != row.amount || updated.currency != row.currency ||
      updated.nativePayment != row.nativePayment) _invalid();
  final result = parseSettlementPlan(raw['allocation'],row,
    plan.rows.map((r)=>r.invoice).toList(),plan.currencyId);
  if (result.available != plan.available || result.allocated != plan.allocated ||
      result.remaining != plan.remaining ||
      List.generate(plan.rows.length,(i)=>result.rows[i].amountText == plan.rows[i].amountText)
        .any((same)=>!same)) _invalid();
  return updated;
}
