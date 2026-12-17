import 'statement_service.dart' show parseStatementDate;

abstract class ReceivablesDashboardService {
  Future<ReceivablesPage> receivablesDashboard(int company, String query, String? state, {int? before});
}

const receivableStates = {'active': 'نشط', 'suspended': 'موقوف', 'closed': 'مغلق'};
const _balanceKeys = ['gross_receivable', 'unapplied_credit', 'net_receivable', 'overdue_receivable'];
const _totalKeys = [..._balanceKeys, 'customer_debt', 'customer_credit'];
const _overviewKeys = [..._balanceKeys, 'merchant_debt', 'merchant_credit'];
Never _invalid() => throw const FormatException('Invalid native receivables dashboard');
bool _id(Object? v) => v is int && v > 0 && v <= 2147483647;
bool _text(Object? v, int max) => v is String && v.trim().isNotEmpty && v.length <= max;
bool _amount(Object? v, {bool signed = false}) => v is num && v.isFinite && (signed || v >= 0);

Map<String,dynamic> receivablesPayload(int company, String query, String? state, {int? before}) {
  if (!_id(company) || query.length > 100 || query.contains('\u0000') ||
      (state != null && !receivableStates.containsKey(state)) || (before != null && !_id(before))) _invalid();
  return {'company_id': company, 'query': query.trim(), if (state != null) 'state': state,
    if (before != null) 'before_id': before};
}
class ReceivablesRow {
  final int id;
  final String name, state;
  final bool available;
  final num? net, overdue;
  const ReceivablesRow(this.id, this.name, this.state, this.available, this.net, this.overdue);
}
class ReceivablesPage {
  final String currency, date;
  final Map<String,num> totals;
  final List<ReceivablesRow> rows;
  final int? next;
  final bool complete;
  const ReceivablesPage(this.currency, this.date, this.totals, this.rows, this.next, this.complete);
}
ReceivablesPage parseReceivablesDashboard(Object? raw, int company, String? state, {int? before}) {
  if (raw is! Map || raw['company_id'] != company || !_text(raw['currency'],16) ||
      raw['date'] is! String || parseStatementDate(raw['date'] as String) == null ||
      raw['covers_all_company_receivables'] != false || raw['complete_filtered_result'] is! bool ||
      raw['rows'] is! List || (raw['rows'] as List).length > 25 || raw['page_totals'] is! Map) _invalid();
  final totals = raw['page_totals'] as Map;
  if (_totalKeys.any((k) => !_amount(totals[k], signed: k == 'net_receivable'))) _invalid();
  final rows = <ReceivablesRow>[];
  var last = before;
  for (final row in raw['rows'] as List) {
    if (row is! Map || !_id(row['account_id']) || (last != null && (row['account_id'] as int) >= last) ||
        !_text(row['customer'],250) || !receivableStates.containsKey(row['state']) ||
        (state != null && state != row['state']) || row['available'] is! bool) _invalid();
    final available = row['available'] as bool;
    _validateBalance(row, available);
    last = row['account_id'] as int;
    rows.add(ReceivablesRow(last, row['customer'] as String, row['state'] as String,
      available, available ? row['net_receivable'] as num : null, available ? row['overdue_receivable'] as num : null));
  }
  final next = raw['next_before_id'];
  final complete = raw['complete_filtered_result'] as bool;
  if (next != null && (!_id(next) || rows.length != 25 || next != last)) _invalid();
  if (complete != (before == null && next == null && rows.every((r) => r.available))) _invalid();
  return ReceivablesPage(raw['currency'] as String, raw['date'] as String,
    Map.unmodifiable({for (final k in _totalKeys) k: totals[k] as num}), List.unmodifiable(rows), next as int?, complete);
}

void _validateBalance(Map row, bool available) {
  if (available && (_balanceKeys.any((k) => !_amount(row[k], signed: k == 'net_receivable')) ||
      row['includes_legacy'] is! bool)) _invalid();
  if (!available && _balanceKeys.any(row.containsKey)) _invalid();
}

abstract class CustomerOverviewService {
  Future<CustomerOverviewPage> customerOverview({int? before});
}
Map<String,dynamic> customerOverviewPayload({int? before}) {
  if (before != null && !_id(before)) _invalid();
  return {if (before != null) 'before_id': before};
}
class CustomerOverviewRow {
  final int account, currencyId;
  final String merchant, currency, state;
  final bool available;
  final num? net, overdue;
  const CustomerOverviewRow(this.account, this.currencyId, this.merchant, this.currency,
    this.state, this.available, this.net, this.overdue);
}
class CustomerCurrencyTotals {
  final int id;
  final String currency;
  final Map<String,num> totals;
  const CustomerCurrencyTotals(this.id, this.currency, this.totals);
}
class CustomerOverviewPage {
  final String date;
  final List<CustomerOverviewRow> rows;
  final List<CustomerCurrencyTotals> currencies;
  final int? next;
  final bool complete;
  const CustomerOverviewPage(this.date, this.rows, this.currencies, this.next, this.complete);
}
CustomerOverviewPage parseCustomerOverview(Object? raw, {int? before}) {
  if (raw is! Map || raw['date'] is! String || parseStatementDate(raw['date'] as String) == null ||
      raw['rows'] is! List || (raw['rows'] as List).length > 25 ||
      raw['page_totals'] is! List || (raw['page_totals'] as List).length > 25 ||
      raw['complete'] is! bool) _invalid();
  final rows = <CustomerOverviewRow>[], currencyNames = <int,String>{};
  final availableCurrencies = <int>{};
  int? last = before;
  for (final row in raw['rows'] as List) {
    if (row is! Map || !_id(row['account_id']) || !_id(row['company_id']) ||
        !_id(row['currency_id']) || !_text(row['currency'],16) || !_text(row['merchant'],250) ||
        !receivableStates.containsKey(row['state']) || row['available'] is! bool ||
        (last != null && (row['account_id'] as int) >= last)) _invalid();
    final id = row['currency_id'] as int, code = row['currency'] as String;
    if (currencyNames.containsKey(id) && currencyNames[id] != code) _invalid();
    currencyNames[id] = code;
    final available = row['available'] as bool;
    _validateBalance(row, available);
    if (available) availableCurrencies.add(id);
    last = row['account_id'] as int;
    rows.add(CustomerOverviewRow(last,id,row['merchant'] as String,code,row['state'] as String,
      available,available ? row['net_receivable'] as num : null,
      available ? row['overdue_receivable'] as num : null));
  }
  final groups = <CustomerCurrencyTotals>[], seen = <int>{};
  for (final group in raw['page_totals'] as List) {
    if (group is! Map || !_id(group['currency_id']) ||
        !availableCurrencies.contains(group['currency_id']) ||
        group['currency'] != currencyNames[group['currency_id']] ||
        _overviewKeys.any((k) => !_amount(group[k], signed: k == 'net_receivable'))) _invalid();
    final id = group['currency_id'] as int;
    if (!seen.add(id)) _invalid();
    groups.add(CustomerCurrencyTotals(id,group['currency'] as String,
      Map.unmodifiable({for(final k in _overviewKeys) k:group[k] as num})));
  }
  if (seen.length != availableCurrencies.length) _invalid();
  final next = raw['next_before_id'], complete = raw['complete'] as bool;
  if (next != null && (!_id(next) || rows.length != 25 || next != last)) _invalid();
  if (complete != (before == null && next == null && rows.every((row) => row.available))) _invalid();
  return CustomerOverviewPage(raw['date'] as String,List.unmodifiable(rows),
    List.unmodifiable(groups),next as int?,complete);
}
