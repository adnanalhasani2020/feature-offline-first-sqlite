import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_service.dart';

class VoucherPanel extends StatefulWidget {
  final VoucherService service;
  final int account;
  final int? company;
  final VoidCallback close;
  const VoucherPanel({super.key, required this.service, required this.account,
    required this.company, required this.close});
  @override
  State<VoucherPanel> createState() => _VoucherPanelState();
}

class _VoucherPanelState extends State<VoucherPanel> {
  VoucherPage? page;
  bool busy = false;
  int generation = 0;
  String? notice;
  static const states = {'pending':'بانتظار المراجعة', 'confirmed':'بانتظار المحاسب',
    'accepted':'معتمد ومسجل', 'rejected':'مرفوض', 'withdrawn':'مسحوب', 'cancelled':'ملغى'};
  static const payments = {'unlinked':'غير مرتبط بدفعة محاسبية', 'linked':'مرتبط بدفعة أصلية',
    'cancelled':'الدفعة ملغاة', 'reversed':'الدفعة معكوسة', 'needs_review':'يحتاج مراجعة محاسبية'};
  static const methods = {'cash':'نقدي','bank':'تحويل بنكي','other':'أخرى'};
  static const actions = {'accept':'الموافقة على الطلب', 'reject':'رفض الطلب', 'withdraw':'سحب الطلب'};

  @override
  void initState() {super.initState(); load();}

  Future<void> load({int? before, String? message}) async {
    if (busy) return;
    final token = ++generation;
    setState(() {busy = true; page = null; notice = message;});
    try {
      final result = await widget.service.vouchers(widget.account, widget.company, before: before);
      if (mounted && token == generation) setState(() => page = result);
    } catch (_) {
      if (mounted && token == generation) setState(() => notice =
        'تعذر تحميل السندات. تحقق من الصلاحيات وتفعيل إضافة السندات في أودو.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> decide(VoucherRow row, String action) async {
    if (busy || !row.actions(widget.company).contains(action) ||
        !(page?.rows.contains(row) ?? false)) return;
    final controller = TextEditingController();
    String? reason;
    try {
      reason = await showDialog<String>(context: context, builder: (context) =>
        StatefulBuilder(builder: (context, update) => AlertDialog(
          title: Text(actions[action]!),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('السند ${row.id} — ${row.amount} ${row.currency} — النسخة ${row.revision}'),
            if (action == 'accept')
              const Text('هذه موافقة على الطلب فقط؛ الاعتماد والترحيل بيد المحاسب.'),
            if (action == 'reject') TextField(controller: controller, maxLength: 1000,
              decoration: const InputDecoration(labelText: 'سبب الرفض'),
              onChanged: (_) => update(() {})),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('تراجع')),
            FilledButton(onPressed: action == 'reject' && controller.text.trim().isEmpty
              ? null : () => Navigator.pop(context, controller.text.trim()),
              child: const Text('تأكيد الإجراء')),
          ],
        )));
    } finally {controller.dispose();}
    if (!mounted || reason == null || busy || !(page?.rows.contains(row) ?? false)) return;
    final token = ++generation;
    setState(() {busy = true; page = null; notice = null;});
    String message;
    try {
      await widget.service.decideVoucher(widget.account, widget.company, row, action, reason);
      message = 'تم تسجيل الإجراء في أودو.';
    } catch (_) {
      message = 'لم يتأكد الإجراء؛ راجع الحالة الجديدة قبل أي محاولة أخرى.';
    }
    if (!mounted || token != generation) return;
    setState(() => busy = false);
    await load(message: message);
  }

  @override
  void dispose() {generation++; super.dispose();}

  @override
  Widget build(BuildContext context) => Column(children: [
    Row(children: [
      Expanded(child: TextButton(onPressed: busy ? null : widget.close,
        child: const Text('العودة للمحادثة'))),
      IconButton(tooltip: 'تحديث السندات', onPressed: busy ? null : () => load(),
        icon: const Icon(Icons.refresh)),
    ]),
    if (busy) const LinearProgressIndicator(),
    Expanded(child: ListView(padding: const EdgeInsets.all(8), children: [
      const Text('طلبات السندات منفصلة عن المدفوعات المرحّلة. لا يتم تحصيل أموال من هذه الشاشة.'),
      if (notice != null) Text(notice!),
      if (page?.rows.isEmpty == true) const Text('لا توجد طلبات سندات.'),
      for (final row in page?.rows ?? const <VoucherRow>[])
        Card(child: Padding(padding: const EdgeInsets.all(8), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            MatjariTextCard(key: ValueKey('voucher:${row.id}'), lines: [
              'سند ${row.kind == 'receipt' ? 'قبض' : 'صرف'} #${row.id}',
              '${row.amount} ${row.currency}', row.date, methods[row.method]!,
              states[row.state]!, payments[row.paymentStatus]!,
              'النسخة: ${row.revision}',
              if (row.nativePayment != null) 'رقم الدفعة الأصلية: ${row.nativePayment}',
              if (row.reference.isNotEmpty) 'المرجع: ${row.reference}',
              if (row.note.isNotEmpty) 'ملاحظة: ${row.note}',
            ]),
            Wrap(spacing: 8, children: [
              for (final action in row.actions(widget.company))
                OutlinedButton(onPressed: busy ? null : () => decide(row, action),
                  child: Text(actions[action]!)),
            ]),
            if (widget.company != null && (row.state == 'confirmed' ||
                (row.state == 'pending' && row.proposer == 'customer')))
              const Text('الاعتماد المالي يتطلب المحاسب في أودو.'),
          ],
        ))),
      if (page?.next != null)
        TextButton(onPressed: busy ? null : () => load(before: page!.next),
          child: const Text('سندات أقدم')),
    ])),
  ]);
}
