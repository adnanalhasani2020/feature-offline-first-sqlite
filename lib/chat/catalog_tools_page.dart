import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../ui/screen_parts.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'catalog_camera.dart';
import 'remote_catalog_panel.dart' show parseOdooQuantity;
import 'report_period_controls.dart';
import 'statement_service.dart' show statementDate;

Future<dynamic> _call(OdooDiscuss api,int company,MobileAction action,Params data)async{
  if(api.workspace?.id!=company||api.workspace?.manager!=true)throw const ChatFailure('تغيرت جهة العمل أو الصلاحيات.');
  final result=await api.mobile(action,{'company':company,...data});
  if(api.workspace?.id!=company||api.workspace?.manager!=true)throw const ChatFailure('تغيرت جهة العمل أو الصلاحيات.');
  return result;
}
bool _id(Object? x)=>x is int&&x>0;
Map toolPageData(Object? value,int company,int? before,{String? scope,int? scopeId}){
  if(value is! Map||value['company_id']!=company||(scope!=null&&value[scope]!=scopeId))throw const FormatException();
  final rows=records(value['rows']);
  if(rows.length>25)throw const FormatException();
  int? last=before;
  for(final r in rows){
    if(!_id(r['id'])||(last!=null&&(r['id'] as int)>=last))throw const FormatException();
    last=r['id'] as int;
  }
  final next=value['next_before_id'];
  if(next!=null&&(!_id(next)||next!=last||rows.isEmpty))throw const FormatException();
  return value;
}
String _s(Map row,String key)=>row[key]?.toString()??'';
String _err(Object e)=>e is ChatFailure?e.message:'تعذر تأكيد العملية. تحقق من أودو والصلاحيات.';
num? _num(String s,{num max=1000000000,bool zero=true})=>parseOdooQuantity(s,6,maximum:max,allowZero:zero);

Widget catalogOffers(OdooDiscuss api,int company)=>_lists(api,company);
Widget catalogBarcodes(OdooDiscuss api,int company)=>_BarcodePage(api,company);
Widget catalogStockLimits(OdooDiscuss api,int company)=>_warehouses(api,company);

Widget catalogTools(OdooDiscuss api,int company)=>Scaffold(appBar:AppBar(title:const Text('الأصناف والعروض')),body:SafeArea(child:Builder(builder:(context){
  Widget tile(String title,String detail,IconData icon,Widget page)=>Card(child:ListTile(leading:CircleAvatar(child:Icon(icon)),title:Text(title),
    subtitle:Text(detail),trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>page))));
  return ListView(padding:const EdgeInsets.all(12),children:[
    tile('قوائم الأسعار والعروض','أسعار ثابتة وخصومات مؤقتة وقواعد حسب الكمية',Icons.local_offer_outlined,_lists(api,company)),
    tile('الباركود ورموز الأصناف','قراءة وتعديل باركود الأصناف المملوكة للمتجر',Icons.qr_code_scanner,catalogBarcodes(api,company)),
    tile('حدود المخزون وإعادة التزويد','متابعة الحد الأدنى والأعلى والمخزون المتوقع',Icons.inventory_2_outlined,_warehouses(api,company)),
  ]);
})));

Future<Map?> _chooseProduct(BuildContext context,OdooDiscuss api,int company,String kind)=>Navigator.push<Map>(context,
  MaterialPageRoute(builder:(_)=>ToolPage(title:kind=='stock'?'اختر صنف المخزون':'اختر الصنف',search:'اسم الصنف أو رمزه أو الباركود',
    load:(q,c)async=>toolPageData(await _call(api,company,MobileAction.toolsProducts,{'kind':kind,'query':q,if(c!=null)'before_id':c}),company,c),
    content:(s,d)=>s.rows(records(d['rows']),(s,r)=>ListTile(contentPadding:EdgeInsets.zero,title:Text(_s(r,'name')),
      subtitle:Text('${_s(r,'code')} · ${_s(r,'unit')}'),trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(s.context,r)),
      next:d['next_before_id'],empty:'لا توجد أصناف مطابقة.'))));

