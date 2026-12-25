import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'merchant_chat.dart' show merchantRequestKey;
import 'remote_catalog_panel.dart' show parseOdooQuantity;
import 'statement_service.dart' show statementDate;

Future<dynamic> _call(OdooDiscuss api,int company,MobileAction action,Params params)async{
  if(api.workspace?.id!=company||api.workspace?.manager!=true)throw const ChatFailure('تغيرت جهة العمل أو صلاحية الإدارة.');
  return api.mobile(action,{'company':company,...params});
}
bool _id(Object? x)=>x is int&&x>0;
Map _scope(Object? raw,int company,{int? journal,int? id}){
  if(raw is! Map||raw['company_id']!=company||(journal!=null&&raw['journal_id']!=journal)||(id!=null&&raw['id']!=id))throw const FormatException();
  return raw;
}
Map cashPage(Object? raw,int company,int? before,{int? journal}){
  final d=_scope(raw,company,journal:journal);
  final rows=records(d['rows']);
  if(rows.length>25)throw const FormatException();
  int? last=before;
  for(final r in rows){
    if(!_id(r['id'])||(last!=null&&(r['id'] as int)>=last))throw const FormatException();
    last=r['id'] as int;
  }
  final next=d['next_before_id'];
  if(next!=null&&(!_id(next)||next!=last||rows.isEmpty))throw const FormatException();
  return d;
}
String _err(Object e)=>e is ChatFailure?e.message:'لم تتأكد العملية. تحقق من أودو والصلاحيات.';
String _money(Map r,String key)=>'${amount(r[key] as num)} ${r['currency']}';
const _states={'draft':'مسودة','posted':'مرحّلة','cancel':'ملغاة','open':'مفتوح','closed':'مغلق'};

Widget cashWorkspace(OdooDiscuss api,int company,int journal,String name,bool physical,Widget ledger)=>Scaffold(
  appBar:AppBar(title:Text(name)),body:SafeArea(child:Builder(builder:(context){
    Widget tile(String title,String subtitle,IconData icon,Widget target)=>Card(child:ListTile(
      leading:CircleAvatar(child:Icon(icon)),title:Text(title),subtitle:Text(subtitle),trailing:const Icon(Icons.chevron_left),
      onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>target))));
    return ListView(padding:const EdgeInsets.all(12),children:[
      const ScreenSection('حركات الدفتر'),
      tile('سجل الحركات المرحّلة','قراءة القيود الفعلية لحساب السيولة',Icons.account_balance_wallet_outlined,ledger),
      tile('حركات القبض والصرف المباشر','إيرادات أو مصروفات لا تتعلق بتسديد فاتورة أو حساب تجاري',Icons.payments_outlined,
        cashEntries(api,company,journal)),
      if(physical)...[
        const ScreenSection('الجرد الفعلي'),
        tile('فتح وإغلاق جرد الصندوق','العدّ الفعلي والمقارنة مع الرصيد الدفتري',Icons.fact_check_outlined,
          cashCounts(api,company,journal)),
      ],
      const ScreenNotice('لتسديد فاتورة أو مديونية عميل استخدم السندات والمدفوعات الأصلية؛ لا تسجلها مرة أخرى كإيراد مباشر.'),
    ]);
  })));

