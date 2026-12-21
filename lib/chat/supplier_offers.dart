import 'package:flutter/material.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';

/// Only the supplier-facing data supplied by the scoped API is displayed.
class SupplierRequest {
  final int id, payerId;
  final String payer, currency;
  final List<Map> lines;
  SupplierRequest._(this.id, this.payerId, this.payer, this.currency, this.lines);
  factory SupplierRequest.read(Map row) {
    final id = row['rfq_id'], payer = row['payer_id'];
    if (id is! int || id <= 0 || payer is! int || payer <= 0) throw const FormatException();
    final lines = records(row['lines']);
    if (lines.isEmpty) throw const FormatException();
    for (final line in lines) {
      final product = line['product_id'], quantity = line['quantity'];
      if (product is! int || product <= 0 || quantity is! num || !quantity.isFinite || quantity <= 0) {
        throw const FormatException();
      }
      _text(line['name']); _text(line['unit']);
    }
    return SupplierRequest._(id, payer, _text(row['payer']), _text(row['currency']), lines);
  }
}
String _text(dynamic value) {
  if (value is! String || value.trim().isEmpty) throw const FormatException();
  return value;
}

class SupplierOffer {
  final int id, revision;
  final String number, currency;
  final num total;
  final bool published, withdrawn, consent;
  SupplierOffer._(this.id, this.revision, this.number, this.currency, this.total,
    this.published, this.withdrawn, this.consent);
  factory SupplierOffer.read(dynamic value, SupplierRequest request, {int? quote}) {
    if (value is! Map || value['rfq_id'] != request.id || value['state'] != 'draft' ||
        value['authorization_available'] != false || value['currency'] != request.currency) {
      throw const FormatException();
    }
    final id = value['id'], revision = value['publication_revision'], total = value['total'];
    final published = value['published'], withdrawn = value['withdrawn'], consent = value['execution_consent_current'];
    if (id is! int || id <= 0 || (quote != null && quote != id) || revision is! int || revision < 0 ||
        total is! num || !total.isFinite || total < 0 || published is! bool || withdrawn is! bool || consent is! bool ||
        (published && (withdrawn || revision == 0)) || (consent && !published)) throw const FormatException();
    return SupplierOffer._(id, revision, _text(value['number']), request.currency, total, published, withdrawn, consent);
  }
}

typedef SupplierCall = Future<dynamic> Function(MobileAction action, Params params);

Widget supplierInbox(OdooDiscuss api, int company) => supplierInboxFor(api.mobile, company);

Widget supplierInboxFor(SupplierCall call, int company) => ToolPage(
  title: 'طلبات التجار الشركاء',
  load: (_, cursor) async {
    final raw = await call(MobileAction.supplierInbox, {'company_id': company, 'after_id': cursor ?? 0});
    if (raw is! Map) throw const FormatException();
    final requests = records(raw['rows']).map(SupplierRequest.read).toList();
    var previous = cursor ?? 0;
    for (final request in requests) {
      if (request.id <= previous || request.payerId == company) throw const FormatException();
      previous = request.id;
    }
    final next = raw['next_after_id'];
    if (next != null && (next is! int || next <= (cursor ?? 0) || next < previous)) throw const FormatException();
    return (requests: requests, next: next as int?);
  },
  content: (state, raw) {
    final requests = raw.requests as List<SupplierRequest>;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('طلبات عروض الأسعار الواردة من المتاجر', style: Theme.of(state.context).textTheme.titleMedium),
      const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(
        'إعداد العرض لا يؤكد البيع ولا يحجز المخزون أو الائتمان. تظهر طلبات التجار التي أتاحها أودو للمورد فقط.')),
      if (requests.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(20),
        child: Text('لا توجد طلبات متاحة في هذه الصفحة.'))),
      for (final request in requests) Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [const Icon(Icons.storefront_outlined), const SizedBox(width: 10),
            Expanded(child: Text(request.payer, style: Theme.of(state.context).textTheme.titleMedium))]),
          Text('طلب رقم ${request.id} · ${request.currency}'),
          const Divider(),
          for (final line in request.lines) _RequestLine(line: line),
          const SizedBox(height: 10),
          FilledButton.icon(icon: const Icon(Icons.receipt_long_outlined), label: const Text('إعداد أو فتح مسودة العرض'),
            onPressed: () async {
              if (!await approve(state.context, 'فتح عرض ${request.payer}؟',
                  'سيُفتح العرض الموجود أو ينشئ أودو مسودة جديدة دون تأكيد البيع.') || !state.mounted) return;
              await state.open(supplierOfferPage(call, company, request));
            }),
        ]))),
      if(raw.next != null) OutlinedButton(onPressed: () => state.reload(cursor: raw.next as int), child: const Text('الصفحة التالية')),
    ]);
  },
);

