import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import '../auth/identity_page.dart';
import 'odoo_discuss.dart';
import 'mobile_tools.dart';

const accountLabels={'pending':'بانتظار الموافقة','active':'نشط','suspended':'معلّق',
  'withdrawn':'مسحوب','rejected':'مرفوض','closed':'مغلق','declined':'مرفوض','removed':'تمت الإزالة'};

const _activities = {'':'جميع الأنشطة','grocery':'بقالة وغذاء','retail':'تجزئة',
  'wholesale':'جملة','restaurant':'مطعم','services':'خدمات','other':'أخرى'};

Widget storeDirectory(OdooDiscuss api, {bool embedded = false, GlobalKey<ToolState>? toolKey}) => _StoreDirectory(api, embedded: embedded, toolKey: toolKey);

class _StoreDirectory extends StatefulWidget {
  final OdooDiscuss api;
  final bool embedded;
  final GlobalKey<ToolState>? toolKey;
  const _StoreDirectory(this.api, {this.embedded = false, this.toolKey});
  @override
  State<_StoreDirectory> createState() => _StoreDirectoryState();
}

class _StoreDirectoryState extends State<_StoreDirectory> {
  String activity = '', city = '';
  @override
  Widget build(BuildContext context) => ToolPage(key:widget.toolKey,title:'دليل المتاجر',search:'اسم المتجر',embedded:widget.embedded,
    load:(query,cursor)=>widget.api.mobile(MobileAction.directory,{'query':query,
      'after_id':cursor??0,if(activity.isNotEmpty)'activity':activity,if(city.isNotEmpty)'city':city}),
    header:(s)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(margin:const EdgeInsets.only(bottom:8),child:ExpansionTile(
        leading:const Icon(Icons.tune),title:const Text('تصفية المتاجر'),
        subtitle:Text([_activities[activity]!,if(city.isNotEmpty)city].join(' · ')),
        childrenPadding:const EdgeInsets.fromLTRB(12,0,12,12),
        children:[
          DropdownButtonFormField<String>(
            key:ValueKey(activity),initialValue:activity,isExpanded:true,decoration:const InputDecoration(labelText:'النشاط التجاري'),
            items:[for(final a in _activities.entries)DropdownMenuItem(value:a.key,child:Text(a.value))],
            onChanged:s.busy?null:(value){
              setState(()=>activity=value??'');s.reload(term:s.query);
            }),
          const SizedBox(height:8),
          OutlinedButton.icon(icon:const Icon(Icons.location_city_outlined),
            label:Text(city.isEmpty?'تحديد المدينة':city),onPressed:s.busy?null:()async{
              final value=await ask(context,'اسم المدينة');
              if(value==null||!mounted||!s.mounted||s.busy)return;
              setState(()=>city=value);s.reload(term:s.query);
            }),
          if(activity.isNotEmpty||city.isNotEmpty)
            TextButton(onPressed:s.busy?null:(){
              setState((){city='';activity='';});s.reload(term:s.query);
            },child:const Text('مسح الفلاتر')),
        ],
      )),
      if(!widget.embedded)OutlinedButton.icon(icon:const Icon(Icons.receipt_long_outlined),label:const Text('طلبات حساباتي'),
        onPressed:s.busy?null:()=>s.open(accountRequests(widget.api))),
      if(s.notice!=null&&s.data==null)OutlinedButton.icon(
        icon:const Icon(Icons.verified_user_outlined),label:const Text('مراجعة توثيق رقم الجوال'),
        onPressed:s.busy?null:()=>s.open(IdentityPage.forApi(widget.api))),
    ]),
    content:(s,data)=>s.rows(records(data['rows']),(s,r)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        CircleAvatar(backgroundColor:Theme.of(context).colorScheme.primaryContainer,
          child:const Icon(Icons.storefront_outlined)),
        const SizedBox(width:10),
        Expanded(child:info(r['name'] as String,
          [if(_activities.containsKey(r['activity']))_activities[r['activity']],
            r['city'],r['country']].whereType<String>().join(' · '))),
      ]),
      const SizedBox(height:10),
      FilledButton.tonalIcon(icon:const Icon(Icons.person_add_alt),label:const Text('طلب فتح حساب'),
        onPressed:()=>s.run('إرسال طلب إلى ${r["name"]}؟','يفتح الحساب بعد موافقة المتجر.',()async{
          final a=await widget.api.mobile(MobileAction.request,{'company_id':r['id']});
          if(a['company_id']!=r['id']||!accountLabels.containsKey(a['state']))throw const FormatException();
          return 'حالة حسابك لدى ${r["name"]} · ${accountLabels[a["state"]]}';
        })),
    ]),next:data['next_after_id'],empty:'لا توجد متاجر تطابق البحث أو الفلاتر الحالية.'));
}

