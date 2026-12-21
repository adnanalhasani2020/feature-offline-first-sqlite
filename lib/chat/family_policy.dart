import 'package:flutter/material.dart';
import 'family_external.dart' show FamilyCall;
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'remote_catalog_panel.dart' show parseOdooQuantity;

const limitKinds={'total':'الإجمالي','daily':'اليومي','weekly':'الأسبوعي','monthly':'الشهري'};
const limitStates={'pending':'قيد المراجعة','approved':'مقبول','rejected':'مرفوض','withdrawn':'مسحوب','obsolete':'لم يعد صالحًا','expired':'منتهي'};
const periodKeys=['daily','weekly','monthly'];

num _finite(dynamic x){if(x is! num||!x.isFinite||x<0)throw const FormatException();return x;}
String _sum(dynamic x,String currency)=>'${amount(_finite(x))} $currency';
String _cap(dynamic x,String currency)=>x==null?'بلا حد إضافي':_sum(x,currency);
Map _map(dynamic x){if(x is! Map)throw const FormatException();return x;}
int _id(dynamic x){if(x is! int||x<=0)throw const FormatException();return x;}
Future<Map> _grant(FamilyCall call,int family,int grant)async=>records(await call(MobileAction.grants,{'family_id':family})).singleWhere((g)=>g['id']==grant);

/// Server period limits may be disabled (null), not zero monetary limits.
num? parsePolicyCap(String value)=>parseOdooQuantity(value.trim(),6,maximum:1e12);

Widget _periodCards(ToolState s,Map periods,String currency,Future<void> Function(String,num?)? save)=>Column(
  crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const Text('الفترات حسب توقيت UTC؛ يبدأ الأسبوع يوم الاثنين.'),
    for(final key in periodKeys) _periodCard(s,key,_map(periods[key]),currency,save),
  ]);
Widget _periodCard(ToolState s,String key,Map row,String currency,Future<void> Function(String,num?)? save){
  final cap=row['limit'], used=_finite(row['used']);
  return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text('السقف ${limitKinds[key]}',style:Theme.of(s.context).textTheme.titleMedium),
    Text(_cap(cap,currency),style:Theme.of(s.context).textTheme.titleLarge),
    if(cap is num&&cap>0) ...[const SizedBox(height:8),LinearProgressIndicator(value:(used/cap).clamp(0.0,1.0).toDouble()),
      Text('المتبقي ${_sum(row["remaining"],currency)}')],
    Text('المستخدم ${_sum(used,currency)}'),
    Text('${row["starts_at"]} — ${row["ends_at"]}',style:Theme.of(s.context).textTheme.bodySmall),
    if(save!=null)Wrap(spacing:8,children:[
      option('تعديل الحد',()async{
        final input=await ask(s.context,'السقف ${limitKinds[key]} · $currency',number:true,hint:cap?.toString()??'');
        if(input==null||!s.mounted)return;
        final value=parsePolicyCap(input);
        if(value==null){await s.reload(message:'أدخل مبلغًا موجبًا صالحًا.');return;}
        await save(key,value);
      }),
      if(cap!=null)option('إلغاء الحد الإضافي',()=>save(key,null)),
    ]),
  ])));
}

