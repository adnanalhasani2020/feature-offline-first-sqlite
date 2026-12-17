import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'voucher_service.dart';
import 'voucher_settlement.dart';

class VoucherSettlementPanel extends StatefulWidget {
  final VoucherSettlementService service;
  final int account, company;
  final VoucherRow row;
  final VoidCallback close;
  final ValueChanged<VoucherRow> settled;
  const VoucherSettlementPanel({super.key,required this.service,required this.account,
    required this.company,required this.row,required this.close,required this.settled});
  @override
  State<VoucherSettlementPanel> createState() => _VoucherSettlementPanelState();
}

class _VoucherSettlementPanelState extends State<VoucherSettlementPanel> {
  SettlementOptions? options;
  SettlementPlan? plan;
  final selected = <int>[];
  bool busy = false, attempted = false, verified = false;
  String? notice;
  int generation = 0;

  @override
  void initState() {super.initState(); load();}

  Future<void> load({int? before}) async {
    if (busy || attempted) return;
    final token = ++generation;
    setState(() {busy = true; options = null; plan = null; selected.clear(); verified = false; notice = null;});
    try {
      final result = await widget.service.settlementOptions(widget.account,widget.company,widget.row,before:before);
      if (mounted && generation == token) setState(() => options = result);
    } catch (_) {
      if (mounted && generation == token) setState(() => notice = 'تعذر تحميل الفواتير المؤهلة. تحقق من صلاحيات المحاسب وحالة السند.');
    } finally {
      if (mounted && generation == token) setState(() => busy = false);
    }
  }

  Future<void> preview() async {
    final available = options;
    if (busy || attempted || available == null || selected.isEmpty) return;
    final invoices = List<int>.unmodifiable(selected);
    final token = ++generation;
    setState(() {busy = true; plan = null; verified = false; notice = null;});
    try {
      final result = await widget.service.previewSettlement(widget.account,widget.company,widget.row,available,invoices);
      if (mounted && generation == token) setState(() => plan = result);
    } catch (_) {
      if (mounted && generation == token) setState(() => notice =
        'تعذرت معاينة التسوية. قد تكون المستحقات تغيرت أو المبلغ لا يكفي لكل الفواتير المختارة.');
    } finally {
      if (mounted && generation == token) setState(() => busy = false);
    }
  }

  Future<void> confirm() async {
    final frozen = plan;
    if (busy || attempted || !verified || frozen == null) return;
    final token = ++generation;
    setState(() {busy = true; attempted = true; notice = null;});
    try {
      final result = await widget.service.confirmSettlement(widget.account,widget.company,widget.row,frozen,confirmed:true);
      if (mounted && generation == token) widget.settled(result);
    } catch (_) {
      if (mounted && generation == token) setState(() => notice =
        'لم تتأكد التسوية. ارجع إلى قائمة السندات وحدّثها قبل إعادة المحاولة. لا تكرر التسوية على النسخة القديمة.');
    } finally {
      if (mounted && generation == token) setState(() => busy = false);
    }
  }

  @override
  void dispose() {generation++; super.dispose();}

  @override
  Widget build(BuildContext context) {
    final available = options, frozen = plan;
    return Column(children: [
      Row(children: [
        Expanded(child: TextButton(onPressed: busy ? null : widget.close,child: const Text('العودة إلى السندات'))),
        IconButton(onPressed: busy || attempted ? null : () => load(),icon:const Icon(Icons.refresh),tooltip:'تحديث الفواتير'),
      ]),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.all(12),children: [
        MatjariTextCard(lines: [
          'تسوية سند قبض #${widget.row.id}', 'الدفعة الأصلية: ${widget.row.nativePayment ?? "—"}',
          'مبلغ السند: ${widget.row.amount} ${widget.row.currency}',
          'النسخة: ${widget.row.revision}',
        ]),
        const Text('تسوية محاسبية لدفعة موجودة، وليست إنشاء دفعة جديدة. المبالغ وخطة التخصيص من أودو.'),
        if (notice != null) Text(notice!),
        if (frozen != null) ...[
          MatjariTextCard(lines:[
            'المتاح قبل التسوية: ${frozen.available} ${frozen.currency}',
            'المخصص للفواتير: ${frozen.allocated} ${frozen.currency}',
            'المتبقي من الدفعة: ${frozen.remaining} ${frozen.currency}',
          ]),
          MatjariTableSurface(headers:const ['الفاتورة','المستحق','المخصص'],rows:[
            for (final item in frozen.rows) [item.name,'${item.residual}',item.amountText],
          ]),
          CheckboxListTile(value:verified,onChanged:busy || attempted ? null :
            (v)=>setState(()=>verified=v==true),title:const Text('راجعت الفواتير ومبالغ التخصيص وأؤكد التسوية')),
          FilledButton(onPressed:busy || attempted || !verified ? null : confirm,
            child:const Text('تأكيد التسوية المحاسبية')),
          if (!attempted)
            TextButton(onPressed:busy ? null : ()=>setState(() {plan=null;verified=false;}),
              child:const Text('تعديل الاختيار')),
        ] else if (available != null) ...[
          Text('المبلغ غير المخصص: ${available.available} ${available.currency}'),
          const Text('اختر فاتورة أو أكثر (حتى 20). ترتيب الاختيار هو ترتيب التخصيص.'),
          if (available.invoices.isEmpty) const Text('لا توجد فواتير مؤهلة في هذه الصفحة.'),
          for (final item in available.invoices)
            CheckboxListTile(
              key:ValueKey('settlement:${item.id}'),
              value:selected.contains(item.id),
              onChanged:busy || available.available <= 0 ||
                (selected.length >= 20 && !selected.contains(item.id)) ? null : (v)=>setState(() {
                  if (v==true) {selected.add(item.id);} else {selected.remove(item.id);}
                  notice=null;
                }),
              title:Text(item.name),
              subtitle:Text('المستحق: ${item.residual} ${available.currency}'
                '${selected.contains(item.id) ? " — ترتيب ${selected.indexOf(item.id)+1}" : ""}'),
            ),
          FilledButton(onPressed:busy || selected.isEmpty ? null : preview,child:const Text('معاينة خطة التسوية')),
          if (available.next != null)
            OutlinedButton(onPressed:busy || selected.isNotEmpty ? null : ()=>load(before:available.next),
              child:const Text('فواتير أقدم')),
          if (selected.isNotEmpty && available.next != null)
            const Text('ألغِ الاختيار قبل الانتقال إلى صفحة أخرى.'),
        ],
      ])),
    ]);
  }
}
