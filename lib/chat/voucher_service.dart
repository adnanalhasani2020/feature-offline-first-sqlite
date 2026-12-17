import 'statement_service.dart';

abstract class VoucherService {
  Future<VoucherPage> vouchers(int account, int? company, {int? before});
  Future<void> decideVoucher(int account, int? company, VoucherRow row,
      String action, String reason);
}

class VoucherPage {
  final List<VoucherRow> rows;
  final int? next;
  const VoucherPage(this.rows, this.next);
}

class VoucherRow {
  final int id, account, company, revision;
  final String kind, currency, date, method, state, paymentStatus, origin, proposer, reference, note;
  final String? nativePayment, cancellationSide;
  final int? paymentId, reversalMoveId, replacesId, replacementId;
  final String cancellationState, cancellationReason;
  final num amount;
  const VoucherRow({required this.id, required this.account, required this.company,
    required this.revision, required this.kind, required this.currency,
    required this.date, required this.method, required this.state,
    required this.paymentStatus, required this.origin, required this.proposer,
    required this.reference, required this.note, required this.nativePayment,
    required this.amount, this.cancellationState = 'unknown',
    this.cancellationSide, this.cancellationReason = '', this.paymentId,
    this.reversalMoveId, this.replacesId, this.replacementId});

  List<String> actions(int? companyId) {
    if (state != 'pending' || paymentStatus != 'unlinked') return const [];
    final side = companyId == null ? 'customer' : 'merchant';
    return [
      if (proposer != side) ...[if (side == 'customer') 'accept', 'reject'],
      if (origin == side) 'withdraw',
    ];
  }
}

Never _invalid() => throw const FormatException('Invalid voucher response');
bool _id(Object? v) => v is int && v > 0 && v <= 2147483647;
bool _text(Object? v, int limit) => v is String && v.length <= limit;

VoucherRow parseVoucher(Object? raw, int account, int? company) {
  if (raw is! Map || !_id(raw['id']) || raw['account_id'] != account ||
      !_id(raw['company_id']) || (company != null && raw['company_id'] != company) ||
      !_id(raw['revision']) || !['receipt','disbursement'].contains(raw['kind']) ||
      !_text(raw['currency'], 16) || raw['currency'] == '' ||
      raw['amount'] is! num || !(raw['amount'] as num).isFinite ||
      (raw['amount'] as num) <= 0 || raw['payment_date'] is! String ||
      parseStatementDate(raw['payment_date'] as String) == null ||
      !['cash','bank','other'].contains(raw['method']) ||
      !['pending','confirmed','accepted','rejected','withdrawn','cancelled'].contains(raw['state']) ||
      !['unlinked','linked','cancelled','reversed','needs_review'].contains(raw['payment_status']) ||
      !['customer','merchant'].contains(raw['origin']) ||
      !['customer','merchant'].contains(raw['proposer_side']) ||
      !_text(raw['reference'],120) || !_text(raw['note'],1000) ||
      (raw['native_payment_number'] != null && !_text(raw['native_payment_number'],200))) _invalid();
  final cancelState = raw['cancellation_state'] ?? 'unknown';
  final cancelSide = raw['cancellation_side'];
  final cancelReason = raw['cancellation_reason'] ?? '';
  if (!['unknown','none','pending','rejected','agreed','resolved','withdrawn'].contains(cancelState) ||
      (cancelSide != null && !['merchant','customer'].contains(cancelSide)) ||
      (['pending','agreed'].contains(cancelState) && cancelSide == null) ||
      !_text(cancelReason,1000)) _invalid();
  for (final field in ['payment_id','reversal_move_id','replaces_id','replacement_id']) {
    if (raw[field] != null && !_id(raw[field])) _invalid();
  }
  if (raw['replaces_id'] == raw['id'] || raw['replacement_id'] == raw['id']) _invalid();
  return VoucherRow(id: raw['id'] as int, account: account,
    paymentId: raw['payment_id'] as int?, reversalMoveId: raw['reversal_move_id'] as int?,
    replacesId: raw['replaces_id'] as int?, replacementId: raw['replacement_id'] as int?,
    cancellationState: cancelState as String, cancellationSide: cancelSide as String?,
    cancellationReason: cancelReason as String,
    company: raw['company_id'] as int, revision: raw['revision'] as int,
    kind: raw['kind'] as String, currency: raw['currency'] as String,
    date: raw['payment_date'] as String, method: raw['method'] as String,
    state: raw['state'] as String, paymentStatus: raw['payment_status'] as String,
    origin: raw['origin'] as String, proposer: raw['proposer_side'] as String,
    reference: raw['reference'] as String, note: raw['note'] as String,
    nativePayment: raw['native_payment_number'] as String?, amount: raw['amount'] as num);
}

