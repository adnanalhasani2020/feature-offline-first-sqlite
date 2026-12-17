/// Read-only native receivable statement contract.
abstract class StatementService {
  Future<StatementPage> statement(int account, String start, String end,
      {StatementCursor? after});
}

String statementDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime? parseStatementDate(String value) {
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(value)) return null;
  final date = DateTime.tryParse('${value}T00:00:00Z');
  return date != null && date.year >= 1 && statementDate(date) == value ? date : null;
}

bool validStatementPeriod(String start, String end) {
  final a = parseStatementDate(start), b = parseStatementDate(end);
  return a != null && b != null && !b.isBefore(a) && b.difference(a).inDays <= 366;
}

class StatementCursor {
  final String date;
  final int id;
  const StatementCursor(this.date, this.id);
}

class StatementPage {
  final int company;
  final String currency;
  final num opening, debit, credit, closing, current;
  final bool includesLegacy;
  final List<List<String>> rows;
  final StatementCursor? next;
  const StatementPage({required this.company, required this.currency,
    required this.opening, required this.debit, required this.credit,
    required this.closing, required this.current, required this.includesLegacy,
    required this.rows, required this.next});
}

StatementPage parseStatement(Object? raw, String start, String end, {StatementCursor? after}) {
  Never invalid() => throw const FormatException('Invalid statement response');
  bool text(Object? v) => v is String && v.isNotEmpty && v.length <= 200;
  bool amount(Object? v) => v is num && v.isFinite;
  if (!validStatementPeriod(start, end) || raw is! Map ||
      raw['start_date'] != start || raw['end_date'] != end ||
      raw['company_id'] is! int || (raw['company_id'] as int) <= 0 ||
      !text(raw['currency']) || raw['includes_legacy'] is! bool ||
      ['opening','debit','credit','closing','current_net_receivable'].any((k) => !amount(raw[k])) ||
      raw['rows'] is! List || (raw['rows'] as List).length > 100) invalid();
  final data = raw as Map;
  var last = after;
  final rows = <List<String>>[];
  for (final row in data['rows'] as List) {
    if (row is! Map || row['id'] is! int || (row['id'] as int) <= 0 ||
        row['date'] is! String || parseStatementDate(row['date'] as String) == null ||
        !text(row['document']) ||
        !['platform','legacy'].contains(row['source']) ||
        ['debit','credit','balance','current_residual'].any((k) => !amount(row[k]))) invalid();
    final item = row as Map;
    final date = item['date'] as String, id = item['id'] as int;
    if (date.compareTo(start) < 0 || date.compareTo(end) > 0 ||
        (last != null && (date.compareTo(last.date) < 0 ||
            (date == last.date && id <= last.id)))) invalid();
    last = StatementCursor(date, id);
    rows.add(List<String>.unmodifiable([date, item['document'] as String,
      '${item['debit']}', '${item['credit']}', '${item['balance']}',
      item['source'] == 'legacy' ? 'سابق' : 'المنصة']));
  }
  final cursor = data['next_cursor'];
  if (cursor != null && (cursor is! Map || rows.isEmpty || last == null ||
      cursor['after_date'] != last.date || cursor['after_id'] != last.id)) invalid();
  return StatementPage(company: data['company_id'] as int,
    currency: data['currency'] as String, opening: data['opening'] as num,
    debit: data['debit'] as num, credit: data['credit'] as num,
    closing: data['closing'] as num, current: data['current_net_receivable'] as num,
    includesLegacy: data['includes_legacy'] as bool,
    rows: List<List<String>>.unmodifiable(rows), next: cursor == null ? null : last);
}
