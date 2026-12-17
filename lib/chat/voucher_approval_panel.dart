import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_service.dart';
import 'voucher_approval.dart';

class VoucherApprovalPanel extends StatefulWidget {
  final VoucherApprovalService service;
  final int account, company;
  final VoucherRow row;
  final VoidCallback close;
  final ValueChanged<VoucherRow> approved;
  const VoucherApprovalPanel({super.key, required this.service, required this.account,
    required this.company, required this.row, required this.close, required this.approved});

  @override
  State<VoucherApprovalPanel> createState() => _VoucherApprovalPanelState();
}

class _VoucherApprovalPanelState extends State<VoucherApprovalPanel> {
  VoucherApprovalOptions? options;
  VoucherApprovalChoice? choice;
  bool busy = false, verified = false, attempted = false;
  String? notice;
  int generation = 0;

  @override
  void initState() {super.initState(); load();}

  Future<void> load() async {
    if (busy || attempted) return;
    final token = ++generation;
    setState(() {busy = true; options = null; choice = null; verified = false; notice = null;});
    try {
      final result = await widget.service.voucherApprovalOptions(widget.account, widget.company, widget.row);
      if (mounted && token == generation) setState(() => options = result);
    } catch (_) {
      if (mounted && token == generation) setState(() => notice =
        'تعذر جلب خيارات الاعتماد. تحقق من صلاحية المحاسب وحالة السند في أودو.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> approve() async {
    final available = options, selected = choice;
    if (busy || attempted || !verified || available == null || selected == null) return;
    final token = ++generation;
    setState(() {busy = true; attempted = true; notice = null;});
    try {
      final result = await widget.service.approveVoucher(widget.account, widget.company,
        widget.row, available, selected, confirmed: true);
      if (!validVoucherApproval(widget.row, result)) throw const FormatException('Unconfirmed approval');
      if (mounted && token == generation) widget.approved(result);
    } catch (_) {
      if (mounted && token == generation) setState(() => notice =
        'لم يتأكد الاعتماد. ارجع إلى قائمة السندات وحدّثها قبل أي محاولة أخرى؛ لا تنشئ دفعة بديلة.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {generation++; super.dispose();}

  @override
  Widget build(BuildContext context) {
    final row = widget.row, available = options;
    return Column(children: [
      Row(children: [
        Expanded(child: TextButton(onPressed: busy ? null : widget.close,
          child: const Text('العودة إلى السندات'))),
        IconButton(onPressed: busy || attempted ? null : load,
          tooltip: 'تحديث خيارات الاعتماد', icon: const Icon(Icons.refresh)),
      ]),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [
        MatjariTextCard(lines: [
          'اعتماد سند ${row.kind == 'receipt' ? 'قبض' : 'صرف'} #${row.id}',
          '${row.amount} ${row.currency}', 'التاريخ: ${row.date}',
          'الطريقة: ${const {'cash':'نقدي','bank':'تحويل بنكي','other':'أخرى'}[row.method]}',
          'النسخة: ${row.revision}',
          if (row.reference.isNotEmpty) 'المرجع: ${row.reference}',
          if (row.note.isNotEmpty) 'الملاحظات: ${row.note}',
        ]),
        const Text('هذه عملية محاسبية حقيقية في أودو. لا تؤكدها إلا بعد التحقق من استلام أو دفع المبلغ فعلياً.'),
        if (notice != null) Text(notice!),
        if (available != null) ...[
          if (!available.postingEnabled)
            const Text('إنشاء دفعات جديدة معطل لهذه الشركة.'),
          if (available.truncated)
            const Text('البحث عن الدفعات غير مكتمل؛ إنشاء دفعة جديدة ممنوع.'),
          if (available.candidates.isNotEmpty) ...[
            const Text('دفعات محتملة موجودة — إنشاء دفعة جديدة ممنوع.'),
            for (final candidate in available.candidates)
              ListTile(
                title: Text(candidate.name.isEmpty ? 'دفعة #${candidate.id}' : candidate.name),
                subtitle: Text(candidate.alreadyLinked ? 'مرتبطة سابقاً' :
                  candidate.matches && ['paid','reconciled'].contains(candidate.state) ? 'مطابقة ومتاحة للربط' :
                  'غير صالحة للربط — ${candidate.state}'),
              ),
          ],
          if (available.choices.isEmpty)
            const Text('لا يوجد خيار اعتماد متاح. راجع المحاسبة في أودو.'),
          for (final item in available.choices)
            OutlinedButton(
              onPressed: busy || attempted ? null : () => setState(() {choice = item; verified = false;}),
              child: Text('${choice?.id == item.id && choice?.existing == item.existing ? "✓ " : ""}'
                '${item.existing ? "ربط دفعة أصلية" : "إنشاء وترحيل دفعة"}: ${item.label}'),
            ),
          if (choice != null) ...[
            Text('الخيار المحدد: ${choice!.existing ? "ربط" : "إنشاء وترحيل"} — ${choice!.label}'),
            CheckboxListTile(value: verified, onChanged: busy || attempted ? null :
              (value) => setState(() => verified = value == true),
              title: const Text('تحققت من استلام أو دفع المبلغ فعلياً وأؤكد صحة البيانات')),
            FilledButton(onPressed: busy || attempted || !verified ? null : approve,
              child: const Text('اعتماد وتسجيل السند في أودو')),
          ],
        ],
      ])),
    ]);
  }
}