VoucherPage parseVoucherPage(Object? raw, int account, int? company, {int? before}) {
  if (raw is! Map || raw['rows'] is! List || (raw['rows'] as List).length > 50) _invalid();
  final rows = <VoucherRow>[];
  var last = before;
  for (final item in raw['rows'] as List) {
    final row = parseVoucher(item, account, company);
    if (last != null && row.id >= last) _invalid();
    rows.add(row); last = row.id;
  }
  final next = raw['next_before_id'];
  if (next != null && (!_id(next) || rows.isEmpty || next != last)) _invalid();
  return VoucherPage(List.unmodifiable(rows), next as int?);
}

Map<String, dynamic> voucherDecisionPayload(int account, int? company,
    VoucherRow row, String action, String reason) {
  if (row.account != account || (company != null && row.company != company) ||
      !row.actions(company).contains(action) || reason.length > 1000 ||
      (action == 'reject' && reason.trim().isEmpty)) _invalid();
  return {'voucher_id': row.id, 'revision': row.revision, 'action': action,
    if (company != null) 'company_id': company, 'reason': reason.trim()};
}

abstract class VoucherSubmissionService {
  Future<VoucherCurrencies> voucherCurrencies(int account, int? company);
  Future<VoucherRow> submitVoucher(int account, int? company, String key, VoucherDraft draft);
}

class VoucherCurrency {
  final int id;
  final String code;
  final num rounding;
  const VoucherCurrency(this.id, this.code, this.rounding);
}

class VoucherCurrencies {
  final int companyCurrency;
  final List<VoucherCurrency> rows;
  const VoucherCurrencies(this.companyCurrency, this.rows);
}

VoucherCurrencies parseVoucherCurrencies(Object? raw) {
  if (raw is! Map || !_id(raw['company_currency_id']) ||
      raw['rows'] is! List || (raw['rows'] as List).length > 300) _invalid();
  final rows = <VoucherCurrency>[];
  final ids = <int>{};
  for (final item in raw['rows'] as List) {
    if (item is! Map || !_id(item['id']) || !_text(item['code'], 16) ||
        item['code'] == '' || item['rounding'] is! num ||
        !(item['rounding'] as num).isFinite || (item['rounding'] as num) <= 0 ||
        !ids.add(item['id'] as int)) _invalid();
    rows.add(VoucherCurrency(item['id'] as int, item['code'] as String, item['rounding'] as num));
  }
  if (!ids.contains(raw['company_currency_id'])) _invalid();
  return VoucherCurrencies(raw['company_currency_id'] as int, List.unmodifiable(rows));
}

String? normalizeVoucherAmount(String input, num rounding) {
  var value = input.trim().replaceAll('٫', '.').replaceAll(',', '.');
  for (var i = 0; i < 10; i++) {
    value = value.replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i').replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i');
  }
  if (!RegExp(r'^[0-9]{1,12}(\.[0-9]{1,6})?$').hasMatch(value) ||
      !rounding.isFinite || rounding <= 0) return null;
  BigInt scaled(String text) {
    final parts = text.split('.');
    return BigInt.parse(parts.first + (parts.length == 2 ? parts.last : '').padRight(6,'0'));
  }
  final stepText = rounding.toStringAsFixed(6);
  if (num.tryParse(stepText) != rounding) return null;
  final step = scaled(stepText), amount = scaled(value);
  if (step <= BigInt.zero || amount <= BigInt.zero || amount % step != BigInt.zero) return null;
  final numeric = num.tryParse(value);
  if (numeric == null || !numeric.isFinite ||
      scaled(numeric.toStringAsFixed(6)) != amount) return null;
  return value;
}