Widget accountRequests(OdooDiscuss api,{int? company})=>_AccountRequests(api,company);
class _AccountRequests extends StatefulWidget {
  final OdooDiscuss api;
  final int? company;
  const _AccountRequests(this.api,this.company);
  @override
  State<_AccountRequests> createState()=>_AccountRequestsState();
}

class _AccountRequestsState extends State<_AccountRequests> {
  String filter='pending';
  static const filters={'':'كل الحسابات','pending':'بانتظار الموافقة','active':'نشطة',
    'suspended':'معلّقة','rejected':'مرفوضة','withdrawn':'مسحوبة','closed':'مغلقة'};
  @override
  Widget build(BuildContext context){
    final company=widget.company;
    return ToolPage(title:company==null?'طلبات حساباتي':'طلبات العملاء',
      search:company==null?'بحث باسم المتجر':'بحث باسم العميل',
      load:(query,cursor)=>widget.api.mobile(MobileAction.accounts,{
        if(filter.isNotEmpty)'state':filter,'query':query,
        if(company!=null)'company_id':company,if(cursor!=null)'before_id':cursor}),
      header:(s)=>Padding(padding:const EdgeInsets.only(bottom:8),child:DropdownButtonFormField<String>(
        initialValue:filter,isExpanded:true,decoration:const InputDecoration(labelText:'حالة الحساب'),
        items:[for(final f in filters.entries)DropdownMenuItem(value:f.key,child:Text(f.value))],
        onChanged:s.busy?null:(value){setState(()=>filter=value??'');s.reload(term:s.query);})),
      content:(s,data)=>s.rows(records(data['rows']),(s,r){
        final own=r['origin']==(company==null?'customer':'merchant');
        final name=company==null?r['merchant']:r['customer']??'دعوة رقم ${r["id"]}';
        final choices=own?{'withdraw':'سحب الطلب'}:{'accept':'قبول','reject':'رفض'};
        final pending=r['state']=='pending';
        return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text('$name',style:const TextStyle(fontSize:15,fontWeight:FontWeight.w800))),
            ScreenPill(accountLabels[r['state']]??'قيد التحقق',
              color:r['state']=='active'?const Color(0xff117257):pending?const Color(0xff986200):const Color(0xff64748b))]),
          if(pending)Padding(padding:const EdgeInsets.only(top:6),child:Text(own?'بانتظار الطرف الآخر':'بحاجة إلى قرارك')),
          if(pending&&(company==null||r['company_id']==company))
            Padding(padding:const EdgeInsets.only(top:8),child:Wrap(spacing:6,runSpacing:4,children:[
              for(final a in choices.entries)option(a.value,()=>s.run(a.value,'$name · ${a.value} طلب ربط الحساب؟',()async{
                final result=await widget.api.mobile(MobileAction.accountDecision,{'account_id':r['id'],'revision':r['revision'],
                  'action':a.key,if(company!=null)'company_id':company});
                if(result['id']!=r['id']||result['state']!={'accept':'active','reject':'rejected','withdraw':'withdrawn'}[a.key])throw const FormatException();
                return 'حُدّثت حالة الطلب.';
              }))
            ])),
        ]);
      },next:data['next_before_id'],empty:'لا توجد حسابات في هذه الحالة.'));
  }
}

Widget creditAccounts(OdooDiscuss api)=>ToolPage(title:'ائتماني لدى المتاجر',
  load:(_,cursor)=>api.mobile(MobileAction.policies),
  content:(s,data)=>s.rows(records(data),(s,r)=>ListTile(
    leading:const Icon(Icons.account_balance_wallet_outlined),title:Text(r['company_name'] as String),
    subtitle:Text(r['policy_name'] as String),trailing:const Icon(Icons.chevron_left),
    onTap:()=>s.open(creditDetails(api,r))),empty:'لا توجد سياسة ائتمان مفعّلة لحسابك.'));