class _BarcodePage extends StatefulWidget {
  final OdooDiscuss api;
  final int company;
  const _BarcodePage(this.api,this.company);
  @override State<_BarcodePage> createState()=>_BarcodePageState();
}
class _BarcodePageState extends State<_BarcodePage>{
  bool missing=false;
  @override Widget build(BuildContext context)=>ToolPage(key:ValueKey(missing),
    title:'الباركود ورموز الأصناف',search:'الاسم أو الرمز أو الباركود',
    header:(s)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:8,children:[
        ChoiceChip(label:const Text('كل الأصناف'),selected:!missing,onSelected:s.busy?null:(v){if(v&&missing)setState(()=>missing=false);}),
        ChoiceChip(label:const Text('بدون باركود'),selected:missing,onSelected:s.busy?null:(v){if(v&&!missing)setState(()=>missing=true);}),
      ]),
      if(!missing)OutlinedButton.icon(onPressed:s.busy?null:()async{
        final result=await scanCatalogBarcode(s.context);
        if(s.mounted&&result!=null){s.searchController.text=result;await s.reload(term:result);}
      },icon:const Icon(Icons.qr_code_scanner),label:const Text('مسح باركود للبحث')),
    ]),
    load:(q,c)async=>toolPageData(await _call(widget.api,widget.company,MobileAction.toolsProducts,
      {'kind':'barcode','query':q,'missing_barcode':missing,if(c!=null)'before_id':c}),widget.company,c),
    content:(s,d)=>s.rows(records(d['rows']),(state,r){
      final barcode=_s(r,'barcode'),code=_s(r,'code');
      final theme=Theme.of(state.context);
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(_s(r,'name'),style:theme.textTheme.titleMedium),
        if(code.isNotEmpty)Text('الرمز الداخلي: $code',style:theme.textTheme.bodySmall),
        if(barcode.isEmpty)Align(alignment:AlignmentDirectional.centerStart,child:ScreenPill('بدون باركود',color:theme.colorScheme.error))
        else Row(children:[
          Expanded(child:SelectableText(barcode,textDirection:TextDirection.ltr)),
          IconButton(tooltip:'نسخ الباركود',icon:const Icon(Icons.copy_outlined),onPressed:()async{
            await Clipboard.setData(ClipboardData(text:barcode));
            if(state.mounted)ScaffoldMessenger.of(state.context).showSnackBar(const SnackBar(content:Text('تم نسخ الباركود')));
          }),
        ]),
        if(r['editable']==true)OutlinedButton.icon(onPressed:()=>state.open(_BarcodeEditor(widget.api,widget.company,r)),
          icon:const Icon(Icons.edit_outlined),label:const Text('تعديل الرموز')),
      ]);
    },next:d['next_before_id'],empty:missing?'لا توجد أصناف بدون باركود مطابقة.':'لا توجد أصناف مملوكة مطابقة.'));
}