Widget cashEntries(OdooDiscuss api,int company,int journal)=>ToolPage(title:'القبض والصرف المباشر',search:'رقم القيد أو الوصف',
  header:(s)=>Wrap(spacing:8,runSpacing:8,children:[
    FilledButton.icon(onPressed:s.busy?null:()=>s.open(CashEntryEditor(api,company,journal,'income')),
      icon:const Icon(Icons.add),label:const Text('قبض مباشر')),
    FilledButton.tonalIcon(onPressed:s.busy?null:()=>s.open(CashEntryEditor(api,company,journal,'expense')),
      icon:const Icon(Icons.remove),label:const Text('صرف مباشر')),
  ]),
  load:(q,c)async=>cashPage(await _call(api,company,MobileAction.cashEntries,
    {'journal_id':journal,'query':q,if(c!=null)'before_id':c}),company,c,journal:journal),
  content:(s,d)=>s.rows(records(d['rows']),(state,r)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Row(children:[Expanded(child:Text(r['number']=='/'?'حركة رقم ${r['id']}':r['number'] as String)),
      ScreenPill(_states[r['state']]??r['state'].toString())]),
    Text(r['date'] as String),
    if(r['unsupported']==true)const ScreenNotice('تغير القيد في أودو ولا يمكن تحريره من هذا المحرر.')
    else...[
      Text(r['description'] as String,style:Theme.of(state.context).textTheme.titleMedium),
      Text(r['account'] as String),
      Text('${r['kind']=='income'?'قبض':'صرف'} · ${_money(r,'amount')}',style:Theme.of(state.context).textTheme.titleLarge),
      Wrap(spacing:8,children:[
        if(r['state']=='draft')OutlinedButton.icon(onPressed:()=>state.open(CashEntryEditor(api,company,journal,r['kind'] as String,move:r['id'] as int)),
          icon:const Icon(Icons.edit_outlined),label:const Text('تحرير')),
        TextButton.icon(onPressed:()=>state.open(_cashReview(api,company,r['id'] as int)),icon:const Icon(Icons.receipt_long_outlined),
          label:Text(r['state']=='draft'?'مراجعة وترحيل':'التفاصيل')),
      ]),
    ],
  ]),next:d['next_before_id'],empty:'لا توجد حركات قبض أو صرف مباشرة.'));

