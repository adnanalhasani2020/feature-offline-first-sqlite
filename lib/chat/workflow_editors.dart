import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'remote_catalog_panel.dart' show parseOdooQuantity;

class SaleDraftEditor extends StatefulWidget{
  final OdooDiscuss api;
  final int company,invoice;
  const SaleDraftEditor(this.api,this.company,this.invoice,{super.key});
  @override State<SaleDraftEditor> createState()=>_SaleDraftEditorState();
}
class _SaleDraftEditorState extends State<SaleDraftEditor>{
  final lines=<Map<String,dynamic>>[];
  String? customer,currency,revision,error;
  num? originalTotal;
  bool busy=true,uncertain=false;
  @override void initState(){super.initState();load();}
  Future<dynamic> call(MobileAction action,Params params)async{
    if(widget.api.workspace?.id!=widget.company||widget.api.workspace?.invoice!=true)throw const ChatFailure('تغيرت صلاحية جهة العمل');
    return widget.api.mobile(action,{'company':widget.company,...params});
  }
  void apply(dynamic d){
    if(d is! Map||d['company_id']!=widget.company||d['id']!=widget.invoice||d['revision'] is! String||d['values'] is! Map)throw const FormatException();
    final v=d['values'] as Map;
    if(v['customer'] is! String||v['currency'] is! String||v['total'] is! num)throw const FormatException();
    final rows=records(v['lines']).map((r)=>Map<String,dynamic>.from(r)).toList();
    for(final row in rows){
      if(row['line_id'] is! int||row['product_id'] is! int||row['unit_id'] is! int||
        row['name'] is! String||row['unit'] is! String||
        ['quantity','price','discount'].any((k)=>row[k] is! num||!(row[k] as num).isFinite))throw const FormatException();
    }
    customer=v['customer'] as String;currency=v['currency'] as String;
    originalTotal=v['total'] as num;revision=d['revision'] as String;
    lines..clear()..addAll(rows);uncertain=false;
  }
  Future<void> load()async{
    setState((){busy=true;error=null;});
    try{final d=await call(MobileAction.workflowSale,{'invoice':widget.invoice});
      if(mounted)setState(()=>apply(d));
    }catch(e){if(mounted)setState(()=>error=e is ChatFailure?e.message:'تعذر تحميل مسودة البيع.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> add()async{
    if(lines.length>=100)return;
    final selected=await Navigator.push<Map>(context,MaterialPageRoute(builder:(_)=>ToolPage(title:'إضافة صنف بيع',search:'اسم الصنف أو الباركود',
      load:(q,c)async{
        final d=await call(MobileAction.workflowSaleOptions,{'query':q,if(c!=null)'before_id':c});
        if(d is! Map||d['company_id']!=widget.company||d['currency']!=currency||d['rows'] is! List)throw const FormatException();
        int? last=c;
        for(final row in records(d['rows'])){
          if(row['id'] is! int||(row['id'] as int)<=0||(last!=null&&(row['id'] as int)>=last)||row['units'] is! List)throw const FormatException();
          last=row['id'] as int;
        }
        if(d['next_before_id']!=null&&d['next_before_id']!=last)throw const FormatException();
        return d;
      },
      content:(s,d)=>s.rows(records(d['rows']),(state,p)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(p['name'] as String,style:Theme.of(state.context).textTheme.titleSmall),
        if(p['stock']!=null)Text('المتاح بالوحدة الأساسية: ${amount(p['stock'] as num)}'),
        for(final unit in records(p['units']))ListTile(contentPadding:EdgeInsets.zero,
          title:Text(unit['name'] as String),subtitle:Text('${amount(unit['price'] as num)} $currency'),
          trailing:const Icon(Icons.add_circle_outline),onTap:()=>Navigator.pop(state.context,{'product_id':p['id'],
            'unit_id':unit['id'],'name':p['name'],'unit':unit['name'],'quantity':1,'price':unit['price'],'discount':0})),
      ]),next:d['next_before_id'],empty:'لا توجد أصناف مطابقة.'))));
    if(!mounted||selected==null)return;
    await editLine(Map<String,dynamic>.from(selected));
  }
  Future<void> editLine(Map<String,dynamic> row,{int? index})async{
    final q=TextEditingController(text:'${row['quantity']}'),d=TextEditingController(text:'${row['discount']}');
    // Native proportional discounts may have more than six decimal places.
    final discountValue=row['discount'] as num;
    var discountChanged=false;
    bool valid(String s,bool allowZero,{num max=1000000000})=>parseOdooQuantity(s,6,maximum:max,allowZero:allowZero)!=null;
    final form=GlobalKey<FormState>();
    Map<String,dynamic>? result;
    try{
      result=await showDialog<Map<String,dynamic>>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(row['name'] as String),scrollable:true,content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
          Text('${row['unit']} · ${amount(row['price'] as num)} $currency'),
          TextFormField(controller:q,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:const InputDecoration(labelText:'الكمية'),validator:(v)=>valid(v??'',false)?null:'أدخل كمية صحيحة'),
          TextFormField(controller:d,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:const InputDecoration(labelText:'نسبة الخصم (%)'),onChanged:(_)=>discountChanged=true,
            validator:(v)=>!discountChanged||valid(v??'',true,max:100)?null:'الخصم بين صفر و100'),
          TextButton(onPressed:(){d.text='100';discountChanged=true;},child:const Text('هدية مجانية')),
        ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),
          FilledButton(onPressed:(){
            if(form.currentState?.validate()!=true)return;
            Navigator.pop(ctx,{...row,'quantity':parseOdooQuantity(q.text,6,maximum:1000000000),
              'discount':discountChanged?parseOdooQuantity(d.text,6,maximum:100,allowZero:true):discountValue});
          },child:const Text('حفظ البند'))]));
    }finally{q.dispose();d.dispose();}
    if(mounted&&result!=null)setState((){if(index==null)lines.add(result!);else lines[index]=result!;});
  }
  Future<void> save()async{
    if(busy||uncertain||revision==null||lines.isEmpty)return;
    if(!await approve(context,'حفظ مسودة البيع','سيعيد أودو احتساب الضرائب والإجمالي. لا يتم تأكيد البيع أو تسجيل قبض. راجع اقتراح الدفع السابق بعد التعديل.')||!mounted)return;
    setState((){busy=true;error=null;});
    try{
      final data=await call(MobileAction.workflowSaleSave,{'invoice':widget.invoice,'revision':revision,
        'rows':[for(final r in lines){for(final k in ['product_id','unit_id','quantity','price','discount','line_id'])if(r.containsKey(k))k:r[k]}]});
      if(!mounted)return;
      setState((){apply(data);busy=false;});
      Navigator.pop(context,true);
    }catch(e){if(mounted)setState((){error=e is ChatFailure?e.message:'لم يتأكد الحفظ. أعد قراءة الفاتورة قبل أي تعديل جديد.';uncertain=true;});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final enabled=!busy&&!uncertain&&revision!=null;
    final subtotal=lines.fold<num>(0,(n,r)=>n+(r['quantity'] as num)*(r['price'] as num)*(1-(r['discount'] as num)/100));
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:const Text('تحرير مسودة البيع'),
      actions:[IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh),tooltip:'إعادة قراءة المسودة')]),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(busy)const LinearProgressIndicator(),
        if(error!=null)ScreenNotice(error!,error:true,actionLabel:'إعادة قراءة المسودة',onAction:busy?null:load),
        if(revision!=null)...[
          Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.person_outline)),title:Text(customer??''),
            subtitle:Text('الإجمالي المسجل: ${amount(originalTotal??0)} $currency'))),
          const ScreenNotice('الأسعار تُراجع من أودو عند الحفظ. لا تُسجّل دفعة أو حركة مخزون من هذا المحرر.'),
          const ScreenSection('بنود الفاتورة'),
          for(var i=0;i<lines.length;i++)Card(child:ListTile(
            title:Text(lines[i]['name'] as String),
            subtitle:Text('${amount(lines[i]['quantity'] as num)} ${lines[i]['unit']} × ${amount(lines[i]['price'] as num)} · خصم ${amount(lines[i]['discount'] as num)}%'),
            onTap:enabled?()=>editLine(lines[i],index:i):null,
            trailing:IconButton(tooltip:'إزالة البند',onPressed:enabled?()=>setState(()=>lines.removeAt(i)):null,icon:const Icon(Icons.delete_outline)))),
          OutlinedButton.icon(onPressed:enabled&&lines.length<100?add:null,icon:const Icon(Icons.add),label:const Text('إضافة صنف')),
          Card(child:ListTile(title:const Text('الإجمالي التقديري قبل الضريبة'),trailing:Text('${amount(subtotal)} $currency'))),
          FilledButton.icon(onPressed:enabled&&lines.isNotEmpty?save:null,icon:const Icon(Icons.save_outlined),label:const Text('حفظ مسودة البيع')),
        ],
      ]))));
  }
}