class _BarcodeEditor extends StatefulWidget{
  final OdooDiscuss api;
  final int company;
  final Map product;
  const _BarcodeEditor(this.api,this.company,this.product);
  @override State<_BarcodeEditor> createState()=>_BarcodeEditorState();
}
class _BarcodeEditorState extends State<_BarcodeEditor>{
  late final TextEditingController code,barcode;
  bool busy=false;
  String? error;
  @override void initState(){super.initState();code=TextEditingController(text:_s(widget.product,'code'));barcode=TextEditingController(text:_s(widget.product,'barcode'));}
  @override void dispose(){code.dispose();barcode.dispose();super.dispose();}
  Future<void> save()async{
    if(busy)return;
    final c=code.text.trim(),b=barcode.text.trim();
    if(!RegExp(r'^[A-Za-z0-9./-]{0,64}$').hasMatch(c)||!RegExp(r'^[A-Za-z0-9-]{0,64}$').hasMatch(b)){setState(()=>error='استخدم حروفاً لاتينية وأرقاماً ورموزاً مدعومة.');return;}
    if(!await approve(context,'حفظ رموز الصنف','سيتم تحديث الرمز والباركود لهذا الصنف. الحقول الفارغة تزيل الرمز الموجود.')||!mounted)return;
    setState((){busy=true;error=null;});
    try{
      final r=await _call(widget.api,widget.company,MobileAction.toolsBarcodeSave,{
        'product_id':widget.product['id'],'code':c,'barcode':b,'revision':widget.product['revision']});
      if(r is! Map||r['company_id']!=widget.company||r['id']!=widget.product['id']||r['barcode']!=b||r['code']!=c)throw const FormatException();
      if(mounted){setState(()=>busy=false);Navigator.pop(context,true);}
    }catch(e){if(mounted)setState(()=>error=_err(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('تعديل الباركود')),body:SafeArea(child:ListView(
    padding:const EdgeInsets.all(12),children:[
      ScreenSection(_s(widget.product,'name')),if(busy)const LinearProgressIndicator(),
      if(error!=null)ScreenNotice(error!,error:true),
      TextField(controller:code,enabled:!busy,maxLength:64,decoration:const InputDecoration(labelText:'الرمز الداخلي')),
      TextField(controller:barcode,enabled:!busy,maxLength:64,decoration:const InputDecoration(labelText:'الباركود')),
      OutlinedButton.icon(onPressed:busy?null:()async{final b=await scanCatalogBarcode(context);if(mounted&&b!=null)setState(()=>barcode.text=b);},
        icon:const Icon(Icons.qr_code_scanner),label:const Text('قراءة الباركود')),
      FilledButton.icon(onPressed:busy?null:save,icon:const Icon(Icons.save_outlined),label:const Text('حفظ')),
    ])));
}

Widget _lists(OdooDiscuss api,int company)=>ToolPage(title:'قوائم الأسعار والعروض',search:'اسم القائمة',
  load:(q,c)async=>toolPageData(await _call(api,company,MobileAction.toolsPricelists,{'query':q,if(c!=null)'before_id':c}),company,c),
  content:(s,d)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    if(d['enabled']!=true)const ScreenNotice('فعّل قوائم الأسعار في إعدادات أودو أولاً. لن يتم تفعيلها تلقائياً من التطبيق.')
    else FilledButton.icon(onPressed:()async{
      final name=await ask(s.context,'اسم قائمة الأسعار الجديدة');
      if(!s.mounted||name==null)return;
      await s.run('إنشاء قائمة أسعار','القائمة الجديدة ستأتي بعد القوائم الحالية، ولا يتم تعيينها لجميع العملاء.',()async{
        final r=await _call(api,company,MobileAction.toolsPricelistCreate,{'name':name});
        if(r is! Map||r['company_id']!=company||!_id(r['id']))throw const FormatException();
        return 'تم حفظ القائمة.';
      });
    },icon:const Icon(Icons.add),label:const Text('قائمة أسعار جديدة')),
    const ScreenNotice('تطبق العروض عند مراجعة أسعار العميل في الفاتورة السريعة وعروض البيع الأصلية. الفاتورة السريعة تدعم قوائم أسعار بعملة الشركة.'),
    s.rows(records(d['rows']),(s,r)=>ListTile(contentPadding:EdgeInsets.zero,title:Text(_s(r,'name')),subtitle:Text(_s(r,'currency')),
      trailing:const Icon(Icons.chevron_left),onTap:()=>s.open(_rules(api,company,r))),next:d['next_before_id'],
      empty:'لا توجد قوائم أسعار خاصة بهذا المتجر.'),
  ]));

Widget _rules(OdooDiscuss api,int company,Map pl)=>ToolPage(title:_s(pl,'name'),
  load:(_,c)async=>toolPageData(await _call(api,company,MobileAction.toolsRules,{'pricelist_id':pl['id'],if(c!=null)'before_id':c}),
    company,c,scope:'pricelist_id',scopeId:pl['id'] as int),
  content:(s,d)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    ScreenSection('قواعد الأسعار',detail:'العملة: ${d['currency']} · توقيت العروض: ${d['timezone']}'),
    if(d['enabled']==true)...[
      FilledButton.icon(onPressed:()=>s.open(_OfferEditor(api,company,pl)),icon:const Icon(Icons.add),label:const Text('عرض جديد')),
      OutlinedButton.icon(onPressed:()=>s.open(_PricePreview(api,company,pl)),icon:const Icon(Icons.calculate_outlined),label:const Text('اختبار السعر الفعلي')),
      OutlinedButton.icon(onPressed:()=>s.open(_assignCustomers(api,company,pl)),icon:const Icon(Icons.people_outline),label:const Text('تعيين القائمة لعميل')),
    ],
    s.rows(records(d['rows']),(state,r)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[Expanded(child:Text(_s(r,'product'),style:Theme.of(state.context).textTheme.titleMedium)),
        ScreenPill(r['period_status']=='upcoming'?'قادم':r['period_status']=='expired'?'منتهي':r['active_now']==true?'ضمن الفترة':'خارج الفترة',
          color:r['active_now']==true?null:Theme.of(state.context).colorScheme.onSurfaceVariant)]),
      Text(_s(r,'price_label')),Text('الحد الأدنى: ${_s(r,'minimum')}'),
      Text('${_s(r,'start').isEmpty?"دون بداية":_s(r,'start')} - ${_s(r,'end').isEmpty?"دون نهاية":_s(r,'end')}'),
      if(r['editable']==true&&d['enabled']==true)OutlinedButton.icon(onPressed:()=>state.open(_OfferEditor(api,company,pl,rule:r)),
        icon:const Icon(Icons.edit_outlined),label:const Text('تحرير العرض'))
      else const Text('قاعدة أصلية لا يدعم المحرر البسيط تعديلها.',style:TextStyle(fontSize:12)),
    ]),next:d['next_before_id'],empty:'لا توجد قواعد سعر.'),
  ]));