class CashEntryEditor extends StatefulWidget{
  final OdooDiscuss api;
  final int company,journal;
  final String kind;
  final int? move;
  const CashEntryEditor(this.api,this.company,this.journal,this.kind,{super.key,this.move});
  @override State<CashEntryEditor> createState()=>_CashEntryEditorState();
}
class _CashEntryEditorState extends State<CashEntryEditor>{
  final label=TextEditingController(),value=TextEditingController();
  final token=merchantRequestKey();
  int? account;
  String? accountName,revision,notice,currency;
  late String day;
  bool busy=false,loaded=false,uncertain=false;
  bool get income=>widget.kind=='income';
  @override void initState(){super.initState();day=statementDate(DateTime.now());if(widget.move==null)loaded=true;else load();}
  @override void dispose(){label.dispose();value.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;notice=null;});
    try{
      final d=_scope(await _call(widget.api,widget.company,MobileAction.cashEntry,{'move_id':widget.move}),
        widget.company,journal:widget.journal,id:widget.move);
      if(d['kind']!=widget.kind||d['state']!='draft'||d['revision'] is! String)throw const FormatException();
      if(mounted)setState((){
        account=d['account_id'] as int;accountName=d['account'] as String;
        label.text=d['description'] as String;value.text='${d['amount']}';day=d['date'] as String;
        currency=d['currency'] as String;revision=d['revision'] as String;loaded=true;uncertain=false;
      });
    }catch(e){if(mounted)setState(()=>notice=_err(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> choose()async{
    final r=await Navigator.push<Map>(context,MaterialPageRoute(builder:(_)=>ToolPage(title:'الحساب المقابل',search:'اسم الحساب أو رقمه',
      load:(q,c)async{
        final d=cashPage(await _call(widget.api,widget.company,MobileAction.cashAccounts,
          {'kind':widget.kind,'query':q,if(c!=null)'before_id':c}),widget.company,c);
        if(d['kind']!=widget.kind)throw const FormatException();
        return d;
      },
      content:(s,d)=>s.rows(records(d['rows']),(s,r)=>ListTile(title:Text(r['name'] as String),
        trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(s.context,r)),
        next:d['next_before_id'],empty:'لا توجد حسابات متاحة دون ضرائب افتراضية.'))));
    if(mounted&&r!=null)setState((){account=r['id'] as int;accountName=r['name'] as String;});
  }
  Future<void> date()async{
    final d=await showDatePicker(context:context,initialDate:DateTime.parse(day),firstDate:DateTime(1900),lastDate:DateTime(2100,12,31));
    if(mounted&&d!=null)setState(()=>day=statementDate(d));
  }
  Future<void> save()async{
    final amount=parseOdooQuantity(value.text,6,maximum:1000000000);
    if(busy||account==null||amount==null||label.text.trim().isEmpty){setState(()=>notice='حدد الحساب والمبلغ والوصف.');return;}
    if(!uncertain&&(!await approve(context,'حفظ مسودة الحركة','سيتم حفظ قيد مسودة فقط. لا يسجل النقد في الدفاتر حتى الترحيل الصريح.')||!mounted))return;
    setState((){busy=true;notice=null;});
    try{
      final d=_scope(await _call(widget.api,widget.company,MobileAction.cashSave,{
        'journal_id':widget.journal,'kind':widget.kind,'account_id':account,'amount':amount,'label':label.text.trim(),
        'day':day,'token':token,if(widget.move!=null)'move_id':widget.move,if(widget.move!=null)'revision':revision,
      }),widget.company,journal:widget.journal,id:widget.move);
      if(!_id(d['id']))throw const FormatException();
      if(mounted){setState((){busy=false;uncertain=false;});Navigator.pop(context,true);}
    }catch(e){if(mounted)setState((){notice=_err(e);uncertain=true;});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final enabled=loaded&&!busy&&!uncertain;
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:Text(income?'مسودة قبض مباشر':'مسودة صرف مباشر')),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(busy)const LinearProgressIndicator(),
        if(notice!=null)ScreenNotice(notice!,error:true),
        if(!loaded&&widget.move!=null)OutlinedButton(onPressed:busy?null:load,child:const Text('إعادة القراءة')),
        if(loaded)...[
          const ScreenNotice('مخصص لحركة إيراد أو مصروف مباشر دون ضرائب أو تسوية حسابات تجارية. لا تستخدمه بدلاً من فاتورة أو سند دفع.'),
          Card(child:ListTile(title:const Text('الحساب المقابل'),subtitle:Text(accountName??'اختر حساباً'),trailing:const Icon(Icons.search),
            onTap:enabled?choose:null)),
          Card(child:ListTile(title:const Text('التاريخ المحاسبي'),subtitle:Text(day),onTap:enabled?date:null,trailing:const Icon(Icons.calendar_today))),
          TextField(controller:value,enabled:enabled,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:'المبلغ ${currency??"بعملة الشركة"}')),
          const SizedBox(height:10),
          TextField(controller:label,enabled:enabled,maxLength:200,decoration:const InputDecoration(labelText:'وصف الحركة')),
          FilledButton.icon(onPressed:busy?null:save,icon:const Icon(Icons.save_outlined),
            label:Text(uncertain?'إعادة الحفظ بنفس البيانات':'حفظ المسودة')),
          if(uncertain&&widget.move!=null)OutlinedButton(onPressed:busy?null:load,child:const Text('إعادة قراءة المسودة')),
          if(uncertain)const ScreenNotice('راجع سجل الحركات قبل إنشاء حركة أخرى.'),
        ],
      ]))));
  }
}

Widget _cashReview(OdooDiscuss api,int company,int id)=>ToolPage(title:'مراجعة حركة الصندوق',
  load:(_,c)async=>_scope(await _call(api,company,MobileAction.cashEntry,{'move_id':id}),company,id:id),
  content:(s,d)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    ScreenSection(d['journal'] as String,detail:d['date'] as String),
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      ScreenPill(_states[d['state']]??d['state'].toString()),
      Text(d['description'] as String,style:Theme.of(s.context).textTheme.titleMedium),
      Text(d['account'] as String),
      Text(_money(d,'amount'),style:Theme.of(s.context).textTheme.headlineMedium),
      Text(d['kind']=='income'?'قبض · مدين السيولة / دائن الإيراد':'صرف · مدين المصروف / دائن السيولة'),
    ]))),
    if(d['state']=='draft')...[
      const ScreenNotice('الترحيل ينشئ قيداً محاسبياً فعلياً. تأكد من حدوث الحركة المالية بالفعل، وعدم تسجيلها في مستند آخر.'),
      FilledButton.icon(onPressed:()=>s.run('تأكيد الترحيل','هل حدثت هذه الحركة فعلياً؟ ${_money(d,'amount')}',()async{
        final result=_scope(await _call(api,company,MobileAction.cashPost,
          {'move_id':id,'revision':d['revision'],'confirmed':true}),company,id:id);
        if(result['state']!='posted')throw const FormatException();
        return 'تم ترحيل القيد في أودو.';
      }),icon:const Icon(Icons.task_alt),label:const Text('ترحيل القيد')),
    ],
  ]));

