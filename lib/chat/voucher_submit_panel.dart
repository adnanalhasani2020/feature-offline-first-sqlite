import 'dart:math';
import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'statement_service.dart';
import 'voucher_service.dart';

class VoucherSubmitPanel extends StatefulWidget {
  final VoucherSubmissionService service;
  final int account;
  final int? company;
  final VoidCallback close;
  final ValueChanged<VoucherRow> submitted;
  final VoucherRow? counter, replacement;
  const VoucherSubmitPanel({super.key, required this.service, required this.account,
    required this.company, required this.close, required this.submitted, this.counter, this.replacement}) : assert(counter == null || replacement == null);
  @override
  State<VoucherSubmitPanel> createState() => _VoucherSubmitPanelState();
}

class _VoucherSubmitPanelState extends State<VoucherSubmitPanel> {
  VoucherCurrencies? currencies;
  VoucherCurrency? currency;
  String kind = 'receipt', method = 'cash', amount = '', reference = '', note = '';
  String date = statementDate(DateTime.now());
  VoucherDraft? draft;
  String? key, error;
  String reason = '';
  bool counterAttempted = false;
  bool busy = false;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    final original = widget.counter ?? widget.replacement;
    if (original != null) {
      kind = original.kind; method = original.method;
      amount = original.amount.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
      date = original.date; reference = original.reference; note = original.note;
    }
    load();
  }

  Future<void> load() async {
    if (busy || key != null) return;
    final token = ++generation;
    setState(() {busy = true; error = null; currencies = null; currency = null;});
    try {
      final result = await widget.service.voucherCurrencies(widget.account, widget.company);
      if (mounted && token == generation) setState(() {
        currencies = result;
        final original = widget.counter ?? widget.replacement;
        if (original == null) {
          currency = result.rows.singleWhere((c) => c.id == result.companyCurrency);
        } else {
          final matches = result.rows.where((c) => c.code == original.currency).toList();
          currency = matches.length == 1 ? matches.single : null;
        }
      });
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'تعذر جلب العملات المعتمدة من أودو.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  void review() {
    final selected = currency;
    if (busy || selected == null || draft != null || key != null) return;
    final exact = normalizeVoucherAmount(amount, selected.rounding);
    if (exact == null || parseStatementDate(date) == null ||
        date.compareTo(statementDate(DateTime.now())) > 0 ||
        reference.length > 120 || note.length > 1000 ||
        (widget.counter != null && (reason.trim().isEmpty || reason.length > 1000))) {
      setState(() => error = 'تحقق من المبلغ ودقة العملة والتاريخ والحقول.');
      return;
    }
    setState(() {
      error = null;
      draft = VoucherDraft(kind: kind, amount: exact, date: date, method: method,
        currency: selected, reference: reference.trim(), note: note.trim());
    });
  }

  Future<void> submit() async {
    final frozen = draft;
    if (busy || frozen == null || counterAttempted) return;
    final random = Random.secure();
    if (widget.counter == null) key ??= List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
    final token = ++generation;
    setState(() {busy = true; error = null; counterAttempted = widget.counter != null;});
    try {
      final result = widget.replacement != null
        ? await (widget.service as VoucherReplacementService).replaceVoucher(
            widget.account, widget.company, widget.replacement!, key!, frozen)
        : widget.counter == null
          ? await widget.service.submitVoucher(widget.account, widget.company, key!, frozen)
          : await (widget.service as VoucherNegotiationService).counterVoucher(
              widget.account, widget.company, widget.counter!, frozen, reason.trim());
      if (!mounted || token != generation) return;
      widget.submitted(result);
    } catch (_) {
      if (mounted && token == generation) setState(() => error =
        widget.counter != null ? 'لم يتأكد المقترح. ارجع وحدّث السند قبل إعادة المحاولة.' :
        'لم يتأكد التسجيل. أعد إرسال الطلب نفسه أو راجع قائمة السندات قبل إنشاء طلب آخر.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {generation++; super.dispose();}

  @override
  Widget build(BuildContext context) {
    final frozen = draft;
    return Column(children: [
      Row(children: [
        Expanded(child: TextButton(onPressed: busy || key != null ? null : widget.close,
          child: const Text('العودة إلى السندات'))),
      ]),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [
        Text(widget.replacement != null ?
          'سند مصحح بديل عن #${widget.replacement!.id} — النسخة ${widget.replacement!.revision}. طلب جديد يحتاج مراجعة واعتماداً مستقلين.' :
          widget.counter == null ? 'طلب سند جديد — لا ينشئ دفعة محاسبية ولا يحول أموالاً.' :
          'مقترح تعديل السند #${widget.counter!.id} — النسخة ${widget.counter!.revision}'),
        if (error != null) Text(error!),
        if (frozen != null) ...[
          MatjariTextCard(lines: [
            frozen.kind == 'receipt' ? 'طلب سند قبض' : 'طلب سند صرف',
            '${frozen.amount} ${frozen.currency.code}', frozen.date,
            const {'cash':'نقدي','bank':'تحويل بنكي','other':'أخرى'}[frozen.method]!,
            if (frozen.reference.isNotEmpty) 'المرجع: ${frozen.reference}',
            if (frozen.note.isNotEmpty) 'ملاحظة: ${frozen.note}',
            if (widget.counter != null) 'سبب التعديل: $reason',
          ]),
          const Text('راجع البيانات قبل تسجيل الطلب للطرف الآخر.'),
          FilledButton(onPressed: busy || counterAttempted ? null : submit,
            child: Text(widget.counter != null ? 'تأكيد إرسال المقترح' : key != null ? 'إعادة إرسال الطلب نفسه' : widget.replacement != null ? 'تأكيد طلب السند البديل' : 'تأكيد تسجيل الطلب')),
          if (key == null && !counterAttempted)
            TextButton(onPressed: busy ? null : () => setState(() => draft = null),
              child: const Text('تعديل البيانات')),
          if (key != null && !busy)
            TextButton(onPressed: widget.close,
              child: const Text('العودة للتحقق من السندات قبل أي طلب جديد')),
        ] else if (currencies != null) ...[
          DropdownButtonFormField<String>(value: kind,
            decoration: const InputDecoration(labelText:'نوع السند'),
            items: const [
              DropdownMenuItem(value:'receipt', child: Text('قبض')),
              DropdownMenuItem(value:'disbursement', child: Text('صرف')),
            ], onChanged: busy || widget.counter != null || widget.replacement != null ? null : (v) => setState(() => kind = v!)),
          DropdownButtonFormField<int>(value: currency?.id, isExpanded: true,
            decoration: const InputDecoration(labelText:'العملة'),
            items: [for (final c in currencies!.rows) DropdownMenuItem(value:c.id, child:Text(c.code))],
            onChanged: busy ? null : (v) => setState(() => currency = currencies!.rows.singleWhere((c) => c.id == v))),
          TextFormField(initialValue: amount, maxLength: 19, enabled: !busy,
            keyboardType: const TextInputType.numberWithOptions(decimal:true),
            decoration: InputDecoration(labelText:'المبلغ', helperText:'دقة العملة: ${currency?.rounding}'),
            onChanged: (v) => amount = v),
          TextFormField(initialValue: date, maxLength: 10, enabled: !busy,
            decoration: const InputDecoration(labelText:'تاريخ الدفع (YYYY-MM-DD)'),
            onChanged: (v) => date = v),
          DropdownButtonFormField<String>(value: method,
            decoration: const InputDecoration(labelText:'طريقة الدفع'),
            items: const [
              DropdownMenuItem(value:'cash', child:Text('نقدي')),
              DropdownMenuItem(value:'bank', child:Text('تحويل بنكي')),
              DropdownMenuItem(value:'other', child:Text('أخرى')),
            ], onChanged: busy ? null : (v) => setState(() => method = v!)),
          TextFormField(initialValue: reference, maxLength:120, enabled: !busy,
            decoration: const InputDecoration(labelText:'المرجع (اختياري)'), onChanged:(v) => reference = v),
          TextFormField(initialValue: note, maxLength:1000, maxLines:3, enabled: !busy,
            decoration: const InputDecoration(labelText:'ملاحظة (اختيارية)'), onChanged:(v) => note = v),
          if (widget.counter != null)
            TextFormField(initialValue: reason, maxLength:1000, maxLines:2,
              decoration: const InputDecoration(labelText:'سبب التعديل (إلزامي)'),
              onChanged:(v) => reason = v),
          FilledButton(onPressed: busy ? null : review, child: Text(widget.counter == null ? 'مراجعة طلب السند' : 'مراجعة المقترح')),
        ] else if (!busy)
          OutlinedButton(onPressed: load, child: const Text('إعادة جلب العملات')),
      ])),
    ]);
  }
}
