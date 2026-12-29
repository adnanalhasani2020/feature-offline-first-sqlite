import 'package:flutter/material.dart';
import 'account_tools.dart' show accountLabels, storeDirectory;
import '../ui/screen_parts.dart';
import 'mobile_tools.dart';
import 'family_external.dart';
import 'family_policy.dart';
import 'merchant_chat.dart';
import 'odoo_discuss.dart';
import '../auth/identity_page.dart';
import 'remote_catalog_panel.dart' show parseOdooQuantity;

Widget familyPage(OdooDiscuss api)=>ToolPage(title:'أسري',load:(_,cursor)=>api.mobile(MobileAction.families),
  header:(s)=>s.notice==null||s.data!=null?const SizedBox.shrink():Card(child:ListTile(
    leading:const Icon(Icons.verified_user_outlined),
    title:const Text('توثيق الحساب الحالي'),
    subtitle:const Text('إن لم يكن رقمك موثقًا، اربطه بحسابك نفسه مرة واحدة. لا تحتاج إلى حساب جديد.'),
    onTap:s.busy?null:()=>s.open(IdentityPage.forApi(api)))),
  content:(s,d){
    final owned=records(d['owned']),joined=records(d['memberships']);
    final activeFamilies=owned.where((f)=>f['archived']==false).toList();
    final pending=joined.where((m)=>m['state']=='pending').length;
    Future<void> change(MobileAction op,Params p,String label,String name)=>s.run(label,name,()async{
      if(await api.mobile(op,p)!=true)throw const FormatException();
      return 'حُدّثت العضوية.';
    });
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(child:Padding(padding:const EdgeInsets.all(14),child:Row(children:[
        CircleAvatar(backgroundColor:Theme.of(s.context).colorScheme.primaryContainer,child:const Icon(Icons.family_restroom)),
        const SizedBox(width:10),Expanded(child:info('إدارة الأسر','${activeFamilies.length} أسرة تديرها · $pending دعوات تنتظر ردك')),
      ]))),
      if(activeFamilies.isEmpty&&joined.isEmpty)const ScreenNotice('أنشئ أسرة باسم تختاره، ثم ادعُ أفرادها برقم جوال مسجل وموثق.'),
      FilledButton.icon(icon:const Icon(Icons.group_add_outlined),label:Text(activeFamilies.isEmpty?'إنشاء أسرة':'إنشاء أسرة أخرى'),onPressed:()async{
        final name=await ask(s.context,'اسم الأسرة');
        if(name!=null)await s.run('إنشاء أسرة',name,()async{
          final value=await api.mobile(MobileAction.createFamily,{'name':name});
          if(value['id'] is! int)throw const FormatException();
          return 'تم إنشاء الأسرة.';
        });
      }),
      OutlinedButton.icon(icon:const Icon(Icons.forum_outlined),label:const Text('محادثات الأسرة'),onPressed:()=>s.open(MerchantChatDirectory(service:FamilyChatAdapter(api),familyMode:true))),
      if(joined.isNotEmpty)const ScreenSection('عضوياتي ودعواتي'),
      if(joined.isNotEmpty)s.rows(joined,(state,m)=>info(m['family'] as String,
        '${m["owner"]} · ${accountLabels[m["state"]]??"قيد المراجعة"}',actions:[
          if(m['state']=='pending')for(final accept in [true,false])
            option(accept?'قبول الدعوة':'رفض الدعوة',()=>change(MobileAction.respond,
              {'membership_id':m['id'],'accept':accept},accept?'قبول الدعوة':'رفض الدعوة',m['family'] as String)),
          if(m['state']=='active')option('صلاحياتي',()=>s.open(grantList(api,m['family_id'] as int,m,false))),
          if(m['state']=='active')option('تقرير إنفاقي',()=>s.open(FamilyReportPicker(call:api.mobile,family:m['family_id'] as int,name:m['family'] as String,member:m['id'] as int))),
        ])),
      if(activeFamilies.isNotEmpty)const ScreenSection('الأسر التي أديرها'),
      for(final f in activeFamilies) Card(
        key:ValueKey('family-${f['id']}'), clipBehavior:Clip.antiAlias,
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        ListTile(tileColor:Theme.of(s.context).colorScheme.primaryContainer,
          leading:const CircleAvatar(child:Icon(Icons.family_restroom)),
          title:Text(f['name'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),
          subtitle:Text('${records(f["members"]).where((m)=>m["state"]=="active").length} عضو نشط')),
        Padding(padding:const EdgeInsets.all(12),child:Wrap(spacing:8,runSpacing:6,children:[
          option('دعوة عضو',()async{
            final phone=await ask(s.context,'جوال مسجّل بمفتاح الدولة',hint:'+967…');
            if(phone!=null)await s.run('إرسال دعوة إلى أسرة ${f["name"]}',phone,()async{
              final value=await api.mobile(MobileAction.invite,{'family_id':f['id'],'phone':phone});
              if(value['error']=='invite_rate_limited')return 'بلغت حد الدعوات. حاول لاحقًا.';
              if(value['id'] is! int)return 'تعذّرت الدعوة. تحقق من تسجيل الرقم.';
              return 'أُرسلت الدعوة.';
            });
          }),
          option('ميزانية الأسرة',()=>s.open(scopes(api,f['id'] as int,null))),
          option('تقرير الإنفاق',()=>s.open(FamilyReportPicker(call:api.mobile,family:f['id'] as int,name:f['name'] as String))),
        ])),
        const Divider(height:1),
        ExpansionTile(key:PageStorageKey('family-members-${f['id']}'),
          leading:const Icon(Icons.groups_outlined), title:const Text('الأفراد والصلاحيات'),
          childrenPadding:const EdgeInsets.all(10),children:[
        if(records(f['members']).isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('ادعُ عضوًا برقم جواله المسجّل.')),
        for(final m in records(f['members'])) Padding(padding:const EdgeInsets.only(bottom:10),
          child: Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const CircleAvatar(child:Icon(Icons.person_outline)),
          const SizedBox(width:8),
          Expanded(child:info(m['name'] as String,
          accountLabels[m['state']]??'غير متاح',actions:[
            if(m['state']=='active')option('صلاحيات الشراء',()=>s.open(grantList(api,f['id'] as int,m,true))),
            if(['active','suspended'].contains(m['state']))option(m['state']=='active'?'تعليق':'استئناف',
              ()=>change(MobileAction.suspend,{'membership_id':m['id'],'suspended':m['state']=='active'},
                m['state']=='active'?'تعليق العضوية':'استئناف العضوية',m['name'] as String)),
            if(['active','suspended','pending'].contains(m['state']))option('إزالة',()=>change(MobileAction.remove,
              {'membership_id':m['id']},'إزالة من الأسرة',m['name'] as String)),
          ])),
          ])),
        ]),
      ])),
    ]);
  });