class VoucherDraft {
  final String kind, amount, date, method, reference, note;
  final VoucherCurrency currency;
  const VoucherDraft({required this.kind, required this.amount, required this.date,
    required this.method, required this.currency, this.reference = '', this.note = ''});
}

Map<String, dynamic> voucherSubmitPayload(int account, int? company, String key, VoucherDraft draft) {
  final amount = normalizeVoucherAmount(draft.amount, draft.currency.rounding);
  if (!_id(account) || (company != null && !_id(company)) ||
      !RegExp(r'^[A-Za-z0-9_-]{16,80}$').hasMatch(key) ||
      !['receipt','disbursement'].contains(draft.kind) ||
      !['cash','bank','other'].contains(draft.method) || !_id(draft.currency.id) ||
      amount == null || parseStatementDate(draft.date) == null ||
      draft.date.compareTo(statementDate(DateTime.now())) > 0 ||
      draft.reference.length > 120 || draft.note.length > 1000 ||
      draft.reference.contains('\u0000') || draft.note.contains('\u0000')) _invalid();
  return {'account_id': account, if (company != null) 'company_id': company,
    'request_key': key, 'kind': draft.kind, 'currency_id': draft.currency.id,
    'amount': amount, 'payment_date': draft.date, 'method': draft.method,
    'reference': draft.reference.trim(), 'note': draft.note.trim()};
}

abstract class VoucherNegotiationService {
  Future<VoucherRow> counterVoucher(int account, int? company, VoucherRow row,
      VoucherDraft draft, String reason);
  Future<VoucherHistoryPage> voucherHistory(int account, int? company, int voucher, {int? before});
}

bool canCounterVoucher(VoucherRow row, int? company) =>
    row.state == 'pending' && row.paymentStatus == 'unlinked' &&
    (company == null || row.company == company) &&
    row.proposer != (company == null ? 'customer' : 'merchant');

Map<String, dynamic> voucherCounterPayload(int account, int? company,
    VoucherRow row, VoucherDraft draft, String reason) {
  if (row.account != account || !canCounterVoucher(row, company) ||
      draft.kind != row.kind || reason.trim().isEmpty || reason.length > 1000 ||
      reason.contains('\u0000')) _invalid();
  final validated = voucherSubmitPayload(account, company, 'counter_validation', draft);
  return {'voucher_id': row.id, 'revision': row.revision, 'action': 'counter',
    if (company != null) 'company_id': company, 'reason': reason.trim(),
    'proposal': {for (final field in ['currency_id','amount','payment_date','method','reference','note'])
      field: validated[field]}};
}

class VoucherHistoryEvent {
  final int id, revision;
  final String side, action, reason, date;
  final VoucherRow snapshot;
  const VoucherHistoryEvent(this.id, this.revision, this.side, this.action,
    this.reason, this.date, this.snapshot);
}

class VoucherHistoryPage {
  final List<VoucherHistoryEvent> rows;
  final int? next;
  const VoucherHistoryPage(this.rows, this.next);
}

VoucherHistoryPage parseVoucherHistory(Object? raw, int account, int? company,
    int voucher, {int? before}) {
  if (raw is! Map || raw['rows'] is! List || (raw['rows'] as List).length > 50) _invalid();
  final rows = <VoucherHistoryEvent>[];
  var last = before;
  for (final item in raw['rows'] as List) {
    if (item is! Map || !_id(item['id']) || !_id(item['revision']) ||
        !['merchant','customer'].contains(item['side']) ||
        !_text(item['action'],80) || !_text(item['reason'],1000) ||
        !_text(item['date'],40)) _invalid();
    final id = item['id'] as int;
    final snapshot = parseVoucher(item['snapshot'], account, company);
    if ((last != null && id >= last) || snapshot.id != voucher ||
        snapshot.revision != item['revision']) _invalid();
    last = id;
    rows.add(VoucherHistoryEvent(id, item['revision'] as int, item['side'] as String,
      item['action'] as String, item['reason'] as String, item['date'] as String, snapshot));
  }
  final next = raw['next_before_id'];
  if (next != null && (!_id(next) || rows.isEmpty || next != last)) _invalid();
  return VoucherHistoryPage(List.unmodifiable(rows), next as int?);
}