class _OfferEditor extends StatefulWidget{
  final OdooDiscuss api;final int company;final Map pl;final Map? rule;
  const _OfferEditor(this.api,this.company,this.pl,{this.rule});
  @override State<_OfferEditor> createState()=>_OfferEditorState();
}
class _OfferEditorState extends State<_OfferEditor>{
  late final TextEditingController value,minimum;
  late String mode,start,end;
  int? product;String? productName,error;
  bool busy=false;
  @override void initState(){
    super.initState();final r=widget.rule;
    mode=r?['mode'] as String? ??'discount';
    start=r?['start'] as String? ??statementDate(DateTime.now());end=r?['end'] as String? ??statementDate(DateTime.now().add(const Duration(days:7)));
    value=TextEditingController(text:r==null?'':_s(r,'value'));minimum=TextEditingController(text:r==null?'1':_s(r,'minimum'));
    product=r?['product_id'] as int?;productName=r?['product'] as String?;
  }
  @override void dispose(){value.dispose();minimum.dispose();super.dispose();}
  Future<void> choose()async{final r=await _chooseProduct(context,widget.api,widget.company,'sale');if(mounted&&r!=null)setState((){product=r['id'] as int;productName=_s(r,'name');});}
  Future<void> save()async{
    final v=mode=='discount'?parseOdooQuantity(value.text,2,maximum:100,allowZero:true):_num(value.text),m=_num(minimum.text);
    if(busy)return;
    if(product==null||v==null||m==null){setState(()=>error='اختر صنفاً وأدخل قيمة العرض والكمية.');return;}
    if(!await approve(context,'حفظ قاعدة السعر','تطبق على القائمة المحددة وفق الفترة والكمية. لن تعيد تسعير مستندات البيع المؤكدة.')||!mounted)return;
    setState((){busy=true;error=null;});
    try{
      final r=await _call(widget.api,widget.company,MobileAction.toolsRuleSave,{'pricelist_id':widget.pl['id'],'product_id':product,
        'mode':mode,'value':v,'minimum':m,'start':start,'end':end,if(widget.rule!=null)'rule_id':widget.rule!['id'],if(widget.rule!=null)'revision':widget.rule!['revision']});
      if(r is! Map||r['company_id']!=widget.company||r['pricelist_id']!=widget.pl['id']||!_id(r['id']))throw const FormatException();
      if(mounted){setState(()=>busy=false);Navigator.pop(context,true);}
    }catch(e){if(mounted)setState(()=>error=_err(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('تحرير العرض')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
    if(busy)const LinearProgressIndicator(),if(error!=null)ScreenNotice(error!,error:true),
    Card(child:ListTile(title:const Text('الصنف'),subtitle:Text(productName??'اختر صنفاً'),trailing:const Icon(Icons.search),onTap:busy||widget.rule!=null?null:choose)),
    SegmentedButton<String>(segments:const [ButtonSegment(value:'discount',label:Text('خصم %')),ButtonSegment(value:'fixed',label:Text('سعر ثابت'))],
      selected:{mode},onSelectionChanged:busy?null:(v)=>setState(()=>mode=v.single)),
    const SizedBox(height:10),
    TextField(controller:value,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),
      decoration:InputDecoration(labelText:mode=='discount'?'نسبة الخصم':'السعر الثابت ${widget.pl['currency']}')),
    const SizedBox(height:10),
    TextField(controller:minimum,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الحد الأدنى للكمية بالوحدة الأساسية')),
    ReportPeriodControls(start:start,end:end,busy:busy,label:'حفظ العرض',onChanged:(a,b)=>setState((){start=a;end=b;}),onLoad:save),
  ])));
}

