import 'statement_service.dart';

abstract class FinancialDocumentService {
  Future<FinancialDocumentPage> financialDocuments(int account,
      {required bool payments, int? before});
  Future<NativeInvoice> financialInvoice(int account, int invoice, {int after = 0});
}

class FinancialDocumentPage {
  final List<FinancialDocument> rows;
  final int? next;
  const FinancialDocumentPage(this.rows, this.next);
}

class FinancialDocument {
  final int id;
  final String number, date, currency, kind, state, source;
  final num total;
  final num? remaining;
  const FinancialDocument(this.id, this.number, this.date, this.currency,
      this.kind, this.state, this.source, this.total, this.remaining);
}

class NativeInvoice {
  final FinancialDocument document;
  final num untaxed, tax;
  final List<List<String>> lines;
  final int? next;
  const NativeInvoice(this.document, this.untaxed, this.tax, this.lines, this.next);
}

Never _invalid() => throw const FormatException('Invalid financial document');
bool _text(Object? v) => v is String && v.isNotEmpty && v.length <= 200;
bool _amount(Object? v) => v is num && v.isFinite;
bool _id(Object? v) => v is int && v > 0 && v <= 2147483647;

FinancialDocument _document(Object? raw, bool payments) {
  if (raw is! Map || !_id(raw['id']) || !_text(raw['number']) ||
      !_text(raw['currency']) || raw['date'] is! String ||
      parseStatementDate(raw['date'] as String) == null ||
      !['platform', 'legacy'].contains(raw['source'])) _invalid();
  final kind = raw[payments ? 'direction' : 'type'];
  final state = raw[payments ? 'state' : 'payment_state'];
  final total = raw[payments ? 'amount' : 'total'];
  if (!(payments ? ['inbound','outbound'] : ['out_invoice','out_refund','out_receipt']).contains(kind) ||
      !_text(state) || !_amount(total) ||
      (payments && !['paid','reconciled'].contains(state)) ||
      (!payments && !_amount(raw['remaining']))) _invalid();
  return FinancialDocument(raw['id'] as int, raw['number'] as String,
    raw['date'] as String, raw['currency'] as String, kind as String, state as String,
    raw['source'] as String, total as num, payments ? null : raw['remaining'] as num);
}

FinancialDocumentPage parseFinancialDocuments(Object? raw, {required bool payments, int? before}) {
  if (raw is! Map || raw['rows'] is! List || (raw['rows'] as List).length > 50) _invalid();
  final rows = <FinancialDocument>[];
  var last = before;
  for (final row in raw['rows'] as List) {
    final document = _document(row, payments);
    if (last != null && document.id >= last) _invalid();
    rows.add(document); last = document.id;
  }
  final next = raw['next_before_id'];
  // The backend cursor follows inspected rows, including excluded documents.
  if (next != null && (!_id(next) ||
      (last != null && (next as int) > last) ||
      (before != null && (next as int) >= before))) _invalid();
  return FinancialDocumentPage(List.unmodifiable(rows), next as int?);
}

NativeInvoice parseNativeInvoice(Object? raw, int invoice, {int after = 0}) {
  final doc = _document(raw, false);
  if (raw is! Map || doc.id != invoice || !_amount(raw['untaxed']) ||
      !_amount(raw['tax']) || raw['lines'] is! List ||
      (raw['lines'] as List).length > 100) _invalid();
  var last = after;
  final lines = <List<String>>[];
  for (final line in raw['lines'] as List) {
    if (line is! Map || !_id(line['id']) || (line['id'] as int) <= last ||
        line['description'] is! String || (line['description'] as String).length > 200 ||
        ['quantity','unit_price','discount','subtotal','total'].any((k) => !_amount(line[k]))) _invalid();
    last = line['id'] as int;
    lines.add(List.unmodifiable([line['description'] as String, '${line['quantity']}',
      '${line['unit_price']}', '${line['discount']}', '${line['subtotal']}', '${line['total']}']));
  }
  final next = raw['next_after_line_id'];
  if (next != null && (!_id(next) || lines.isEmpty || next != last)) _invalid();
  return NativeInvoice(doc, raw['untaxed'] as num, raw['tax'] as num,
    List.unmodifiable(lines), next as int?);
}
