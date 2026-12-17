import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_service.dart';

class VoucherHistoryPanel extends StatefulWidget {
  final VoucherNegotiationService service;
  final int account, voucher;
  final int? company;
  final VoidCallback close;
  const VoucherHistoryPanel({super.key, required this.service, required this.account,
    required this.voucher, required this.company, required this.close});

  @override
  State<VoucherHistoryPanel> createState() => _VoucherHistoryPanelState();
}

class _VoucherHistoryPanelState extends State<VoucherHistoryPanel> {
  VoucherHistoryPage? page;
  bool busy = false;
  String? error;
  int generation = 0;
  static const labels = {'submit':'إنشاء الطلب','counter':'مقترح تعديل',
    'accept':'موافقة العميل','reject':'رفض','withdraw':'سحب',
    'attach_proof':'إضافة إثبات', 'replace_cancelled':'إنشاء بديل عن سند ملغى',
    'replacement_created':'إنشاء سند بديل لهذا السند', 'link_reversal':'ربط قيد عكسي',
    'create_reversal':'إنشاء قيد عكسي', 'cancel_request':'طلب إلغاء',
    'cancel_accept':'موافقة على الإلغاء', 'cancel_reject':'رفض الإلغاء',
    'cancel_withdraw':'سحب طلب الإلغاء','cancel_resolve':'تسوية الإلغاء المحاسبي'};

  @override
  void initState() {super.initState(); load();}

  Future<void> load({int? before}) async {
    if (busy) return;
    final token = ++generation;
    setState(() {busy = true; page = null; error = null;});
    try {
      final result = await widget.service.voucherHistory(widget.account, widget.company,
        widget.voucher, before: before);
      if (mounted && token == generation) setState(() => page = result);
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'تعذر تحميل سجل السند.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {generation++; super.dispose();}

  @override
  Widget build(BuildContext context) => Column(children: [
    Row(children: [
      Expanded(child: TextButton(onPressed: widget.close, child: const Text('العودة إلى السندات'))),
      IconButton(onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh),
        tooltip: 'تحديث السجل'),
    ]),
    if (busy) const LinearProgressIndicator(),
    Expanded(child: ListView(padding: const EdgeInsets.all(8), children: [
      Text('سجل تعديلات السند #${widget.voucher}'),
      const Text('نسخ تاريخية للطلب، وليست رصيداً أو دليلاً على دفع فعلي.'),
      if (error != null) Text(error!),
      if (page?.rows.isEmpty == true) const Text('لا توجد أحداث.'),
      for (final event in page?.rows ?? const <VoucherHistoryEvent>[])
        Card(child: Padding(padding: const EdgeInsets.all(8), child: MatjariTextCard(
          key: ValueKey('history:${event.id}'), lines: [
            'النسخة: ${event.revision}',
            labels[event.action] ?? event.action,
            event.side == 'merchant' ? 'التاجر' : 'العميل',
            event.date,
            '${event.snapshot.amount} ${event.snapshot.currency}',
            'تاريخ الدفع: ${event.snapshot.date}',
            'الطريقة: ${const {'cash':'نقدي','bank':'تحويل بنكي','other':'أخرى'}[event.snapshot.method]}',
            if (event.reason.isNotEmpty) 'السبب: ${event.reason}',
            if (event.snapshot.reference.isNotEmpty) 'المرجع: ${event.snapshot.reference}',
            if (event.snapshot.note.isNotEmpty) 'ملاحظة: ${event.snapshot.note}',
          ],
        ))),
      if (page?.next != null)
        TextButton(onPressed: busy ? null : () => load(before: page!.next),
          child: const Text('أحداث أقدم')),
    ])),
  ]);
}