class _PricePreview extends StatefulWidget{
  final OdooDiscuss api;final int company;final Map pl;
  const _PricePreview(this.api,this.company,this.pl);
  @override State<_PricePreview> createState()=>_PricePreviewState();
}
class _PricePreviewState extends State<_PricePreview>{
  final qty=TextEditingController(text:'1');
  Map? product,result;String? error;bool busy=false;String day=statementDate(DateTime.now());
  @override void dispose(){qty.dispose();super.dispose();}
  Future<void> preview()async{
    final q=_num(qty.text,zero:false);
    if(busy)return;
    if(product==null||q==null){setState((){result=null;error='اختر الصنف وأدخل كمية أكبر من صفر.';});return;}
    setState((){busy=true;error=null;result=null;});
    try{
      final r=await _call(widget.api,widget.company,MobileAction.toolsPricePreview,{'pricelist_id':widget.pl['id'],'product_id':product!['id'],'quantity':q,'day_value':day});
      if(r is! Map||r['company_id']!=widget.company||r['pricelist_id']!=widget.pl['id']||r['product_id']!=product!['id']||r['price'] is! num||!(r['price'] as num).isFinite||r['quantity']!=q||r['day']!=day||r['subtotal'] is! num||!(r['subtotal'] as num).isFinite)throw const FormatException();
      if(mounted)setState(()=>result=r);
    }catch(e){if(mounted)setState(()=>error=_err(e));}finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('معاينة السعر')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
    Card(child:ListTile(title:const Text('الصنف'),subtitle:Text(product==null?'اختر':_s(product!,'name')),trailing:const Icon(Icons.search),onTap:busy?null:()async{
      final r=await _chooseProduct(context,widget.api,widget.company,'sale');if(mounted&&r!=null)setState((){product=r;result=null;});
    })),
    TextField(controller:qty,enabled:!busy,onChanged:(_)=>setState((){result=null;error=null;}),keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الكمية')),
    ListTile(title:Text(day),trailing:const Icon(Icons.calendar_today),onTap:busy?null:()async{
      final r=await showDatePicker(context:context,initialDate:DateTime.parse(day),firstDate:DateTime(1900),lastDate:DateTime(2100,12,31));
      if(mounted&&r!=null)setState((){day=statementDate(r);result=null;});
    }),
    FilledButton(onPressed:busy||product==null?null:preview,child:const Text('احتساب السعر')),
    if(busy)const LinearProgressIndicator(),if(error!=null)ScreenNotice(error!,error:true),
    if(result!=null)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text('إجمالي الكمية قبل الضريبة',style:Theme.of(context).textTheme.titleSmall),
      Text('${amount(result!['subtotal'] as num)} ${result!['currency']}',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.bold)),
      const Divider(),
      Text('الكمية: ${amount(result!['quantity'] as num)} ${_s(result!,'unit')}'),
      Text('سعر الوحدة: ${amount(result!['price'] as num)} ${result!['currency']}'),
      Text('التاريخ: ${result!['day']}'),
      Align(alignment:AlignmentDirectional.centerStart,child:ScreenPill(result!['rule_id']==null?'السعر الافتراضي':'تم تطبيق قاعدة سعر')),
      const SizedBox(height:4),
      Text('المعاينة عند منتصف اليوم حسب توقيت مستخدم أودو، دون إنشاء مستند.',style:Theme.of(context).textTheme.bodySmall),
    ]))),
  ])));
}