Widget familyGrantPolicy(FamilyCall call,int family,int grant,bool owner)=>ToolPage(title:'حدود التفويض',
  load:(_,__)=>_grant(call,family,grant), content:(s,d){
    final g=_map(d), currency=g['currency'] as String, periods=_map(g['periods']);
    final editable=owner&&g['revoked']==false;
    final purchase=_map(g['purchase_limits']), single=_map(g['single_purchase']);
    Future<void> savePeriod(String key,num? cap)=>s.run('تغيير السقف ${limitKinds[key]}؟',
      '${g["merchant"]} · ${_cap(cap,currency)}\nقد يؤدي تعديل السياسة إلى إبطال الأذونات والطلبات القديمة المعلقة.',()async{
      final result=_map(await call(MobileAction.familyGrantPeriods,{'grant_id':grant,'limits':{key:cap}}));
      if(!_map(result[key]).containsKey('limit')||(cap==null)!=(_map(result[key])['limit']==null))throw const FormatException();
      return 'تم تحديث الحد. راجع القيمة المعتمدة من أودو.';
    });
    Future<void> purchaseLimits()async{
      final values=await showDialog<({num? per,int? count})>(context:s.context,builder:(_)=>_PurchaseDialog(currency:currency,policy:purchase));
      if(values==null||!s.mounted)return;
      await s.run('حفظ حدود العملية؟','${g["merchant"]}\nكل عملية: ${_cap(values.per,currency)}\nعدد العمليات يوميًا: ${values.count??"بلا حد إضافي"}',()async{
        final result=_map(await call(MobileAction.familyPurchaseLimits,{'grant_id':grant,'per_purchase':values.per,'daily_count':values.count}));
        if(result['daily_purchase_count']!=values.count||(values.per==null)!=(result['per_purchase_limit']==null))throw const FormatException();
        return 'تم حفظ حدود العمليات.';
      });
    }
    Future<void> singlePurchase(bool enabled,{bool rearm=false})=>s.run(rearm?'إتاحة عملية شراء واحدة جديدة؟':enabled?'تقييد التفويض بعملية واحدة؟':'إلغاء شرط العملية الواحدة؟',
      'يبقى سقف التفويض وبقية الشروط سارية. قد تتأثر الأذونات السابقة.',()async{
      final result=_map(await call(MobileAction.familySinglePurchase,{'grant_id':grant,'enabled':enabled,'rearm':rearm}));
      if(result['enabled']!=enabled||result['consumed'] is! bool||result['available'] is! bool)throw const FormatException();
      return 'تم تحديث سياسة العملية الواحدة.';
    });
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(color:Theme.of(s.context).colorScheme.primaryContainer,child:Padding(padding:const EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[Text(g['merchant'] as String,style:Theme.of(s.context).textTheme.titleMedium),
        const Text('السقف الإجمالي'),Text(_sum(g['limit'],currency),style:Theme.of(s.context).textTheme.headlineSmall),
        Text('المستخدم ${_sum(g["used"],currency)}'),if(g['revoked']==true)const Text('التفويض ملغى')]))),
      _periodCards(s,periods,currency,editable?savePeriod:null),
      Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('حدود العمليات',style:Theme.of(s.context).textTheme.titleMedium),
        Text('الحد لكل عملية · ${_cap(purchase["per_purchase_limit"],currency)}'),
        Text('عدد عمليات اليوم · ${purchase["daily_used_count"]} من ${purchase["daily_purchase_count"]??"غير محدد"}'),
        if(purchase['daily_remaining_count']!=null)Text('العمليات المتبقية · ${purchase["daily_remaining_count"]}'),
        if(editable)OutlinedButton(onPressed:purchaseLimits,child:const Text('تعديل حدود العمليات')),
      ]))),
      Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('تفويض لشراء واحد',style:Theme.of(s.context).textTheme.titleMedium),
        Text(single['enabled']==true?(single['consumed']==true?'استُخدم التفويض':single['available']==true?'متاح لعملية واحدة':'يوجد حجز أو شراء قيد المعالجة'):'غير مقيّد بعملية واحدة'),
        if(editable)...[
          OutlinedButton(onPressed:()=>singlePurchase(single['enabled']!=true),child:Text(single['enabled']==true?'إلغاء التقييد':'تفعيل شراء واحد')),
          if(single['enabled']==true&&single['consumed']==true)FilledButton(onPressed:()=>singlePurchase(true,rearm:true),child:const Text('إعادة إتاحة عملية واحدة')),
        ],
      ]))),
    ]);
  });

class _PurchaseDialog extends StatefulWidget{
  final String currency;final Map policy;
  const _PurchaseDialog({required this.currency,required this.policy});
  @override State<_PurchaseDialog> createState()=>_PurchaseDialogState();
}
class _PurchaseDialogState extends State<_PurchaseDialog>{
  final form=GlobalKey<FormState>();
  late String per=widget.policy['per_purchase_limit']?.toString()??'', count=widget.policy['daily_purchase_count']?.toString()??'';
  @override Widget build(BuildContext context)=>AlertDialog(scrollable:true,title:const Text('حدود عمليات الشراء'),
    content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Text('اترك الحقل فارغًا لإلغاء الحد الإضافي، وليس لإلغاء السقف الكلي.'),
      TextFormField(initialValue:per,keyboardType:const TextInputType.numberWithOptions(decimal:true),
        decoration:InputDecoration(labelText:'مبلغ العملية · ${widget.currency}'),onChanged:(v)=>per=v.trim(),
        validator:(v)=>per.isNotEmpty&&parsePolicyCap(per)==null?'أدخل مبلغًا صالحًا':null),
      TextFormField(initialValue:count,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'عدد العمليات في اليوم'),
        onChanged:(v)=>count=v.trim(),validator:(v){final n=int.tryParse(count);return count.isNotEmpty&&(n==null||n<1||n>1000)?'أدخل عددًا من 1 إلى 1000':null;}),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
      FilledButton(onPressed:(){if(form.currentState!.validate())Navigator.pop(context,(per:per.isEmpty?null:parsePolicyCap(per),count:int.tryParse(count)));},child:const Text('مراجعة'))]);
}

