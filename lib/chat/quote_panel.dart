import 'dart:async';
import 'package:flutter/material.dart';
import 'odoo_discuss.dart';
import 'quote_edit_panel.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'package:matjari_a2ui/business_catalog.dart';

class QuotePanel extends StatefulWidget {
  final QuoteService service;
  final int account;
  final int? company;
  final VoidCallback close;
  final ValueChanged<String> draft;
  final Duration? refreshInterval;
  final bool merchantInbox;
  final void Function(int,String)? openCustomer;
  const QuotePanel({super.key, required this.service, required this.account,
    required this.company, required this.close, required this.draft, this.refreshInterval,
    this.merchantInbox=false,this.openCustomer}) : assert(!merchantInbox || company!=null);

  @override
  State<QuotePanel> createState() => _QuotePanelState();
}

class _QuotePanelState extends State<QuotePanel> with WidgetsBindingObserver {
  List<Map> rows = [];
  Map? editing;
  int? next, selected;
  String? pending, notice;
  String inboxStatus='open';
  int generation=0;
  bool foreground=true;
  bool busy = false, olderPage = false;
  Timer? timer;
  static const labels = {'accept': 'قبول العرض', 'withdraw': 'سحب الطلب', 'reject': 'رفض الطلب',
    'publish':'نشر عرض السعر','confirm':'تأكيد البيع الآجل'};
  static const inboxLabels={'open':'المفتوحة','requested':'جديدة','offered':'عروض مرسلة',
    'accepted':'وافق العميل','confirmed':'مؤكدة','cancelled':'ملغاة','all':'الكل'};
  static const stages = {'requested': 'طلب جديد', 'offered': 'عرض سعر',
    'accepted': 'وافق العميل', 'confirmed': 'مؤكد', 'withdrawn': 'مسحوب', 'rejected': 'مرفوض'};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    final interval = widget.refreshInterval;
    if (interval != null) {
      timer = Timer.periodic(interval, (_) {
        if (mounted && !busy && pending == null && editing == null && !olderPage &&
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
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if(!widget.merchantInbox&&editing==null&&foreground)return;
    foreground=state==AppLifecycleState.resumed;
    if(!foreground&&mounted){
      generation++;
      setState((){rows=[];next=null;pending=null;selected=null;editing=null;busy=false;notice=null;});
    }
    if(foreground&&mounted)refresh();
  }

  Future<void> refresh({int? before, String? message, bool automatic = false}) async {
    if(!foreground||editing!=null)return;
    if (automatic && (busy || pending != null || olderPage)) return;
    final token=++generation;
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
      final service=widget.service;
      final data=widget.merchantInbox
        ? await (service as MerchantOrderInboxService).merchantOrderInbox(widget.company!,inboxStatus,before:before)
        : await service.quotes(widget.account, widget.company, before);
      if(!mounted||token!=generation||!foreground)return;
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
      if (mounted&&token==generation) setState(() {
        rows = [];
        notice = '${message ?? ""} تعذر تحميل العروض. تحقق من الاتصال وتفعيل إضافة الطلبات.';
      });
    } finally {
      if (mounted&&token==generation) setState(() => busy = false);
    }
  }

  Future<void> decide(Map row) async {
    if (busy || selected != row['id'] || pending == null) return;
    final action = pending!;
    final token=++generation;
    setState(() { busy = true; pending = null; notice = null; });
    try {
      await widget.service.decideQuote(widget.merchantInbox?row['account_id'] as int:widget.account,
          widget.company,row['id'] as int,action,
          action=='publish'?row['preview_digest'] as String:
          ['accept','confirm'].contains(action)?row['offer_digest'] as String:null);
    } catch (_) {
      if (mounted&&token==generation&&foreground) await refresh(message: 'لم يتأكد الإجراء. راجع حالة الطلب قبل إعادة المحاولة.');
      return;
    }
    if (mounted&&token==generation&&foreground) await refresh(message: 'تم تسجيل الإجراء في أودو.');
  }

  String quantityText(Object? value) {
    if (value is num && value.isFinite && value.abs() <= 100000 &&
        value == value.truncate()) return value.toInt().toString();
    return '$value';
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
    final visibleLines = lines.every((line) => MatjariBusinessTable.valid(
      const ['الصنف', 'الكمية', 'الوحدة', 'سعر الوحدة', 'الإجمالي'],
      [['${line["name"]}', quantityText(line['quantity']), '${line["unit"]}',
        '${line["price_unit"]}', '${line["total"]} ${row["currency"]}']],
    ) && line['name'] is String && line['unit'] is String &&
      line['quantity'] is num && (line['quantity'] as num).isFinite &&
      line['price_unit'] is num && (line['price_unit'] as num).isFinite &&
      line['total'] is num && (line['total'] as num).isFinite);
    final canAccept = visibleLines && customer && open && current && row['stage'] == 'offered' &&
        digest is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) &&
        lines.isNotEmpty && lines.length <= 50 && payment != null &&
        row['total'] is num && row['currency'] is String &&
        (delivery ? address is Map : row['fulfillment'] == 'pickup');
    bool validDigest(Object? value)=>value is String&&RegExp(r'^[a-f0-9]{64}$').hasMatch(value);
    final activeAccount=!widget.merchantInbox||row['account_state']=='active';
    final reviewable=visibleLines&&lines.isNotEmpty&&lines.length<=50&&
      payment!=null&&row['total'] is num&&(row['total'] as num).isFinite&&
      (row['total'] as num)>0&&row['currency'] is String&&activeAccount;
    final canPublish=!customer&&open&&reviewable&&validDigest(row['preview_digest'])&&
      (row['stage']=='requested'||!current&&['offered','accepted'].contains(row['stage']));
    final canEdit=!customer&&open&&reviewable&&validDigest(row['preview_digest'])&&
      widget.service is QuoteEditService&&row['quantity_precision'] is int&&
      lines.every((l)=>l['line_id'] is int&&(l['line_id'] as int)>0&&
        l['product_id'] is int&&(l['product_id'] as int)>0);
    final canConfirm=!customer&&open&&reviewable&&current&&row['stage']=='accepted'&&
      row['payment_method']=='credit'&&validDigest(digest)&&row['preview_digest']==digest;
    final status = row['state'] == 'cancel' ? 'ملغى' : row['state'] == 'sale'
        ? 'مؤكد' : stages[row['stage']] ?? 'غير محدد';
    return Card(child: Padding(padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if(widget.merchantInbox) Row(children:[
          const CircleAvatar(child:Icon(Icons.person_outline)),const SizedBox(width:8),
          Expanded(child:Text(row['customer'] as String,style:Theme.of(context).textTheme.titleMedium)),
          if(row['account_state']=='active'&&widget.openCustomer!=null)
            IconButton(tooltip:'محادثة العميل',icon:const Icon(Icons.chat_outlined),
              onPressed:busy||pending!=null?null:()=>widget.openCustomer!(row['account_id'] as int,row['customer'] as String)),
        ]),
        MatjariQuoteSummary(
          key: ValueKey('quote:${row["id"]}'),
          number: '${row["number"]}',
          status: status,
          total: '${row["total"]} ${row["currency"]}',
        ),
        if (lines.isNotEmpty) ...[
          const Text('تفاصيل الأصناف من أودو'),
          const Text('مرّر الجدول أفقياً لعرض جميع الأسعار والإجماليات.'),
          for (var start = 0; start < lines.length; start += 25)
            MatjariTableSurface(
              key: ValueKey('quote:${row["id"]}:lines:$start'),
              headers: const ['الصنف', 'الكمية', 'الوحدة', 'سعر الوحدة', 'الإجمالي'],
              rows: [
                for (final line in lines.skip(start).take(25))
                  ['${line["name"]}', quantityText(line['quantity']), '${line["unit"]}',
                    '${line["price_unit"]}', '${line["total"]} ${row["currency"]}'],
              ],
            ),
          if (open && customer && !busy && pending == null)
            for (final line in lines)
              Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
                onPressed: () => widget.draft('أرجو تعديل كمية ${line["name"]} في العرض ${row["number"]} من ${quantityText(line["quantity"])} ${line["unit"]} إلى '),
                child: Text(lines.length == 1 ? 'طلب تعديل الكمية برسالة' :
                  'طلب تعديل كمية ${line["name"]} برسالة'))),
        ],
        const Divider(),
        Text('الدفع ${payment ?? "غير محدد"} · ${delivery ? "توصيل" : "استلام من المتجر"}'),
        if (row['payment_term'] is String) Text(row['payment_term'] as String),
        if (delivery && address is Map)
          Text([for (final key in ['street', 'street2', 'city', 'region', 'postal_code', 'country'])
            if (address[key] is String && address[key] != '') address[key]].join('، ')),
        if (row['payment_request_only'] == true) const Text('استفسار فقط. لم يتم تحصيل أي مبلغ.'),
        if (!visibleLines) const Text('تفاصيل العرض غير صالحة. اطلب من التاجر مراجعتها قبل القبول.'),
        if (open && !current && ['offered', 'accepted'].contains(row['stage']))
          const Text('العرض غير سارٍ. اطلب من التاجر إعادة نشره.'),
        if (open && !busy && pending == null)
          Wrap(spacing: 8, children: [
            if(canEdit) FilledButton.tonalIcon(onPressed:()=>setState(()=>editing=row),
              icon:const Icon(Icons.edit_outlined),label:const Text('تعديل الطلب')),
            for (final action in [if (canAccept) 'accept',if(canPublish)'publish',if(canConfirm)'confirm', customer ? 'withdraw' : 'reject'])
              OutlinedButton(onPressed: () => setState(() {
                selected = row['id'] as int;
                pending = action;
              }), child: Text(labels[action]!)),
          ]),
        if (selected == row['id'] && pending != null) ...[
          Text(const {'accept':'ستوافق على هذه النسخة من العرض. تأكيد البيع بيد التاجر.',
            'publish':'سيُرسل عرض السعر الحالي للعميل للمراجعة دون تأكيد البيع.',
            'confirm':'سيؤكد أودو البيع الآجل بعد فحص الائتمان وموافقة العميل.'}[pending]??'سيُلغى هذا الطلب في أودو. هل تريد المتابعة؟'),
          Wrap(children: [
            FilledButton(onPressed: () => decide(row), child: Text('تأكيد ${labels[pending]}')),
            TextButton(onPressed: () => setState(() => pending = null), child: const Text('تراجع')),
          ]),
        ],
      ])));
  }

  @override
  Widget build(BuildContext context) => editing!=null
    ? QuoteEditPanel(service:widget.service as QuoteEditService,
      account:widget.merchantInbox?editing!['account_id'] as int:widget.account,
      company:widget.company!,row:editing!,
      close:(){setState(()=>editing=null);refresh();},
      saved:(){setState(()=>editing=null);refresh(message:'تم تعديل الطلب في أودو. انشر العرض الجديد للعميل.');})
    : Column(children: [
    Row(children: [
      Expanded(child: TextButton.icon(onPressed: widget.close,
        icon: const Icon(Icons.chat_outlined), label: Text(widget.merchantInbox?'العودة إلى العملاء':'العودة للمحادثة'))),
      IconButton(onPressed: busy || pending != null ? null : () => refresh(), tooltip: 'تحديث العروض',
        icon: const Icon(Icons.refresh)),
    ]),
    if(widget.merchantInbox) Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:
      SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
        for(final entry in inboxLabels.entries) Padding(padding:const EdgeInsetsDirectional.only(end:6),
          child:ChoiceChip(label:Text(entry.value),selected:inboxStatus==entry.key,
            onSelected:busy||pending!=null?null:(v){if(v){setState(()=>inboxStatus=entry.key);refresh();}})),
      ]))),
    if (busy) const LinearProgressIndicator(),
    Expanded(child: ListView(children: [
      if (notice != null) Text(notice!),
      if (!busy && rows.isEmpty && notice == null) Text(widget.merchantInbox?'لا توجد طلبات في هذه الحالة.':'لا توجد طلبات لهذا الحساب.'),
      for (final row in rows) card(row),
      if (!busy && next != null && pending == null)
        TextButton(onPressed: () => refresh(before: next), child: const Text('طلبات أقدم')),
    ])),
  ]);
}