Widget _assignCustomers(OdooDiscuss api,int company,Map pl)=>ToolPage(title:'تعيين قائمة أسعار لعميل',
  load:(_,c)async{
    final page=await api.merchantAccounts(companyId:company,before:c);
    if(page.rows.any((r)=>r.companyId!=company)||(page.next!=null&&(page.next!<=0||(c!=null&&page.next!>=c))))throw const FormatException();
    return page;
  },
  content:(s,value){
    final p=value as MerchantChatAccountsPage;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      ScreenNotice('القائمة: ${pl['name']}. يؤثر التعيين في العروض والفواتير السريعة الجديدة لهذا العميل في الشركة الحالية.'),
      for(final row in p.rows)Card(child:ListTile(title:Text(row.name),trailing:const Icon(Icons.chevron_left),
        onTap:()=>s.open(_assignReview(api,company,pl,row)))),
      if(p.next!=null)OutlinedButton(onPressed:()=>s.reload(cursor:p.next),child:const Text('الصفحة التالية')),
      if(p.rows.isEmpty)const ScreenEmpty('لا توجد حسابات تجارية نشطة.'),
    ]);
  });

Widget _assignReview(OdooDiscuss api,int company,Map pl,MerchantChatAccount account)=>ToolPage(title:account.name,
  load:(_,c)async{
    final d=await _call(api,company,MobileAction.toolsCustomerPricelist,{'account_id':account.id});
    if(d is! Map||d['company_id']!=company||d['account_id']!=account.id||d['revision'] is! String)throw const FormatException();
    return d;
  },
  content:(s,d)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    info('القائمة الحالية',_s(d,'current')),
    info('القائمة الجديدة',_s(pl,'name')),
    if(d['current_id']!=pl['id'])FilledButton(onPressed:()=>s.run('تعيين قائمة الأسعار','تغيير قائمة أسعار هذا العميل في جهة العمل فقط.',()async{
      final r=await _call(api,company,MobileAction.toolsCustomerPricelist,{'account_id':account.id,'pricelist_id':pl['id'],'revision':d['revision'],'confirmed':true});
      if(r is! Map||r['company_id']!=company||r['account_id']!=account.id||r['current_id']!=pl['id'])throw const FormatException();
      return 'تم تعيين قائمة الأسعار.';
    }),child:const Text('تأكيد التعيين')),
  ]));

Widget _warehouses(OdooDiscuss api,int company)=>ToolPage(title:'اختر المستودع',
  load:(_,c)async=>toolPageData(await _call(api,company,MobileAction.toolsWarehouses,{if(c!=null)'before_id':c}),company,c),
  content:(s,d)=>s.rows(records(d['rows']),(s,r)=>ListTile(title:Text(_s(r,'name')),trailing:const Icon(Icons.chevron_left),
    onTap:()=>s.open(_ReorderPage(api,company,r))),next:d['next_before_id'],empty:'لا توجد مستودعات متاحة.'));

class _ReorderPage extends StatefulWidget{
  final OdooDiscuss api;final int company;final Map warehouse;
  const _ReorderPage(this.api,this.company,this.warehouse);
  @override State<_ReorderPage> createState()=>_ReorderPageState();
}
class _ReorderPageState extends State<_ReorderPage>{
  bool low=false;
  @override Widget build(BuildContext context)=>ToolPage(key:ValueKey(low),title:'حدود مخزون ${widget.warehouse['name']}',search:'اسم الصنف',
    header:(s)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      FilledButton.icon(onPressed:s.busy?null:()=>s.open(_ReorderEditor(widget.api,widget.company,widget.warehouse)),icon:const Icon(Icons.add),label:const Text('إضافة حد يدوي')),
      FilterChip(label:const Text('يحتاج إلى تزويد'),selected:low,onSelected:s.busy?null:(v)=>setState(()=>low=v)),
    ]),
    load:(q,c)async=>toolPageData(await _call(widget.api,widget.company,MobileAction.toolsReorder,
      {'warehouse_id':widget.warehouse['id'],'query':q,'low':low,if(c!=null)'before_id':c}),widget.company,c,scope:'warehouse_id',scopeId:widget.warehouse['id'] as int),
    content:(s,d)=>s.rows(records(d['rows']),(s,r){
      final theme=Theme.of(s.context);
      final active=r['active']==true;
      final proposed=r['to_order'];
      final shortage=active&&proposed is num&&proposed.isFinite&&proposed>0;
      Widget metric(String title,String key)=>Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(title,style:theme.textTheme.bodySmall),
        Text(r[key] is num?amount(r[key] as num):'—',style:theme.textTheme.titleMedium),
      ]));
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[Expanded(child:Text(_s(r,'name'),style:theme.textTheme.titleMedium)),
          ScreenPill(!active?'معطلة':r['trigger']=='manual'?'يدوية':'تلقائية')]),
        Text('${_s(r,'location')} · ${_s(r,'unit')}',style:theme.textTheme.bodySmall),
        const SizedBox(height:10),
        Row(children:[metric('الموجود','on_hand'),metric('المتوقع','forecast')]),
        const Divider(),
        Row(children:[metric('الحد الأدنى','minimum'),metric('الحد الأعلى','maximum')]),
        if(shortage)ScreenNotice('مقترح تزويد: ${amount(proposed)} ${_s(r,'unit')}'),
        if(r['editable']==true)OutlinedButton.icon(onPressed:()=>s.open(_ReorderEditor(widget.api,widget.company,widget.warehouse,rule:r)),icon:const Icon(Icons.edit_outlined),label:const Text('تعديل الحد')),
      ]);
    },next:d['next_before_id'],empty:'لا توجد قواعد مطابقة.'));
}