Widget familyBudgetPeriods(FamilyCall call,int family,int scope)=>ToolPage(title:'الحدود المشتركة للأسرة',
  load:(_,__)=>call(MobileAction.budget,{'family_id':family,'scope_id':scope}),content:(s,d){
    if(d['enabled']!=true)return const Text('فعّل الميزانية المشتركة أولًا.');
    final currency=d['currency'] as String;
    return _periodCards(s,_map(d['periods']),currency,(key,cap)=>s.run('تعديل الحد ${limitKinds[key]} المشترك؟',
      '${_cap(cap,currency)} لجميع الأعضاء.',()async{
      final result=_map(await call(MobileAction.familyBudgetPeriods,{'family_id':family,'scope_id':scope,'limits':{key:cap}}));
      if(result['enabled']!=true||result['currency']!=currency||!_map(_map(result['periods'])[key]).containsKey('limit'))throw const FormatException();
      return 'تم تحديث الحد المشترك.';
    }));
  });

Map limitRequestSnapshot(dynamic raw,int grant){
  final r=_map(raw);
  if(r['grant_id']!=grant||!limitKinds.containsKey(r['kind'])||!limitStates.containsKey(r['state']))throw const FormatException();
  _id(r['id']);final old=_finite(r['old_limit']),proposed=_finite(r['requested_limit']);
  if(old<=0||proposed<=old||r['currency'] is! String)throw const FormatException();
  return r;
}
Widget familyLimitRequests(FamilyCall call,int family,int grant,bool owner)=>ToolPage(title:'طلبات رفع السقف',
  load:(_,cursor)async=> (grant:await _grant(call,family,grant),list:await call(MobileAction.familyLimitRequests,{if(cursor!=null)'before_id':cursor})),
  content:(s,d){
    final g=d.grant as Map, list=_map(d.list), currency=g['currency'] as String;
    final caps=<String,num>{if(g['limit'] is num&&g['limit']>0)'total':g['limit'] as num,
      for(final key in periodKeys)if(g['periods'] is Map&&g['periods'][key] is Map&&g['periods'][key]['limit'] is num&&g['periods'][key]['limit']>0)
        key:g['periods'][key]['limit'] as num};
    Future<void> request()async{
      final draft=await showDialog<({String kind,num value,String reason})>(context:s.context,builder:(_)=>_LimitDialog(currency:currency,caps:caps));
      if(draft==null||!s.mounted)return;
      await s.run('إرسال طلب رفع السقف؟','${limitKinds[draft.kind]} · ${_sum(draft.value,currency)}\n${draft.reason}\nلا يتغير السقف إلا بعد الموافقة.',()async{
        final r=limitRequestSnapshot(await call(MobileAction.familyLimitSubmit,{'grant_id':grant,'kind':draft.kind,'proposed':draft.value,'reason':draft.reason}),grant);
        if(r['kind']!=draft.kind||r['state']!='pending')throw const FormatException();
        return 'أُرسل الطلب للمراجعة.';
      });
    }
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(g['merchant'] as String,style:Theme.of(s.context).textTheme.titleMedium),
      if(!owner&&g['revoked']==false&&caps.isNotEmpty)FilledButton.icon(onPressed:request,icon:const Icon(Icons.trending_up),label:const Text('طلب رفع سقف')),
      s.rows(records(list['rows']).where((r)=>r['grant_id']==grant).toList(),(s,raw){
        final r=limitRequestSnapshot(raw,grant),id=_id(r['id']);
        Future<void> decide(bool accept)=>s.run(accept?'اعتماد رفع السقف؟':'رفض الطلب؟',
          '${r["member"]} · ${limitKinds[r["kind"]]}\n${_sum(r["old_limit"],currency)} ← ${_sum(r["requested_limit"],currency)}',()async{
            final result=limitRequestSnapshot(await call(MobileAction.familyLimitDecide,{'request_id':id,'accept':accept}),grant);
            if(result['id']!=id||result['state']!=(accept?'approved':'rejected'))throw const FormatException();
            return accept?'تم اعتماد الطلب والسقف الجديد.':'تم رفض الطلب.';
          });
        return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          info('السقف ${limitKinds[r["kind"]]} · ${limitStates[r["state"]]}','${r["member"]} · ${r["merchant"]}'),
          Text('الحالي ${_sum(r["old_limit"],currency)}'),Text('المطلوب ${_sum(r["requested_limit"],currency)}',style:Theme.of(s.context).textTheme.titleLarge),
          if(r['reason'] is String&&r['reason']!='')Text('السبب · ${r["reason"]}'),Text('انتهاء الطلب · ${r["expires_at"]} UTC'),
          if(r['state']=='pending')Wrap(spacing:8,children:[
            if(owner)...[FilledButton(onPressed:()=>decide(true),child:const Text('قبول')),option('رفض',()=>decide(false))],
            if(!owner)option('سحب الطلب',()=>s.run('سحب طلب رفع السقف؟','${limitKinds[r["kind"]]} · ${r["requested_limit"]} $currency',()async{
              final result=limitRequestSnapshot(await call(MobileAction.familyLimitWithdraw,{'request_id':id}),grant);
              if(result['id']!=id||result['state']!='withdrawn')throw const FormatException();return 'تم سحب الطلب.';
            })),
          ]),
        ]);
      },next:list['next_before_id'],empty:'لا توجد طلبات لهذا التفويض في الصفحة الحالية.'),
    ]);
  });