class _RequestLine extends StatelessWidget {
  final Map line;
  const _RequestLine({required this.line});
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: EdgeInsets.zero,
    title: Text(line['name'] as String), subtitle: Text('${amount(line['quantity'] as num)} ${line['unit']}'));
}

Widget supplierOfferPage(SupplierCall call, int company, SupplierRequest request) {
  final scope = {'company_id': company, 'rfq_id': request.id};
  // prepare is idempotent on this RFQ; opening the screen requires a confirmed action.
  int? quoteId;
  return ToolPage(title: 'عرض المورد', load: (_, cursor) async {
    final offer = SupplierOffer.read(await call(MobileAction.supplierPrepare, scope), request, quote: quoteId);
    quoteId = offer.id;
    return offer;
  }, content: (state, data) {
    final offer = data as SupplierOffer;
    final color = Theme.of(state.context).colorScheme;
    Future<void> change(String action) async {
      final publish = action == 'publish';
      await state.run(publish ? 'نشر العرض غير الملزم؟' : 'سحب العرض المنشور؟',
        publish ? '${offer.number} · ${amount(offer.total)} ${offer.currency}\nتأكد أنك راجعت الأسعار والضرائب وشروط الدفع والصلاحية في أودو. لا يؤكد النشر البيع.' :
          '${offer.number} · سيُسحب العرض دون إلغاء الطلب الأصلي.', () async {
        final result = SupplierOffer.read(await call(MobileAction.supplierAction,
          {'company_id': company, 'quote_id': offer.id, 'action': action}), request, quote: offer.id);
        if (publish ? (!result.published || result.revision <= offer.revision || result.total != offer.total) :
            (result.published || !result.withdrawn)) throw const FormatException();
        return publish ? 'نُشر العرض غير الملزم.' : 'تم سحب العرض.';
      });
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(color: color.primaryContainer, child: Padding(padding: const EdgeInsets.all(18), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(offer.number, style: Theme.of(state.context).textTheme.titleLarge),
          Text(request.payer), const SizedBox(height: 12),
          Text('${amount(offer.total)} ${offer.currency}', style: Theme.of(state.context).textTheme.headlineSmall),
          Text(offer.published ? 'عرض منشور غير ملزم · مراجعة ${offer.revision}' : offer.withdrawn ? 'عرض مسحوب' : 'مسودة غير منشورة'),
          if (offer.consent) const Text('توجد موافقة تنفيذ حالية في أودو. لم يتم التنفيذ هنا.'),
        ]))),
      const SizedBox(height: 10),
      Text('الأصناف المطلوبة', style: Theme.of(state.context).textTheme.titleMedium),
      for (final line in request.lines) _RequestLine(line: line),
      const Card(child: Padding(padding: EdgeInsets.all(14), child: Text(
        'لتعديل السعر أو الضرائب أو صلاحية العرض أو شروط الدفع، افتح مسودة العرض بالرقم أعلاه في تطبيق المبيعات في أودو، ثم حدّث هذه الشاشة. هذه الشاشة لا تنفذ البيع أو الشراء.'))),
      if (offer.published) OutlinedButton.icon(onPressed: () => change('withdraw'), icon: const Icon(Icons.undo), label: const Text('سحب العرض'))
      else FilledButton.icon(onPressed: offer.total > 0 ? () => change('publish') : null,
        icon: const Icon(Icons.send_outlined), label: const Text('نشر العرض بعد مراجعة أودو')),
    ]);
  });
}
