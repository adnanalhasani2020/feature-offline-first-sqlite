import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'mobile_tools.dart' show amount;
import 'voucher_service.dart';
import 'voucher_submit_panel.dart';
import 'voucher_history_panel.dart';
import 'voucher_proofs.dart';
import 'voucher_proof_panel.dart';
import 'voucher_approval.dart';
import 'voucher_approval_panel.dart';
import 'voucher_settlement.dart';
import 'voucher_settlement_panel.dart';
import 'voucher_allocation_panel.dart';
import 'voucher_cross_currency_panel.dart';
import 'voucher_reversal.dart';
import 'voucher_reversal_panel.dart';
import 'voucher_reporting.dart';
import 'voucher_report_panel.dart';
import 'voucher_recovery.dart';
import 'voucher_recovery_panel.dart';
import 'voucher_purchase_allocations.dart';
import 'voucher_purchase_panel.dart';

class VoucherPanel extends StatefulWidget {
  final VoucherService service;
  final int account;
  final int? company;
  final VoidCallback close;
  final bool standalone;
  final Future<Uint8List?> Function()? pickProof;
  const VoucherPanel({super.key, required this.service, required this.account,
    required this.company, required this.close, this.pickProof,this.standalone=false});
  @override
  State<VoucherPanel> createState() => _VoucherPanelState();
}

class _VoucherPanelState extends State<VoucherPanel> {
  VoucherPage? page;
  bool busy = false, creating = false, reportOpen = false, filtersOpen = false, recoveryOpen = false;
  VoucherFilter filter = const VoucherFilter();
  String? filterState, filterKind, filterDirection, filterCancellation;
  String filterQuery = '';
  int generation = 0;
  String? notice, pendingAction;
  VoucherRow? pendingRow, counterRow, historyRow, proofRow, approvalRow, settlementRow, allocationRow, crossRow, reversalRow, replacementRow, purchaseRow;
  String reason = '';
  static const states = {'pending':'بانتظار المراجعة', 'confirmed':'بانتظار المحاسب',
    'accepted':'معتمد ومسجل', 'rejected':'مرفوض', 'withdrawn':'مسحوب', 'cancelled':'ملغى'};
  static const payments = {'unlinked':'غير مرتبط بدفعة محاسبية', 'linked':'مرتبط بدفعة أصلية',
    'cancelled':'الدفعة ملغاة', 'reversed':'الدفعة معكوسة', 'needs_review':'يحتاج مراجعة محاسبية'};
  static const methods = {'cash':'نقدي','bank':'تحويل بنكي','other':'أخرى'};
  static const actions = {'accept':'الموافقة على الطلب', 'reject':'رفض الطلب', 'withdraw':'سحب الطلب', 'cancel_request':'طلب إلغاء السند',
    'cancel_accept':'الموافقة على الإلغاء', 'cancel_reject':'رفض الإلغاء', 'cancel_withdraw':'سحب طلب الإلغاء'};
  static const cancellationLabels = {'none':'لا يوجد طلب إلغاء','pending':'إلغاء بانتظار الطرف الآخر',
    'rejected':'طلب الإلغاء مرفوض','agreed':'اتفاق على الإلغاء بانتظار المحاسب',
    'resolved':'تم إغلاق الإلغاء','withdrawn':'طلب الإلغاء مسحوب'};

  List<String> availableActions(VoucherRow row) => [
    ...row.actions(widget.company),
    if (widget.service is VoucherCancellationService)
      for (final action in voucherCancellationActions(row, widget.company)) 'cancel_$action',
  ];
  bool needsReason(String action) => action == 'reject' || action == 'cancel_request' || action == 'cancel_reject';

  @override
  void initState() {super.initState(); load();}