Widget grantList(OdooDiscuss api,int family,Map member,bool owner)=>ToolPage(
  title:owner?'تفويضات ${member["name"]}':'تفويضاتي',
  load:(_,cursor)=>api.mobile(MobileAction.grants,{'family_id':family}),
  content:(s,d)=>Column(children:[
    if(owner)option('تحديد المتجر والصلاحيات',()=>s.open(scopes(api,family,member))),
    s.rows(records(d).where((g)=>g['membership_id']==member['id']).toList(),(state,g)=>
      info(g['merchant'] as String,g['revoked']==true?'ملغى':
        'السقف ${g["limit"]} · المستخدم ${g["used"]??"غير متاح"} ${g["currency"]}\n'
        '${g["starts_at"]} — ${g["ends_at"]} UTC\n'
        '${const {"all":"كل الأصناف","allow":"أصناف مسموحة فقط","deny":"باستثناء الأصناف المحجوبة"}[g["mode"]]??""}'
        '${g["require_purchase_approval"]==true?" · يلزم إذن الشراء":""}',
        actions:[
          option('حدود التفويض',()=>s.open(familyGrantPolicy(api.mobile,family,g['id'] as int,owner))),
          option('طلبات رفع السقف',()=>s.open(familyLimitRequests(api.mobile,family,g['id'] as int,owner))),
          option('سجل الإنفاق',()=>s.open(familySpendHistory(api.mobile,g['id'] as int))),
          option('أذونات الشراء',()=>s.open(familyPurchaseApprovals(api.mobile,g['id'] as int,owner))),
          if(owner&&g['revoked']==false)...[
            option('صلاحيات الشركاء',()=>s.open(familyPartnerSettings(api.mobile,g['id'] as int,g['merchant'] as String))),
            if(g['require_purchase_approval'] is bool)
              option(g['require_purchase_approval']==true?'إلغاء شرط الإذن':'اشتراط إذن الشراء',()=>s.run(
                'تغيير سياسة إذن الشراء؟',g['require_purchase_approval']==true?'لن يُشترط إذن جديد لكل شراء وفق شروط التفويض الأخرى.':'يحتاج كل شراء إلى موافقة رب الأسرة.',()async{
                  if(await api.mobile(MobileAction.familyApprovalPolicy,{'grant_id':g['id'],'required':g['require_purchase_approval']!=true})!=true)throw const FormatException();
                  return 'حُدّث شرط إذن الشراء.';
                })),
          ],
          if(!owner&&g['revoked']==false)...[
            option('تصفح الشركاء',()=>s.open(familyPartners(api.mobile,g['id'] as int,g['merchant'] as String))),
            option('طلبات الشركاء',()=>s.open(familyPartnerRequests(api.mobile,g['id'] as int))),
          ],
          if(owner&&g['revoked']==false)option('إلغاء التفويض',()=>s.run('إلغاء التفويض',
          '${member["name"]} · ${g["merchant"]}',()async{
            if(await api.mobile(MobileAction.revoke,{'grant_id':g['id']})!=true)throw const FormatException();
            return 'أُلغي التفويض.';
          }))]),empty:'لا توجد تفويضات.'),
  ]));