class _ReorderEditor extends StatefulWidget{
  final OdooDiscuss api;final int company;final Map warehouse;final Map? rule;
  const _ReorderEditor(this.api,this.company,this.warehouse,{this.rule});
  @override State<_ReorderEditor> createState()=>_ReorderEditorState();
}
class _ReorderEditorState extends State<_ReorderEditor>{
  late final TextEditingController minimum,maximum;
  int? product;String? name,error;bool busy=false,active=true;
  @override void initState(){super.initState();final r=widget.rule;minimum=TextEditingController(text:r==null?'0':_s(r,'minimum'));
    maximum=TextEditingController(text:r==null?'0':_s(r,'maximum'));product=r?['product_id'] as int?;name=r?['name'] as String?;active=r?['active']!=false;}
  @override void dispose(){minimum.dispose();maximum.dispose();super.dispose();}
  Future<void> save()async{
    final a=_num(minimum.text),b=_num(maximum.text);
    if(busy)return;
    if(product==null||a==null||b==null||b<a){setState(()=>error='حدد الصنف وحداً أعلى لا يقل عن الحد الأدنى.');return;}
    if(!await approve(context,'حفظ قاعدة تزويد يدوية','تعرض القاعدة اقتراحات أودو دون تشغيل شراء تلقائي.')||!mounted)return;
    setState((){busy=true;error=null;});
    try{
      final r=await _call(widget.api,widget.company,MobileAction.toolsReorderSave,{'warehouse_id':widget.warehouse['id'],'product_id':product,
        'minimum':a,'maximum':b,'active':active,if(widget.rule!=null)'rule_id':widget.rule!['id'],if(widget.rule!=null)'revision':widget.rule!['revision']});
      if(r is! Map||r['company_id']!=widget.company||r['warehouse_id']!=widget.warehouse['id']||r['trigger']!='manual')throw const FormatException();
      if(mounted){setState(()=>busy=false);Navigator.pop(context,true);}
    }catch(e){if(mounted)setState(()=>error=_err(e));}finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('حد المخزون اليدوي')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
    if(busy)const LinearProgressIndicator(),if(error!=null)ScreenNotice(error!,error:true),
    Card(child:ListTile(title:const Text('الصنف'),subtitle:Text(name??'اختر صنفاً'),trailing:const Icon(Icons.search),onTap:busy||widget.rule!=null?null:()async{
      final r=await _chooseProduct(context,widget.api,widget.company,'stock');if(mounted&&r!=null)setState((){product=r['id'] as int;name=_s(r,'name');});
    })),
    TextField(controller:minimum,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الحد الأدنى')),
    const SizedBox(height:10),
    TextField(controller:maximum,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الحد الأعلى')),
    SwitchListTile(title:const Text('قاعدة نشطة'),value:active,onChanged:busy?null:(v)=>setState(()=>active=v)),
    const ScreenNotice('هذه القاعدة يدوية. لا يتم تأكيد أي طلب شراء من هذه الشاشة.'),
    FilledButton.icon(onPressed:busy?null:save,icon:const Icon(Icons.save_outlined),label:const Text('حفظ الحد')),
  ])));
}
