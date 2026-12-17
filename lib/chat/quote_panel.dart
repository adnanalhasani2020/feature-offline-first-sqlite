import 'dart:async';
import 'package:flutter/material.dart';
import 'odoo_discuss.dart';
import 'dynamic_chat_card.dart';

class QuotePanel extends StatefulWidget {
  final QuoteService service;
  final int account;
  final int? company;
  final VoidCallback close;
  final ValueChanged<String> draft;
  final Duration? refreshInterval;
  const QuotePanel({super.key, required this.service, required this.account,
    required this.company, required this.close, required this.draft, this.refreshInterval});

  @override
  State<QuotePanel> createState() => _QuotePanelState();
}

class _QuotePanelState extends State<QuotePanel> {
  List<Map> rows = [];
  int? next, selected;
  String? pending, notice;
  bool busy = false, olderPage = false;
  Timer? timer;
  static const labels = {'accept': 'قبول العرض', 'withdraw': 'سحب الطلب', 'reject': 'رفض الطلب'};
  static const stages = {'requested': 'طلب جديد', 'offered': 'عرض سعر',
    'accepted': 'وافق العميل', 'confirmed': 'مؤكد', 'withdrawn': 'مسحوب', 'rejected': 'مرفوض'};

  @override
  void initState() {
    super.initState();
    refresh();
    final interval = widget.refreshInterval;
    if (interval != null) {
      timer = Timer.periodic(interval, (_) {
        if (mounted && !busy && pending == null && !olderPage &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
            ModalRoute.of(context)?.isCurrent == true) {
          refresh(automatic: true);
        }
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh({int? before, String? message, bool automatic = false}) async {
    if (automatic && (busy || pending != null || olderPage)) return;
    final previous = {for (final row in rows) row['id']: row};
    if (!automatic) olderPage = before != null;
    setState(() {
      busy = true;
      pending = null;
      selected = null;
      if (!automatic) notice = message;
      if (before == null && !automatic) rows = [];
      next = null;
    });
    try {
      final data = await widget.service.quotes(widget.account, widget.company, before);
      final page = List<Map>.from(data['rows'] as List);
      for (final row in page) {
        if (row['id'] is! int || (row['id'] as int) <= 0 || row['lines'] is! List ||
            !(row['lines'] as List).every((line) => line is Map)) {
          throw const FormatException();
        }
      }
      final cursor = data['next_before_id'];
      if (mounted) setState(() {
        if (automatic) {
          final changed = page.any((row) {
            final old = previous[row['id']];
            if (old == null) return row['stage'] == 'offered' || row['stage'] == 'requested';
            return ['state', 'stage', 'offer_current', 'offer_digest'].any((key) => old[key] != row[key]);
          });
          rows = page;
          if (changed) notice = 'توجد تحديثات جديدة على الطلبات.';
          else if (notice?.contains('تعذر تحميل العروض') == true) notice = null;
        } else {
          rows = [...rows, ...page.where((row) => !rows.any((old) => old['id'] == row['id']))];
        }
        if (cursor is int && cursor > 0 && (before == null || cursor < before)) next = cursor;
      });
    } catch (_) {
      if (mounted) setState(() {
        rows = [];
        notice = '${message ?? ""} تعذر تحميل العروض. تحقق من الاتصال وتفعيل إضافة الطلبات.';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> decide(Map row) async {
    if (busy || selected != row['id'] || pending == null) return;
    final action = pending!;
    setState(() { busy = true; pending = null; notice = null; });
    try {
      await widget.service.decideQuote(widget.account, widget.company, row['id'] as int,
          action, action == 'accept' ? row['offer_digest'] as String : null);
    } catch (_) {
      if (mounted) await refresh(message: 'لم يتأكد الإجراء. راجع حالة الطلب قبل إعادة المحاولة.');
      return;
    }
    if (mounted) await refresh(message: 'تم تسجيل الإجراء في أودو.');
  }

  Widget card(Map row) {
    final customer = widget.company == null;
    final open = ['draft', 'sent'].contains(row['state']);
    final current = row['offer_current'] == true;
    final lines = (row['lines'] as List).cast<Map>();
    final address = row['delivery_address'];
    final delivery = row['fulfillment'] == 'delivery';
    final payment = const {'credit': 'آجل', 'cash': 'نقدي', 'bank': 'تحويل بنكي'}[row['payment_method']];
    final digest = row['offer_digest'];
    final canAccept = customer && open && current && row['stage'] == 'offered' &&
        digest is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) &&
        lines.isNotEmpty && lines.length <= 50 && payment != null &&
        row['total'] is num && row['currency'] is String &&
        (delivery ? address is Map : row['fulfillment'] == 'pickup');
    final status = row['state'] == 'cancel' ? 'ملغى' : row['state'] == 'sale'
        ? 'مؤكد' : stages[row['stage']] ?? 'غير محدد';
    return Card(child: Padding(padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${row["number"]} · $status', style: Theme.of(context).textTheme.titleMedium),
        for (final line in lines) ...[
          Text('${line["name"]} · ${line["quantity"]} ${line["unit"]} × ${line["price_unit"]}'),
          Text('إجمالي الصنف ${line["total"]} ${row["currency"]}'),
          if (open && customer && !busy && pending == null)
            Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
              onPressed: () => widget.draft('أرجو تعديل كمية ${line["name"]} في العرض ${row["number"]} من ${line["quantity"]} ${line["unit"]} إلى '),
              child: const Text('طلب تعديل الكمية برسالة'))),
        ],
        const Divider(),
        DynamicChatCard(document: {
          'version': 1,
          'root': {'type': 'metric', 'label': 'إجمالي عرض السعر من أودو',
            'value': '${row["total"]} ${row["currency"]}'},
        }),
        Text('الدفع ${payment ?? "غير محدد"} · ${delivery ? "توصيل" : "استلام من المتجر"}'),
        if (row['payment_term'] is String) Text(row['payment_term'] as String),
        if (delivery && address is Map)
          Text([for (final key in ['street', 'street2', 'city', 'region', 'postal_code', 'country'])
            if (address[key] is String && address[key] != '') address[key]].join('، ')),
        if (row['payment_request_only'] == true) const Text('استفسار فقط. لم يتم تحصيل أي مبلغ.'),
        if (open && !current && ['offered', 'accepted'].contains(row['stage']))
          const Text('العرض غير سارٍ. اطلب من التاجر إعادة نشره.'),
        if (open && !busy && pending == null)
          Wrap(spacing: 8, children: [
            for (final action in [if (canAccept) 'accept', customer ? 'withdraw' : 'reject'])
              OutlinedButton(onPressed: () => setState(() {
                selected = row['id'] as int;
                pending = action;
              }), child: Text(labels[action]!)),
          ]),
        if (selected == row['id'] && pending != null) ...[
          Text(pending == 'accept' ? 'ستوافق على هذه النسخة من العرض. تأكيد البيع بيد التاجر.'
              : 'سيُلغى هذا الطلب في أودو. هل تريد المتابعة؟'),
          Wrap(children: [
            FilledButton(onPressed: () => decide(row), child: Text('تأكيد ${labels[pending]}')),
            TextButton(onPressed: () => setState(() => pending = null), child: const Text('تراجع')),
          ]),
        ],
      ])));
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Row(children: [
      Expanded(child: TextButton.icon(onPressed: widget.close,
        icon: const Icon(Icons.chat_outlined), label: const Text('العودة للمحادثة'))),
      IconButton(onPressed: busy || pending != null ? null : () => refresh(), tooltip: 'تحديث العروض',
        icon: const Icon(Icons.refresh)),
    ]),
    if (busy) const LinearProgressIndicator(),
    Expanded(child: ListView(children: [
      if (notice != null) Text(notice!),
      if (!busy && rows.isEmpty && notice == null) const Text('لا توجد طلبات لهذا الحساب.'),
      for (final row in rows) card(row),
      if (!busy && next != null && pending == null)
        TextButton(onPressed: () => refresh(before: next), child: const Text('طلبات أقدم')),
    ])),
  ]);
}