abstract class VoucherCancellationService {
  Future<VoucherRow> cancelVoucher(int account, int? company, VoucherRow row,
      String action, String reason);
}

List<String> voucherCancellationActions(VoucherRow row, int? company) {
  if ((company != null && row.company != company) ||
      !['confirmed','accepted'].contains(row.state)) return const [];
  if (['none','rejected','withdrawn'].contains(row.cancellationState)) return const ['request'];
  if (row.cancellationState != 'pending') return const [];
  final side = company == null ? 'customer' : 'merchant';
  return row.cancellationSide == side ? const ['withdraw'] : const ['accept','reject'];
}

bool cancellationNeedsReason(String action) => ['request','reject'].contains(action);

String voucherCancellationPath(String action) {
  switch (action) {
    case 'request': return '/vouchers/v1/cancel/request';
    case 'withdraw': return '/vouchers/v1/cancel/withdraw';
    case 'accept':
    case 'reject': return '/vouchers/v1/cancel/decide';
    default: _invalid();
  }
}

Map<String,dynamic> voucherCancellationPayload(int account, int? company,
    VoucherRow row, String action, String reason) {
  if (!_id(account) || row.account != account ||
      !voucherCancellationActions(row, company).contains(action) ||
      reason.length > 1000 || reason.contains('\u0000') ||
      (cancellationNeedsReason(action) && reason.trim().isEmpty)) _invalid();
  return {'voucher_id':row.id,'revision':row.revision,
    if (company != null) 'company_id':company,
    if (action != 'withdraw') 'reason':reason.trim(),
    if (action == 'accept' || action == 'reject') 'accept':action == 'accept'};
}

bool validCancellationResult(VoucherRow original, VoucherRow result, String action) {
  if (result.id != original.id || result.account != original.account ||
      result.company != original.company || result.revision != original.revision + 1) return false;
  switch (action) {
    case 'request': return result.state == original.state && result.cancellationState == 'pending';
    case 'reject': return result.state == original.state && result.cancellationState == 'rejected';
    case 'withdraw': return result.state == original.state && result.cancellationState == 'withdrawn';
    case 'accept':
      return (result.state == original.state && result.cancellationState == 'agreed') ||
        (original.state == 'confirmed' && result.state == 'cancelled' &&
          result.cancellationState == 'resolved' && result.paymentStatus == 'unlinked');
    default: return false;
  }
}

abstract class VoucherReplacementService {
  Future<VoucherRow> replaceVoucher(int account,int? company,VoucherRow original,
      String key,VoucherDraft draft);
}

bool canReplaceVoucher(VoucherRow row,int? company) =>
    (company == null || company == row.company) &&
    row.state == 'cancelled' && row.cancellationState == 'resolved' &&
    row.replacementId == null &&
    ['unlinked','cancelled','reversed'].contains(row.paymentStatus);

Map<String,dynamic> voucherReplacementPayload(int account,int? company,
    VoucherRow row,String key,VoucherDraft draft) {
  if (row.account != account || !canReplaceVoucher(row,company) ||
      draft.kind != row.kind) _invalid();
  final payload = voucherSubmitPayload(account,company,key,draft);
  payload.remove('account_id');
  payload.remove('kind');
  return {'voucher_id':row.id,'revision':row.revision,...payload};
}

VoucherRow parseReplacementResult(Object? raw,int account,int? company,
    VoucherRow original,VoucherDraft draft) {
  final row = parseVoucher(raw,account,company);
  if (row.id == original.id || row.company != original.company ||
      row.replacesId != original.id || row.kind != original.kind ||
      row.origin != (company == null ? 'customer' : 'merchant') ||
      row.revision < 2) _invalid();
  // A retry may return a replacement which has already progressed.
  // Verify lineage; do not claim that its present proposal is unchanged.
  if (row.revision == 2 && (row.state != 'pending' ||
      row.paymentStatus != 'unlinked' || row.currency != draft.currency.code ||
      row.amount != num.tryParse(draft.amount) || row.date != draft.date ||
      row.method != draft.method || row.reference != draft.reference.trim() ||
      row.note != draft.note.trim())) _invalid();
  return row;
}