class _LimitDialog extends StatefulWidget{
  final String currency;final Map<String,num> caps;
  const _LimitDialog({required this.currency,required this.caps});
  @override State<_LimitDialog> createState()=>_LimitDialogState();
}
class _LimitDialogState extends State<_LimitDialog>{
  final form=GlobalKey<FormState>();late String kind=widget.caps.keys.first;String value='',reason='';
  @override Widget build(BuildContext context)=>AlertDialog(scrollable:true,title:const Text('طلب زيادة السقف'),
    content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
      DropdownButtonFormField<String>(initialValue:kind,isExpanded:true,decoration:const InputDecoration(labelText:'نوع السقف'),
        items:[for(final key in widget.caps.keys)DropdownMenuItem(value:key,child:Text(limitKinds[key]!))],onChanged:(v){if(v!=null)setState(()=>kind=v);}),
      Text('الحالي ${_sum(widget.caps[kind],widget.currency)}'),
      TextFormField(keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:'السقف الجديد · ${widget.currency}'),
        onChanged:(v)=>value=v,validator:(_){final parsed=parsePolicyCap(value);return parsed==null||parsed<=widget.caps[kind]!? 'أدخل قيمة أعلى من السقف الحالي':null;}),
      TextFormField(maxLength:240,maxLines:2,decoration:const InputDecoration(labelText:'سبب الطلب (اختياري)'),onChanged:(v)=>reason=v.trim()),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),FilledButton(onPressed:(){
      if(form.currentState!.validate())Navigator.pop(context,(kind:kind,value:parsePolicyCap(value)!,reason:reason));},child:const Text('مراجعة'))]);
}

String reportDate(DateTime value)=>'${value.year.toString().padLeft(4,'0')}-${value.month.toString().padLeft(2,'0')}-${value.day.toString().padLeft(2,'0')}';
bool validReportRange(DateTime start,DateTime end){
  final a=DateTime.utc(start.year,start.month,start.day),b=DateTime.utc(end.year,end.month,end.day);
  return !b.isBefore(a)&&b.difference(a).inDays<=365;
}
class FamilyReportPicker extends StatefulWidget{
  final FamilyCall call;final int family;final String name;final int? member;
  const FamilyReportPicker({super.key,required this.call,required this.family,required this.name,this.member});
  @override State<FamilyReportPicker> createState()=>_FamilyReportPickerState();
}
class _FamilyReportPickerState extends State<FamilyReportPicker>{
  final now=DateTime.now().toUtc();
  late DateTimeRange selected=DateTimeRange(start:DateTime(now.year,now.month,1),end:DateTime(now.year,now.month,now.day));
  String? error;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('تقرير إنفاق الأسرة')),
    body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
      Text(widget.name,style:Theme.of(context).textTheme.headlineSmall),
      const Text('حدد فترة إنشاء عمليات الإنفاق بتوقيت UTC. الحد الأقصى 366 يومًا. تُعرض العملات منفصلة.'),
      const SizedBox(height:12),Card(child:ListTile(leading:const Icon(Icons.date_range_outlined),
        title:Text('${reportDate(selected.start)} — ${reportDate(selected.end)}'),subtitle:const Text('فترة التقرير'),trailing:const Icon(Icons.edit_outlined),onTap:()async{
          final range=await showDateRangePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime(now.year,now.month,now.day),initialDateRange:selected);
          if(!mounted||range==null)return;
          if(!validReportRange(range.start,range.end)){setState(()=>error='اختر فترة لا تتجاوز 366 يومًا.');return;}
          setState((){selected=range;error=null;});
        })),
      if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
      const SizedBox(height:12),FilledButton.icon(icon:const Icon(Icons.bar_chart),label:const Text('عرض التقرير'),onPressed:()=>Navigator.push(context,
        MaterialPageRoute(builder:(_)=>familyReportPage(widget.call,widget.family,selected,member:widget.member)))),
    ])));
}

