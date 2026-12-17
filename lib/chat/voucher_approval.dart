import 'voucher_service.dart';

abstract class VoucherApprovalService {
  Future<VoucherApprovalOptions> voucherApprovalOptions(int account, int company, VoucherRow row);
  Future<VoucherRow> approveVoucher(int account, int company, VoucherRow row,
      VoucherApprovalOptions options, VoucherApprovalChoice choice, {required bool confirmed});
}

class VoucherApprovalChoice {
  final int id;
  final bool existing;
  final String label;
  const VoucherApprovalChoice(this.id, this.existing, this.label);
}

class VoucherPaymentCandidate {
  final int id;
  final String name, state;
  final bool alreadyLinked, matches;
  const VoucherPaymentCandidate(this.id, this.name, this.state, this.alreadyLinked, this.matches);
}

class VoucherApprovalOptions {
  final int revision;
  final bool postingEnabled, truncated;
  final List<VoucherApprovalChoice> methods;
  final List<VoucherPaymentCandidate> candidates;
  const VoucherApprovalOptions(this.revision, this.postingEnabled, this.truncated,
    this.methods, this.candidates);

  List<VoucherApprovalChoice> get choices => [
    if (postingEnabled && !truncated && candidates.isEmpty) ...methods,
    for (final candidate in candidates)
      if (candidate.matches && !candidate.alreadyLinked &&
          ['paid','reconciled'].contains(candidate.state))
        VoucherApprovalChoice(candidate.id, true, candidate.name.isEmpty ?
          'دفعة #${candidate.id}' : candidate.name),
  ];
}

Never _invalid() => throw const FormatException('Invalid voucher approval');
bool _id(Object? value) => value is int && value > 0 && value <= 2147483647;
bool _label(Object? value) => value is String && value.length <= 250;

bool canReviewVoucherApproval(VoucherRow row, int? company) =>
    company != null && company == row.company && row.paymentStatus == 'unlinked' &&
    ['none','rejected','withdrawn'].contains(row.cancellationState) &&
    (row.state == 'confirmed' || (row.state == 'pending' && row.proposer == 'customer'));

void checkApprovalScope(int account, int company, VoucherRow row) {
  if (!_id(account) || !_id(company) || row.account != account ||
      !canReviewVoucherApproval(row, company)) _invalid();
}

VoucherApprovalOptions parseVoucherApprovalOptions(Object? raw, VoucherRow row) {
  if (raw is! Map || raw['posting'] is! Map || raw['candidates'] is! Map) _invalid();
  final posting = raw['posting'] as Map, candidates = raw['candidates'] as Map;
  if (posting['revision'] != row.revision || posting['posting_enabled'] is! bool ||
      candidates['truncated'] is! bool || posting['rows'] is! List ||
      (posting['rows'] as List).length > 1000 || candidates['rows'] is! List ||
      (candidates['rows'] as List).length > 100) _invalid();
  final methods = <VoucherApprovalChoice>[], payments = <VoucherPaymentCandidate>[];
  final methodIds = <int>{}, paymentIds = <int>{};
  for (final item in posting['rows'] as List) {
    if (item is! Map || !_id(item['journal_id']) || !_id(item['method_line_id']) ||
        !_label(item['journal']) || !_label(item['method']) ||
        !methodIds.add(item['method_line_id'] as int)) _invalid();
    methods.add(VoucherApprovalChoice(item['method_line_id'] as int, false,
      '${item['journal']} — ${item['method']}'));
  }
  for (final item in candidates['rows'] as List) {
    if (item is! Map || !_id(item['id']) || !_label(item['name']) ||
        !_label(item['state']) || item['already_linked'] is! bool ||
        item['matches'] is! bool || !paymentIds.add(item['id'] as int)) _invalid();
    payments.add(VoucherPaymentCandidate(item['id'] as int, item['name'] as String,
      item['state'] as String, item['already_linked'] as bool, item['matches'] as bool));
  }
  return VoucherApprovalOptions(row.revision, posting['posting_enabled'] as bool,
    candidates['truncated'] as bool, List.unmodifiable(methods), List.unmodifiable(payments));
}

Map<String,dynamic> voucherApprovalPayload(int account, int company, VoucherRow row,
    VoucherApprovalOptions options, VoucherApprovalChoice choice, {required bool confirmed}) {
  checkApprovalScope(account, company, row);
  if (!confirmed || options.revision != row.revision ||
      !options.choices.any((c) => c.id == choice.id && c.existing == choice.existing)) _invalid();
  return {'voucher_id':row.id,'revision':row.revision,'company_id':company,
    'confirmed':true, if (choice.existing) 'payment_id':choice.id
    else 'method_line_id':choice.id};
}

bool validVoucherApproval(VoucherRow before, VoucherRow after) =>
    before.id == after.id && before.account == after.account && before.company == after.company &&
    after.revision == before.revision + (before.state == 'pending' ? 2 : 1) &&
    after.state == 'accepted' && after.paymentStatus == 'linked' &&
    after.nativePayment != null && after.nativePayment!.isNotEmpty &&
    before.amount == after.amount && before.currency == after.currency &&
    before.kind == after.kind && before.date == after.date &&
    before.method == after.method && before.reference == after.reference;