Widget cashCounts(OdooDiscuss api,int company,int journal)=>ToolPage(title:'جرد الصندوق',
  load:(_,c)async=>cashPage(await _call(api,company,MobileAction.cashCountList,
    {'journal_id':journal,if(c!=null)'before_id':c}),company,c,journal:journal),
  content:(s,d)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    const ScreenNotice('الجرد مقارنة للعدّ الفعلي مع تغير الرصيد الدفتري للحساب. لا ينشئ تسوية أو قيداً تلقائياً.'),
    if(d['open_id']==null)FilledButton.icon(onPressed:()=>s.open(CashCountForm(api,company,journal,currency:d['currency'] as String)),
      icon:const Icon(Icons.lock_open),label:const Text('فتح جرد جديد'))
    else FilledButton.icon(onPressed:()=>s.open(CashCountForm(api,company,journal,record:d['open_id'] as int,currency:d['currency'] as String)),
      icon:const Icon(Icons.lock_outline),label:const Text('مراجعة وإغلاق الجرد المفتوح')),
    const ScreenSection('سجل الجرد'),
    s.rows(records(d['rows']),(state,r)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[Expanded(child:Text('جرد رقم ${r['id']}')),ScreenPill(_states[r['state']]??r['state'].toString())]),
      Text('فتح: ${r['opened_at']} · ${r['opened_by']}'),
      Text('العدّ الافتتاحي: ${_money(r,'opening_amount')}'),
      if(r['state']=='closed')...[
        Text('إغلاق: ${r['closed_at']} · ${r['closed_by']}'),
        Text('المتوقع: ${_money(r,'expected_amount')} · الفعلي: ${_money(r,'closing_amount')}'),
        Text('الفرق: ${_money(r,'difference')}',style:TextStyle(color:r['difference']==0?Theme.of(state.context).colorScheme.primary:Theme.of(state.context).colorScheme.error)),
        if((r['closing_note'] as String).isNotEmpty)Text(r['closing_note'] as String),
      ],
      TextButton(onPressed:()=>state.open(CashCountForm(api,company,journal,record:r['id'] as int,currency:d['currency'] as String)),child:const Text('تفاصيل الجرد')),
    ]),next:d['next_before_id'],empty:'لا توجد عمليات جرد مسجلة.'),
  ]));