Widget scopes(OdooDiscuss api,int family,Map? member)=>ToolPage(title:'المتاجر المعتمدة',
  header:(s)=>s.data is List&&(s.data as List).isEmpty?OutlinedButton.icon(icon:const Icon(Icons.storefront_outlined),label:const Text('البحث عن متجر'),onPressed:s.busy?null:()=>s.open(storeDirectory(api))):const SizedBox.shrink(),
  load:(_,cursor)=>api.mobile(MobileAction.scopes,{'family_id':family}),
  content:(s,d)=>s.rows(records(d),(s,r)=>ListTile(title:Text(r['merchant'] as String),
    subtitle:Text(r['currency'] as String),trailing:const Icon(Icons.chevron_left),
    onTap:()=>s.open(member==null?budget(api,family,r):GrantEditor(api:api,family:family,member:member,store:r))),
    empty:'لا توجد متاجر معتمدة لتفويض الأسرة. افتح حسابًا لدى متجر وانتظر الموافقة أولًا.'));

Widget budget(OdooDiscuss api,int family,Map store){
  final fields={'family_id':family,'scope_id':store['id']};
  return ToolPage(title:store['merchant'] as String,load:(_,cursor)=>api.mobile(MobileAction.budget,fields),
    content:(s,d)=>info('ميزانية الأسرة المشتركة',d['enabled']==true?
      'السقف ${d["limit"]} · المستخدم ${d["used"]} · المتبقي ${d["remaining"]} ${d["currency"]}':'لم تحدد ميزانية مشتركة.',
      actions:[
        if(d['enabled']==true)option('الحدود اليومية والأسبوعية والشهرية',()=>s.open(familyBudgetPeriods(api.mobile,family,store['id'] as int))),
        option('تحديد السقف',()async{
        final input=await ask(s.context,'سقف الأسرة · ${store["currency"]}',number:true);
        if(input==null)return;
        final value=parseOdooQuantity(input,6,maximum:1e12);
        if(value==null){await s.reload(message:'أدخل مبلغًا موجبًا صالحًا.');return;}
        await s.run('تعيين سقف مشترك لجميع الأعضاء','${store["merchant"]} · $value ${store["currency"]}',()async{
          final result=await api.mobile(MobileAction.setBudget,{...fields,'limit':value});
          if(result['enabled']!=true)throw const FormatException();
          return 'تم تحديث السقف.';
        });
      })]));
}

