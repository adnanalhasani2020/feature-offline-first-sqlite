import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'financial_documents.dart';

class FinancialDocumentsPanel extends StatefulWidget {
  final FinancialDocumentService service;
  final int account;
  final VoidCallback close;
  final bool initialPayments, autoLoad, standalone;
  const FinancialDocumentsPanel({super.key, required this.service,
    required this.account, required this.close, this.initialPayments = false, this.autoLoad = false,this.standalone=false});
  @override
  State<FinancialDocumentsPanel> createState() => _FinancialDocumentsPanelState();
}

class _FinancialDocumentsPanelState extends State<FinancialDocumentsPanel> {
  bool payments = false, busy = false;
  FinancialDocumentPage? page;
  NativeInvoice? invoice;
  String? error;
  int generation = 0;

  static const kinds = {'out_invoice':'فاتورة', 'out_refund':'إشعار دائن',
    'out_receipt':'إيصال بيع', 'inbound':'قبض', 'outbound':'صرف'};
  static const states = {'not_paid':'غير مدفوعة', 'partial':'مدفوعة جزئياً',
    'in_payment':'قيد الدفع', 'paid':'مدفوعة', 'reconciled':'مسوّاة',
    'reversed':'معكوسة', 'blocked':'محظورة'};

  @override
  void initState() {
    super.initState();
    payments = widget.initialPayments;
    if (widget.autoLoad) load();
  }

  Future<void> load({int? before}) async {
    if (busy) return;
    final token = ++generation;
    setState(() {busy = true; page = null; invoice = null; error = null;});
    try {
      final result = await widget.service.financialDocuments(widget.account,
        payments: payments, before: before);
      if (mounted && token == generation) setState(() => page = result);
    } catch (_) {
      if (mounted && token == generation) setState(() => error =
        'تعذر قراءة المستندات. تحقق من الاتصال والإضافة المالية والصلاحيات.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> detail(int id, {int after = 0}) async {
    if (busy || payments) return;
    final token = ++generation;
    setState(() {busy = true; invoice = null; error = null;});
    try {
      final result = await widget.service.financialInvoice(widget.account, id, after: after);
      if (mounted && token == generation) setState(() => invoice = result);
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'الفاتورة غير متاحة.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {generation++; super.dispose();}

  @override
  Widget build(BuildContext context) {
    final current = invoice;
    final listing = page;
    return Column(children: [
      TextButton.icon(onPressed: widget.close, icon: Icon(widget.standalone?Icons.arrow_back:Icons.chat_outlined),
        label: Text(widget.standalone?'رجوع':'العودة للمحادثة')),
      Wrap(spacing: 8, children: [
        ChoiceChip(label: const Text('الفواتير'), selected: !payments,
          onSelected: busy ? null : (_) {setState(() => payments = false); load();}),
        ChoiceChip(label: const Text('المدفوعات'), selected: payments,
          onSelected: busy ? null : (_) {setState(() => payments = true); load();}),
        OutlinedButton(onPressed: busy ? null : () => load(), child: const Text('تحديث المستندات')),
      ]),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.all(8), children: [
        if (error != null) ScreenNotice(error!,error:true),
        const Text('مستندات محاسبية مرحّلة من أودو — للقراءة فقط.'),
        if (current != null) ...[
          TextButton(onPressed: busy ? null : () => setState(() => invoice = null),
            child: const Text('العودة إلى قائمة الفواتير')),
          MatjariTextCard(lines: [
            current.document.number, kinds[current.document.kind] ?? 'مستند',
            current.document.date, states[current.document.state] ?? current.document.state,
            'قبل الضريبة: ${current.untaxed} ${current.document.currency}',
            'الضريبة: ${current.tax} ${current.document.currency}',
            'الإجمالي: ${current.document.total} ${current.document.currency}',
            'المتبقي: ${current.document.remaining} ${current.document.currency}',
          ]),
          if (current.lines.isEmpty) const ScreenEmpty('لا توجد بنود منتجات في هذه الصفحة.'),
          for (var i = 0; i < current.lines.length; i += 25)
            MatjariTableSurface(key: ValueKey('invoice:${current.document.id}:$i'),
              headers: const ['الوصف','الكمية','سعر الوحدة','الخصم %','قبل الضريبة','الإجمالي'],
              rows: current.lines.skip(i).take(25).toList()),
          if (current.next != null)
            OutlinedButton(onPressed: busy ? null : () => detail(current.document.id, after: current.next!),
              child: const Text('بنود تالية')),
        ] else if (listing != null && !busy) ...[
          if (listing.rows.isEmpty) const ScreenEmpty('لا توجد مستندات متاحة في هذه الصفحة.',icon:Icons.receipt_long_outlined),
          for (final doc in listing.rows)
            Card(child: Padding(padding: const EdgeInsets.all(8), child: MatjariTextCard(
              key: ValueKey('document:${doc.id}:$payments'),
              lines: [doc.number, kinds[doc.kind] ?? 'مستند', doc.date,
                '${doc.total} ${doc.currency}',
                if (doc.remaining != null) 'المتبقي: ${doc.remaining} ${doc.currency}',
                states[doc.state] ?? doc.state,
                if (doc.source == 'legacy') 'حساب سابق مرتبط'],
              refreshLabel: 'تفاصيل ${doc.number}',
              onRefresh: payments ? null : () => detail(doc.id),
            ))),
          if (listing.next != null)
            OutlinedButton(onPressed: () => load(before: listing.next),
              child: const Text('مستندات أقدم')),
        ],
      ])),
    ]);
  }
}