Widget creditDetails(OdooDiscuss api,Map policy){
  final scope={'assignment_id':policy['assignment_id']};
  return ToolPage(title:policy['company_name'] as String,load:(_,cursor)=>api.mobile(MobileAction.dashboard,scope),
    content:(s,d){
      if(d['assignment_id']!=scope['assignment_id']||d['authorization']!=false)throw const FormatException();
      final rounding=num.parse(d['rounding'].toString());
      if(!rounding.isFinite||rounding<=0)throw const FormatException();
      String money(dynamic units){
        if(units is! int)return 'غير متاح';
        final digits=rounding.toString().split('.');
        final precision=digits.length==2?digits.last.length:0;
        return '${amount(num.parse((units*rounding).toStringAsFixed(precision)))} ${d["currency"]}';
      }
      final percent=d['utilization_bps'];
      final valid=d['status']=='estimated';
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Card(color:Theme.of(s.context).colorScheme.primaryContainer,child:Padding(
          padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(valid?'المتبقي التقديري':'الائتمان يحتاج مراجعة'),
            if(valid)Text(money(d['remaining_units']),style:Theme.of(s.context).textTheme.headlineSmall),
            if(percent is int)...[const SizedBox(height:12),
              LinearProgressIndicator(value:(percent/10000).clamp(0.0,1.0).toDouble(),minHeight:8),
              Text('الاستخدام ${amount(percent/100)}٪')],
            Text('المستخدم ${money(d["exposure_units"])} من ${money(d["limit_units"])}'),
          ]))),
        const Text('المجموعات تشترك في حد واحد. يتحقق المتجر من الأهلية عند تأكيد الشراء.'),
        s.rows(records(d['groups']),(s,g)=>info(g['name'] as String,
          'حد التوقف ${amount((g["stop_bps"] as num)/100)}٪ · المتاح التقديري ${money(g["single_group_capacity_units"])}')),
        option('تغيير مجموعة صنف',()=>s.open(creditProducts(api,policy))),
        option('طلبات تغيير الأولوية',()=>s.open(creditHistory(api,policy,false))),
        option('تنبيهات الاستخدام',()=>s.open(creditHistory(api,policy,true))),
      ]);
    });
}

Widget creditProducts(OdooDiscuss api,Map policy)=>ToolPage(title:'طلب تغيير الأولوية',
  load:(_,cursor)=>api.mobile(MobileAction.products,{'assignment_id':policy['assignment_id'],'after_id':cursor??0,'limit':25}),
  content:(s,d){
    final groups=records(policy['groups']),products=records(d);
    return s.rows(products,(s,p)=>info(p['name'] as String,'اختر المجموعة المطلوبة',actions:[
      for(final g in groups)if(g['id']!=p['group_id'])option(g['name'] as String,()=>s.run(
        'طلب تغيير المجموعة','${p["name"]} ← ${g["name"]}. يتطلب التغيير موافقة المتجر.',()async{
          final result=await api.mobile(MobileAction.transfer,{'assignment_id':policy['assignment_id'],
            'product_id':p['id'],'target_group_id':g['id']});
          if(result['request_id'] is! int)throw const FormatException();
          return 'أُرسل الطلب للمراجعة.';
        }))
    ]),next:products.length==25?products.last['id']:null);
  });

Widget creditHistory(OdooDiscuss api,Map policy,bool alerts)=>ToolPage(
  title:alerts?'تنبيهات الاستخدام':'طلبات تغيير الأولوية',
  load:(_,cursor)=>api.mobile(alerts?MobileAction.alerts:MobileAction.requests,
    {'assignment_id':policy['assignment_id'],if(alerts)'before_id':cursor??0}),
  content:(s,data){
    final rows=records(data);
    return s.rows(rows,(s,r)=>alerts
      ?info('وصل الاستخدام إلى ${amount((r["threshold_bps"] as num)/100)}٪','${r["created_at"]} UTC')
      :info('صنف رقم ${r["product_id"]}',const {'pending':'قيد المراجعة','accepted':'مقبول','rejected':'مرفوض'}[r['state']]??'قيد التحقق'),
      next:alerts&&rows.length==50?rows.last['id']:null);
  });

Widget businessVouchers(OdooDiscuss api,int company)=>ToolPage(title:'سندات المنشآت',
  load:(_,cursor)=>api.mobile(MobileAction.businessVouchers,
    {'company_id':company,if(cursor!=null)'before_id':cursor}),
  content:(s,d)=>s.rows(records(d['rows']),(s,r){
    if(r['payer_id']!=company&&r['payee_id']!=company)throw const FormatException();
    const states={'pending':'قيد المراجعة','recipient_recorded':'سجّل المستلم الدفعة','accepted':'مقبول',
      'rejected':'مرفوض','withdrawn':'مسحوب','cancelled':'ملغى'};
    const payments={'linked':'مسجّلة','unlinked':'لم تسجّل','cancelled':'ملغاة','reversed':'معكوسة'};
    return info('سند ${r["own_kind"]=="receipt"?"قبض":"صرف"} رقم ${r["id"]} · ${states[r["state"]]??"للمراجعة"}',
      'من ${r["payer"]} إلى ${r["payee"]}\n${amount(r["amount"] as num)} ${r["currency"]} · ${r["payment_date"]}\n'
      'دفعة منشأتي · ${payments[r["own_payment_status"]]??"تحتاج مراجعة"}\n'
      'دفعة الطرف الآخر · ${payments[r["other_payment_status"]]??"تحتاج مراجعة"}');
  },next:d['next_before_id']));