class GrantEditor extends StatefulWidget{
  final OdooDiscuss api;
  final int family;
  final Map member,store;
  const GrantEditor({super.key,required this.api,required this.family,required this.member,required this.store});
  @override
  State<GrantEditor> createState()=>_GrantEditorState();
}
class _GrantEditorState extends State<GrantEditor>{
  static const modes={'allow':'السماح بالمحدد فقط','deny':'حجب المحدد والسماح بالباقي','all':'كل الأصناف'};
  String mode='allow',input='',query='';
  DateTimeRange? period;
  final selected=<int,String>{};
  List<Map> products=[];
  bool busy=false,saving=false;
  int? more;
  String? notice;
  @override
  void initState(){super.initState();load();}
  String utc(DateTime d)=>d.toUtc().toIso8601String().substring(0,19).replaceFirst('T',' ');
  Future<void> load({int offset=0})async{
    if(busy)return;
    setState((){busy=true;notice=null;products=[];more=null;});
    try{
      final result=await widget.api.mobile(MobileAction.familyItems,{'family_id':widget.family,
        'scope_id':widget.store['id'],'query':query,'offset':offset});
      if(mounted)setState((){products=records(result['products']);more=result['next_offset'] as int?;});
    }catch(_){if(mounted)setState(()=>notice='تعذّر تحميل الأصناف.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    final cap=parseOdooQuantity(input,6,maximum:1e12),dates=period;
    if(busy||saving)return;
    if(cap==null||dates==null||(mode!='all'&&selected.isEmpty)){
      setState(()=>notice='حدّد السقف والمدة والأصناف أولًا.');return;
    }
    final end=DateTime(dates.end.year,dates.end.month,dates.end.day+1);
    final message='${widget.member["name"]} · ${widget.store["merchant"]}\n'
      '$cap ${widget.store["currency"]} · ${modes[mode]}\n${selected.values.join("، ")}\n'
      '${dates.start.toString().split(" ").first} حتى نهاية ${dates.end.toString().split(" ").first}\n'
      'سيحل هذا التفويض محل أي تفويض سابق لهذا العضو لدى المتجر، وسيعيد تفعيله إن كان ملغى.';
    if(!await approve(context,'مراجعة التفويض',message)||!mounted)return;
    setState((){saving=true;notice=null;});
    try{
      final result=await widget.api.mobile(MobileAction.grant,{'membership_id':widget.member['id'],
        'scope_id':widget.store['id'],'starts_at':utc(dates.start),'ends_at':utc(end),'limit':cap,
        'mode':mode,'product_ids':selected.keys.toList()});
      if(result['id'] is! int)throw const FormatException();
      if(mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم حفظ التفويض.')));
        Navigator.pop(context);}
    }catch(_){if(mounted)setState(()=>notice='لم يتأكد الحفظ. راجع التفويضات قبل إعادة المحاولة.');}
    finally{if(mounted)setState(()=>saving=false);}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('صلاحيات الشراء')),
    body:SafeArea(child:AbsorbPointer(absorbing:saving||busy,child:ListView(padding:const EdgeInsets.all(16),children:[
      info(widget.member['name'] as String,widget.store['merchant'] as String),
      TextField(keyboardType:const TextInputType.numberWithOptions(decimal:true),
        decoration:InputDecoration(labelText:'السقف · ${widget.store["currency"]}'),onChanged:(v)=>input=v),
      option(period==null?'اختيار بداية التفويض ونهايته':'${period!.start.toString().split(" ").first} — ${period!.end.toString().split(" ").first}',()async{
        final now=DateTime.now();
        final dates=await showDateRangePicker(context:context,firstDate:DateTime(now.year,now.month,now.day),
          lastDate:DateTime(2100),initialDateRange:period);
        if(mounted&&dates!=null)setState(()=>period=dates);
      }),
      DropdownButton<String>(isExpanded:true,value:mode,items:[for(final e in modes.entries)
        DropdownMenuItem(value:e.key,child:Text(e.value))],onChanged:(v){
          if(v!=null&&v!=mode)setState((){mode=v;selected.clear();});}),
      if(mode!='all')...[
        TextField(maxLength:100,onChanged:(v)=>query=v.trim(),onSubmitted:(_)=>load(),
          decoration:InputDecoration(labelText:'بحث في أصناف المتجر',counterText:'',
            suffixIcon:IconButton(icon:const Icon(Icons.search),onPressed:()=>load()))),
        Text('المحدد · ${selected.length}'),
        for(final p in products)CheckboxListTile(title:Text(p['name'] as String),
          subtitle:Text(p['unit'] as String),value:selected.containsKey(p['id']),onChanged:(v)=>setState((){
            if(v==true){selected[p['id'] as int]=p['name'] as String;}else{selected.remove(p['id']);}
          })),
        if(more!=null)option('أصناف أخرى',()=>load(offset:more!)),
      ],
      if(busy||saving)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      FilledButton(onPressed:save,child:const Text('مراجعة وحفظ')),
    ]))));
}