/// Separate review surface: preview before action and verify returned native state.
class PurchaseApprovalPage extends StatefulWidget{
  final OdooDiscuss api;
  final int company,document;
  final String kind;
  const PurchaseApprovalPage(this.api,this.company,this.kind,this.document,{super.key});
  @override State<PurchaseApprovalPage> createState()=>_PurchaseApprovalPageState();
}
class _PurchaseApprovalPageState extends State<PurchaseApprovalPage>{
  Map? preview;
  String? notice;
  bool busy=true,uncertain=false;
  bool get purchase=>widget.kind=='purchase';
  @override void initState(){super.initState();load();}
  Future<dynamic> call(MobileAction action,Params extra){
    if(widget.api.workspace?.id!=widget.company||widget.api.workspace?.manager!=true)throw const ChatFailure('تغيرت جهة العمل أو الصلاحيات');
    return widget.api.mobile(action,{'company':widget.company,'kind':widget.kind,'document_id':widget.document,...extra});
  }
  bool matches(dynamic d)=>d is Map&&d['company_id']==widget.company&&d['kind']==widget.kind&&d['id']==widget.document;
  Future<void> load()async{
    setState((){busy=true;preview=null;notice=null;});
    try{
      final d=await call(MobileAction.workflowPurchasePreview,{});
      if(!matches(d)||d['revision'] is! String||d['state']!='draft'||d['total'] is! num||d['tax'] is! num)throw const FormatException();
      if(mounted)setState((){preview=d as Map;uncertain=false;});
    }catch(e){if(mounted)setState(()=>notice=e is ChatFailure?e.message:'المسودة غير متاحة للمراجعة. ارجع للسجل للتحقق من حالتها.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> submit()async{
    final p=preview;
    if(p==null||busy||uncertain)return;
    final message=purchase?'سيتم تأكيد أمر الشراء عبر أودو، وقد ينشئ إذن استلام أو يطلب موافقة إضافية. لا يتم تسجيل دفع.':
      'سيتم ترحيل فاتورة المورد وإنشاء القيود المحاسبية وفق أودو. لا يتم تسجيل دفع أو تحصيل مبلغ.';
    if(!await approve(context,purchase?'تأكيد أمر الشراء':'ترحيل فاتورة المورد',message)||!mounted)return;
    setState((){busy=true;notice=null;uncertain=true;});
    try{
      final d=await call(MobileAction.workflowPurchaseConfirm,{'revision':p['revision'],'confirmed':true});
      if(!matches(d)||!(purchase?['purchase','to approve','done'].contains(d['state']):d['state']=='posted'))throw const FormatException();
      if(mounted){setState((){busy=false;uncertain=false;});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(d['state']=='to approve'?'أُرسل أمر الشراء للموافقة الإضافية.':purchase?'تم تأكيد أمر الشراء.':'تم ترحيل فاتورة المورد.')));
        Navigator.pop(context,true);}
    }catch(e){if(mounted)setState(()=>notice=e is ChatFailure?e.message:'لم تتأكد النتيجة؛ ارجع للسجل وراجع الحالة قبل إعادة المحاولة.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final p=preview;
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:Text(purchase?'مراجعة أمر الشراء':'مراجعة فاتورة المورد')),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(busy)const LinearProgressIndicator(),
        if(notice!=null)ScreenNotice(notice!,error:true),
        if(p!=null)...[
          Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const ScreenPill('مسودة'),
            Text('${p['number']} · ${p['supplier']}',style:Theme.of(context).textTheme.titleMedium),
            const SizedBox(height:10),const Text('الإجمالي حسب أودو'),
            Text('${amount(p['total'] as num)} ${p['currency']}',style:Theme.of(context).textTheme.headlineMedium),
            Text('الضريبة: ${amount(p['tax'] as num)} ${p['currency']}'),
          ]))),
          ScreenNotice(purchase?'تأكيد الشراء قد ينشئ حركات استلام؛ راجع المستودع والمورد قبل الاعتماد.':
            'الترحيل يسجل قيودًا محاسبية فعلية، ولا يسجل الدفع.'),
          FilledButton.icon(onPressed:busy||uncertain?null:submit,icon:const Icon(Icons.task_alt),label:Text(purchase?'تأكيد أمر الشراء':'ترحيل الفاتورة')),
        ],
        if(!busy&&(p==null||uncertain))OutlinedButton(onPressed:load,child:const Text('إعادة التحقق من المسودة')),
      ]))));
  }
}
