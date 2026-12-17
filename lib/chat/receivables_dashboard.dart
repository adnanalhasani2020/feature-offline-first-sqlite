import 'statement_service.dart' show parseStatementDate;

abstract class ReceivablesDashboardService {
  Future<ReceivablesPage> receivablesDashboard(int company, String query, String? state, {int? before});
}

const receivableStates = {'active': 'نشط', 'suspended': 'موقوف', 'closed': 'مغلق'};
const _totalKeys = ['gross_receivable', 'unapplied_credit', 'net_receivable',
  'overdue_receivable', 'customer_debt', 'customer_credit'];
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
    if (available && (['gross_receivable','unapplied_credit','overdue_receivable'].any((k) => !_amount(row[k])) ||
        !_amount(row['net_receivable'], signed: true) || row['includes_legacy'] is! bool)) _invalid();
    if (!available && ['gross_receivable','unapplied_credit','overdue_receivable','net_receivable'].any(row.containsKey)) _invalid();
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