/// Keep the report's server-defined basis and currencies explicit.
Widget familyReportPage(FamilyCall call,int family,DateTimeRange range,{int? member}){
  final start=reportDate(range.start),end=reportDate(range.end);
  final filters={'family_id':family,'start_date':start,'end_date':end,if(member!=null)'membership_id':member};
  return ToolPage(title:'تقرير الإنفاق',load:(_,cursor)async{
    if(!validReportRange(range.start,range.end))throw const FormatException();
    final d=_map(await call(MobileAction.familyReport,{...filters,if(cursor!=null)'before_id':cursor}));
    if(d['timezone']!='UTC'||d['start_date']!=start||d['end_date']!=end||d['basis']!='reservation_created_at_current_state'||d['product_filter']!='whole_order')throw const FormatException();
    return d;
  },content:(s,d){
    Widget bucket(Map r,{String? title}){
      final currency=r['currency'] as String;
      return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(title??currency,style:Theme.of(s.context).textTheme.titleMedium),const SizedBox(height:8),
        const Text('صافي الإنفاق المرحّل'),Text(_sum(r['posted_net'],currency),style:Theme.of(s.context).textTheme.headlineSmall),
        Text('المشتريات المرحلة ${_sum(r["posted_gross"],currency)} · ${r["posted_count"]} عملية'),
        Text('المبالغ المستردة ${_sum(r["posted_credit"],currency)}'),
        Text('المحجوز ${_sum(r["reserved_amount"],currency)} · ${r["reserved_count"]} عملية'),
        Text('المحرر ${_sum(r["released_amount"],currency)} · ${r["released_count"]} عملية'),
      ])));
    }
    final currencies=records(d['currencies']),members=records(d['members']),merchants=records(d['merchants']);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text('$start — $end · UTC',style:Theme.of(s.context).textTheme.titleMedium),
      const Text('حسب تاريخ إنشاء الحجز وحالته الحالية، وليس حسب تاريخ الدفع. الإجماليات لكل الفترة، وليست للصفحة الحالية فقط.'),
      if(currencies.isEmpty)const Text('لا توجد عمليات في هذه الفترة.'),
      for(final row in currencies)bucket(row),
      if(members.isNotEmpty)ExpansionTile(title:const Text('حسب أفراد الأسرة'),children:[for(final row in members)bucket(row,title:row['member'] as String)]),
      if(merchants.isNotEmpty)ExpansionTile(title:const Text('حسب المتجر'),children:[for(final row in merchants)bucket(row,title:row['merchant'] as String)]),
      Text('تفاصيل العمليات',style:Theme.of(s.context).textTheme.titleMedium),
      s.rows(records(d['rows']),(s,r){
        final currency=r['currency'] as String;
        return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          info(r['reference'] as String,'${r["member"]} · ${r["merchant"]}\n${r["created_at"]} UTC'),
          Text('${const {"posted":"مرحّل","reserved":"محجوز","released":"محرّر"}[r["state"]]??"للمراجعة"} · ${_sum(r["amount"],currency)}'),
          Text('المسترد ${_sum(r["credited_amount"],currency)} · صافي الالتزام ${_sum(r["net_commitment"],currency)}'),
          for(final product in records(r['products']))Text('• ${product["name"]}'),
        ]);
      },next:d['next_before_id'],empty:'لا توجد عمليات في هذه الصفحة.'),
    ]);
  });
}