  Future<void> load({int? before, String? message}) async {
    if (busy) return;
    final token = ++generation;
    setState(() {busy = true; page = null; notice = message; pendingRow = null; pendingAction = null; reason = '';});
    try {
      final service = widget.service;
      final result = service is VoucherReportingService
        ? await (service as VoucherReportingService).searchVouchers(widget.account,widget.company,filter,before:before)
        : await service.vouchers(widget.account, widget.company, before: before);
      if (mounted && token == generation) setState(() => page = result);
    } catch (_) {
      if (mounted && token == generation) setState(() => notice =
        'تعذر تحميل السندات. تحقق من الصلاحيات وتفعيل إضافة السندات في أودو.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  void prepare(VoucherRow row, String action) {
    if (busy || pendingRow != null || !availableActions(row).contains(action) ||
        !(page?.rows.contains(row) ?? false)) return;
    setState(() {pendingRow = row; pendingAction = action; reason = '';});
  }

  Future<void> decide() async {
    final row = pendingRow, action = pendingAction;
    if (row == null || action == null || busy ||
        !availableActions(row).contains(action) ||
        !(page?.rows.contains(row) ?? false) ||
        (needsReason(action) && reason.trim().isEmpty)) return;
    final decisionReason = reason.trim();
    final token = ++generation;
    setState(() {busy = true; page = null; notice = null; pendingRow = null; pendingAction = null; reason = '';});
    String message;
    try {
      if (action.startsWith('cancel_')) {
        await (widget.service as VoucherCancellationService).cancelVoucher(
          widget.account, widget.company, row, action.substring(7), decisionReason);
      } else {
        await widget.service.decideVoucher(widget.account, widget.company, row, action, decisionReason);
      }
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
  Widget build(BuildContext context) => recoveryOpen
    ? VoucherRecoveryPanel(service:widget.service as VoucherRecoveryService,
        account:widget.account,company:widget.company,
        close:(){setState(()=>recoveryOpen=false);load();},
        recovered:(row){setState(()=>recoveryOpen=false);
          load(message:'أكد أودو تسجيل السند #${row.id}.');})
    : reportOpen
    ? VoucherReportPanel(service: widget.service as VoucherReportingService,
        account:widget.account,company:widget.company,
        close:(){setState(()=>reportOpen=false);load();})
    : purchaseRow != null
    ? VoucherPurchasePanel(service:widget.service as VoucherPurchaseAllocationService,
        account:widget.account,company:widget.company,row:purchaseRow!,
        close:(){setState(()=>purchaseRow=null);load();})
    : reversalRow != null
    ? VoucherReversalPanel(service: widget.service as VoucherReversalService,
        account: widget.account, company: widget.company!, row: reversalRow!,
        close: () {setState(() => reversalRow = null); load();},
        resolved: (row) {
          setState(() => reversalRow = null);
          load(message: 'أكد أودو معالجة إلغاء السند #${row.id}.');
        })
    : allocationRow != null
    ? VoucherAllocationPanel(service: widget.service as VoucherAllocationHistoryService,
        account: widget.account, company: widget.company, row: allocationRow!,
        close: () {setState(() => allocationRow = null); load();})
    : crossRow != null
    ? VoucherCrossCurrencyPanel(service: widget.service as VoucherCrossCurrencyService,
        account: widget.account, company: widget.company!, row: crossRow!,
        close: () {setState(() => crossRow = null); load();},
        settled: (row) {
          setState(() => crossRow = null);
          load(message: 'أكد أودو التسوية بين العملتين للسند #${row.id}.');
        })
    : settlementRow != null
    ? VoucherSettlementPanel(service: widget.service as VoucherSettlementService,
        account: widget.account, company: widget.company!, row: settlementRow!,
        close: () {setState(() => settlementRow = null); load();},
        settled: (row) {
          setState(() => settlementRow = null);
          load(message: 'أكد أودو تسوية السند #${row.id}. راجع الفواتير والرصيد المحدث.');
        })
    : approvalRow != null
    ? VoucherApprovalPanel(service: widget.service as VoucherApprovalService,
        account: widget.account, company: widget.company!, row: approvalRow!,
        close: () {setState(() => approvalRow = null); load();},
        approved: (row) {
          setState(() => approvalRow = null);
          load(message: 'تم اعتماد السند #${row.id} وربطه بالدفعة ${row.nativePayment}.');
        })
    : proofRow != null
    ? VoucherProofPanel(service: widget.service as VoucherProofService,
        account: widget.account, company: widget.company, row: proofRow!,
        pick: widget.pickProof ?? pickVoucherProof,
        close: () {setState(() => proofRow = null); load();})
    : historyRow != null
    ? VoucherHistoryPanel(service: widget.service as VoucherNegotiationService,
        account: widget.account, company: widget.company, voucher: historyRow!.id,
        close: () {setState(() => historyRow = null); load();})
    : creating || counterRow != null || replacementRow != null
    ? VoucherSubmitPanel(
        service: widget.service as VoucherSubmissionService,
        account: widget.account, company: widget.company, counter: counterRow, replacement: replacementRow,
        close: () {setState(() {creating = false; counterRow = null; replacementRow = null;}); load();},
        submitted: (row) {
          final counter = counterRow != null;
          final replacement = replacementRow != null;
          setState(() {creating = false; counterRow = null; replacementRow = null;});
          load(message: replacement ? 'تم تسجيل طلب سند بديل #${row.id}. يحتاج مراجعة واعتماداً مستقلين.' : counter ? 'تم تسجيل مقترح التعديل. راجع النسخة الجديدة.' : 'تم تسجيل طلب السند #${row.id}. راجع حالته في القائمة.');
        },
      )
    : Column(children: [
    Row(children: [
      Expanded(child: TextButton(onPressed: busy ? null : widget.close,
        child: Text(widget.standalone?'رجوع':'العودة للمحادثة'))),
      if (widget.service is VoucherRecoveryService)
        IconButton(tooltip:'استعادة طلب غير مؤكد',icon:const Icon(Icons.restore),
          onPressed:busy||pendingRow!=null?null:()=>setState(()=>recoveryOpen=true)),
      if (widget.service is VoucherReportingService) ...[
        IconButton(tooltip:'تقارير السندات',icon:const Icon(Icons.bar_chart),
          onPressed:busy||pendingRow!=null?null:()=>setState(()=>reportOpen=true)),
        IconButton(tooltip:'بحث وفلترة السندات',icon:const Icon(Icons.filter_list),
          onPressed:busy||pendingRow!=null?null:()=>setState(()=>filtersOpen=!filtersOpen)),
      ],
      if (widget.service is VoucherSubmissionService)
        IconButton(tooltip: 'طلب سند جديد', icon: const Icon(Icons.add),
          onPressed: busy || pendingRow != null || page == null ? null :
            () => setState(() => creating = true)),
      IconButton(tooltip: 'تحديث السندات', onPressed: busy ? null : () => load(),
        icon: const Icon(Icons.refresh)),
    ]),
    if (busy) const LinearProgressIndicator(),
    Expanded(child: ListView(padding: const EdgeInsets.all(8), children: [
      const Text('طلبات السندات منفصلة عن المدفوعات المرحّلة. لا يتم تحصيل أموال من هذه الشاشة.'),
      if (widget.service is VoucherReportingService && filtersOpen) ...[
        TextFormField(initialValue:filterQuery,maxLength:120,enabled:!busy,
          decoration:const InputDecoration(labelText:'البحث بالمرجع'),
          onChanged:(v)=>filterQuery=v),
        for(final entry in [
          ('الحالة',voucherStates,filterState),
          ('النوع',voucherKinds,filterKind),
          ('الاتجاه',voucherDirections,filterDirection),
          ('حالة الإلغاء',voucherCancellationStates,filterCancellation),
        ])
          DropdownButtonFormField<String>(value:entry.$3??'',isExpanded:true,
            decoration:InputDecoration(labelText:entry.$1),items:[
              const DropdownMenuItem(value:'',child:Text('الكل')),
              for(final option in entry.$2.entries)
                DropdownMenuItem(value:option.key,child:Text(option.value)),
            ],onChanged:busy?null:(v)=>setState((){
              final value=v==''?null:v;
              switch(entry.$1){
                case 'الحالة':filterState=value;break;
                case 'النوع':filterKind=value;break;
                case 'الاتجاه':filterDirection=value;break;
                case 'حالة الإلغاء':filterCancellation=value;break;
              }
            })),
        Wrap(spacing:8,children:[
          FilledButton(onPressed:busy?null:(){
            setState((){
              filter=VoucherFilter(state:filterState,kind:filterKind,direction:filterDirection,
                cancellation:filterCancellation,query:filterQuery);
              filtersOpen=false;
            });
            load();
          },child:const Text('تطبيق الفلاتر')),
          TextButton(onPressed:busy?null:(){
            setState((){
              filter=const VoucherFilter();filterState=null;filterKind=null;
              filterDirection=null;filterCancellation=null;filterQuery='';filtersOpen=false;
            });
            load();
          },child:const Text('مسح الفلاتر')),
        ]),
      ],
      if(filter.active) const Text('عرض نتائج البحث والفلترة المحددة'),
      if (notice != null) Text(notice!),
      if (page?.rows.isEmpty == true) const Text('لا توجد طلبات سندات.'),
      for (final row in page?.rows ?? const <VoucherRow>[])
        Card(child: Padding(padding: const EdgeInsets.all(8), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(key:ValueKey('voucher:${row.id}'),padding:const EdgeInsets.all(8),
              child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                Text('سند ${row.kind == 'receipt' ? 'قبض' : 'صرف'} #${row.id}',
                  style:Theme.of(context).textTheme.titleMedium),
                Text('${amount(row.amount)} ${row.currency}',style:Theme.of(context).textTheme.headlineSmall),
                Text('${row.date} · ${methods[row.method]}'),
                const Divider(),
                const Text('حالة الطلب',style:TextStyle(fontWeight:FontWeight.bold)),
                Text(states[row.state]!),
                const Text('الدفعة المحاسبية',style:TextStyle(fontWeight:FontWeight.bold)),
                Text(payments[row.paymentStatus]!),
                if(row.paymentStatus=='linked')const Text('راجع التخصيصات للتحقق من تسوية الفواتير.'),
                for(final note in [
              'النسخة: ${row.revision}',
              if (row.replacesId != null) 'بديل عن السند #${row.replacesId}',
              if (row.replacementId != null) 'السند البديل #${row.replacementId}',
              if (row.reversalMoveId != null) 'معرف القيد العكسي: ${row.reversalMoveId}',
              if (cancellationLabels.containsKey(row.cancellationState) && row.cancellationState != 'none')
                cancellationLabels[row.cancellationState]!,
              if (row.cancellationReason.isNotEmpty) 'سبب طلب الإلغاء: ${row.cancellationReason}',
              if (row.nativePayment != null) 'رقم الدفعة الأصلية: ${row.nativePayment}',
              if (row.reference.isNotEmpty) 'المرجع: ${row.reference}',
              if (row.note.isNotEmpty) 'ملاحظة: ${row.note}',
                ])Text(note),
              ])),
            Wrap(spacing:8,children:[
              if(widget.service is VoucherApprovalService&&canReviewVoucherApproval(row,widget.company))
                FilledButton(onPressed:busy||pendingRow!=null?null:
                  ()=>setState(()=>approvalRow=row),child:const Text('مراجعة الاعتماد المحاسبي')),
              for(final action in availableActions(row))
                OutlinedButton(onPressed:busy||pendingRow!=null?null:()=>prepare(row,action),
                  child:Text(actions[action]!)),
            ]),
            if(widget.service is VoucherNegotiationService||widget.service is VoucherProofService||
                widget.service is VoucherSettlementService||widget.service is VoucherReplacementService||
                widget.service is VoucherReversalService||widget.service is VoucherPurchaseAllocationService||
                widget.service is VoucherAllocationHistoryService||widget.service is VoucherCrossCurrencyService)
              ExpansionTile(title:const Text('المزيد من الإجراءات'),children:[
                Wrap(spacing:8,children:[
              if (widget.service is VoucherReplacementService && widget.service is VoucherSubmissionService &&
                  canReplaceVoucher(row, widget.company))
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => replacementRow = row), child: const Text('إنشاء سند بديل')),
              if (widget.service is VoucherReversalService &&
                  voucherReversalActions(row, widget.company).isNotEmpty)
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => reversalRow = row), child: const Text('معالجة الإلغاء المحاسبي')),
              if (widget.service is VoucherPurchaseAllocationService && row.kind == 'receipt' &&
                  (row.state == 'accepted' || row.nativePayment != null))
                OutlinedButton(onPressed:busy || pendingRow != null ? null :
                  () => setState(() => purchaseRow = row), child: const Text('تخصيصات الأسرة ونقاط البيع')),
              if (widget.service is VoucherAllocationHistoryService &&
                  (row.state == 'accepted' || row.state == 'cancelled' || row.nativePayment != null))
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => allocationRow = row), child: const Text('التخصيصات المحاسبية')),
              if (widget.service is VoucherCrossCurrencyService && canSettleVoucher(row, widget.company))
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => crossRow = row), child: const Text('تسوية بين عملتين')),
              if (widget.service is VoucherSettlementService && canSettleVoucher(row, widget.company))
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => settlementRow = row), child: const Text('تسوية الفواتير')),
              if (widget.service is VoucherProofService)
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => proofRow = row), child: const Text('إثباتات السند')),
              if (widget.service is VoucherNegotiationService)
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => historyRow = row), child: const Text('سجل التعديلات')),
              if (widget.service is VoucherNegotiationService &&
                  widget.service is VoucherSubmissionService && canCounterVoucher(row, widget.company))
                OutlinedButton(onPressed: busy || pendingRow != null ? null :
                  () => setState(() => counterRow = row), child: const Text('اقتراح تعديل')),
                ]),
              ]),
            if (pendingRow == row && pendingAction != null) ...[
              Text('تأكيد ${actions[pendingAction]} — ${row.amount} ${row.currency} — النسخة ${row.revision}'),
              if (pendingAction == 'accept')
                const Text('هذه موافقة على الطلب فقط؛ الاعتماد والترحيل بيد المحاسب.'),
              if (pendingAction == 'cancel_accept')
                const Text('الموافقة على الإلغاء لا تلغي دفعة محاسبية قائمة. السند المرتبط يحتاج إجراءً أصلياً من المحاسب.'),
              if (pendingAction != null && needsReason(pendingAction!))
                TextFormField(key: ValueKey('reason:${row.id}:${row.revision}'),
                  initialValue: reason, maxLength: 1000,
                  decoration: InputDecoration(labelText: pendingAction == 'cancel_request' ? 'سبب الإلغاء' : 'سبب الرفض'),
                  onChanged: (value) => setState(() => reason = value)),
              Wrap(spacing: 8, children: [
                FilledButton(onPressed: needsReason(pendingAction!) && reason.trim().isEmpty
                  ? null : decide, child: const Text('تأكيد الإجراء')),
                TextButton(onPressed: () => setState(() {
                  pendingRow = null; pendingAction = null; reason = '';
                }), child: const Text('تراجع')),
              ]),
            ],
            if (widget.company != null && (row.state == 'confirmed' ||
                (row.state == 'pending' && row.proposer == 'customer')))
              const Text('الاعتماد المالي يتطلب صلاحيات المحاسب في أودو والتحقق من الدفع الفعلي.'),
          ],
        ))),
      if (page?.next != null)
        TextButton(onPressed: busy ? null : () => load(before: page!.next),
          child: const Text('سندات أقدم')),
    ])),
  ]);
}