class CashCountForm extends StatefulWidget{
  final OdooDiscuss api;
  final int company,journal;
  final int? record;
  final String currency;
  const CashCountForm(this.api,this.company,this.journal,{super.key,this.record,required this.currency});
  @override State<CashCountForm> createState()=>_CashCountFormState();
}
class _CashCountFormState extends State<CashCountForm>{
  final value=TextEditingController(),note=TextEditingController();
  final token=merchantRequestKey();
  Map? preview;
  String? notice;
  bool busy=false,uncertain=false;
  bool get opening=>widget.record==null;
  @override void initState(){super.initState();if(!opening)load();}
  @override void dispose(){value.dispose();note.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;notice=null;preview=null;});
    try{
      final d=_scope(await _call(widget.api,widget.company,MobileAction.cashCountPreview,{'record_id':widget.record}),
        widget.company,journal:widget.journal,id:widget.record);
      if(d['state']!='open'&&d['state']!='closed')throw const FormatException();
      if(mounted)setState((){preview=d;uncertain=false;});
    }catch(e){if(mounted)setState(()=>notice=_err(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> submit()async{
    final v=parseOdooQuantity(value.text,6,maximum:1000000000,allowZero:true);
    if(busy||v==null){setState(()=>notice='أدخل مبلغ العدّ الفعلي.');return;}
    if(!opening&&(preview==null||preview!['state']!='open'||uncertain))return;
    if(!opening&&v!=(preview!['expected'] as num)&&note.text.trim().isEmpty){setState(()=>notice='أضف ملاحظة للفرق قبل الإغلاق.');return;}
    if(!uncertain&&(!await approve(context,opening?'فتح الجرد':'إغلاق الجرد',
      opening?'تأكيد المبلغ النقدي المعدود الآن: ${amount(v)} ${widget.currency}':'سيُحفظ العدّ الختامي والفرق، دون قيد تسوية تلقائي.')||!mounted))return;
    setState((){busy=true;notice=null;});
    try{
      final d=_scope(await _call(widget.api,widget.company,opening?MobileAction.cashCountOpen:MobileAction.cashCountClose,
        opening?{'journal_id':widget.journal,'amount':v,'note':note.text.trim(),'token':token}:
          {'record_id':widget.record,'amount':v,'note':note.text.trim(),'revision':preview!['revision'],'confirmed':true}),
        widget.company,journal:widget.journal,id:widget.record);
      if(!_id(d['id'])||(!opening&&d['state']!='closed'))throw const FormatException();
      if(mounted){setState((){busy=false;uncertain=false;});Navigator.pop(context,true);}
    }catch(e){if(mounted)setState((){notice=_err(e);uncertain=true;});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final d=preview,closed=d?['state']=='closed';
    final v=parseOdooQuantity(value.text,6,maximum:1000000000,allowZero:true);
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:Text(opening?'فتح جرد الصندوق':'مراجعة جرد الصندوق'),
      actions:[if(!opening)IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh),tooltip:'تحديث الرصيد')]),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(busy)const LinearProgressIndicator(),
        if(notice!=null)ScreenNotice(notice!,error:true),
        if(d!=null)...[
          ScreenSection('العدّ الافتتاحي',detail:'${d['opened_at']} · ${d['opened_by']}'),
          Text(_money(d,'opening_amount'),style:Theme.of(context).textTheme.headlineSmall),
          Text('الرصيد الدفتري عند الفتح: ${_money(d,'opening_book')}'),
          if(closed)...[
            const ScreenSection('الجرد الختامي'),
            Text('المتوقع: ${_money(d,'expected_amount')}'),
            Text('الفعلي: ${_money(d,'closing_amount')}'),
            Text('الفرق: ${_money(d,'difference')}',style:Theme.of(context).textTheme.headlineSmall),
            Text('الرصيد الدفتري عند الإغلاق: ${_money(d,'closing_book')}'),
            Text('${d['closed_at']} · ${d['closed_by']}'),
            Text(d['closing_note'] as String),
          ]else...[
            const ScreenSection('العدّ الختامي'),
            Text('الرصيد الدفتري الحالي: ${_money(d,'book')}'),
            Text('المتوقع: ${_money(d,'expected')}',style:Theme.of(context).textTheme.headlineSmall),
            if(v!=null)Text('فرق تقديري: ${amount(v-(d['expected'] as num))} ${widget.currency}'),
          ],
        ],
        if(opening||d!=null&&!closed)...[
          const ScreenNotice('المتوقع = العدّ الافتتاحي + تغير الرصيد المحاسبي المرحّل حتى اليوم. لا يتم تسجيل فرق الجرد تلقائياً.'),
          TextField(controller:value,enabled:!busy&&!uncertain,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:'العدّ الفعلي (${widget.currency})'),onChanged:(_)=>setState((){})),
          const SizedBox(height:10),
          TextField(controller:note,enabled:!busy&&!uncertain,maxLength:200,decoration:const InputDecoration(labelText:'ملاحظة')),
          FilledButton.icon(onPressed:busy||(!opening&&uncertain)?null:submit,icon:Icon(opening?Icons.lock_open:Icons.lock_outline),
            label:Text(opening?(uncertain?'إعادة فتح بنفس الطلب':'تأكيد الفتح'):'إغلاق الجرد')),
        ],
      ]))));
  }
}
