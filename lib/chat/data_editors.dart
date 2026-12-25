import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'merchant_chat.dart' show merchantRequestKey;
import 'remote_catalog_panel.dart' show parseOdooQuantity;
import 'statement_service.dart' show statementDate;

typedef _Fields=Map<String,TextEditingController>;
_Fields _controllers(List<String> keys)=>{for(final k in keys)k:TextEditingController()};
Map<String,String> _values(_Fields fields)=>{for(final e in fields.entries)e.key:e.value.text.trim()};
void _fill(_Fields fields,Map values){for(final e in fields.entries){e.value.text=(values[e.key]??'').toString();}}
void _dispose(_Fields fields){for(final c in fields.values)c.dispose();}
Future<dynamic> _business(OdooDiscuss api,int company,MobileAction action,Params args){
  if(api.workspace?.id!=company||api.workspace?.manager!=true)throw const ChatFailure('تغيرت جهة العمل أو صلاحية الإدارة.');
  return api.mobile(action,{'company':company,...args});
}
String _error(Object error)=>error is ChatFailure?error.message:'تعذر تأكيد العملية. تحقق من الاتصال والصلاحيات.';
bool _id(Object? v)=>v is int&&v>0;

Future<Map?> _pick(BuildContext context,String title,Future<dynamic> Function(String,int?) load,{int? company})=>
  Navigator.push<Map>(context,MaterialPageRoute(builder:(_)=>ToolPage(title:title,search:'بحث',
    load:(q,c)async{
      final r=await load(q,c);
      if(r is! Map||(company!=null&&r['company_id']!=company)||r['rows'] is! List)throw const FormatException();
      int? last=c;
      for(final row in records(r['rows'])){
        if(!_id(row['id'])||row['name'] is! String||(last!=null&&(row['id'] as int)>=last))throw const FormatException();
        last=row['id'] as int;
      }
      if(r['next_before_id']!=null&&(!_id(r['next_before_id'])||r['next_before_id']!=last))throw const FormatException();
      return r;
    },
    content:(s,d)=>s.rows(records(d['rows']),(s,row)=>ListTile(contentPadding:EdgeInsets.zero,
      title:Text(row['name'] as String),subtitle:row['unit'] is String?Text(row['unit'] as String):null,
      trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(s.context,row)),
      next:d['next_before_id'],empty:'لا توجد نتائج.'))));

Widget _field(TextEditingController c,String title,{bool mandatory=false,TextInputType? keyboard,bool enabled=true,int max=200})=>
  Padding(padding:const EdgeInsets.only(bottom:10),child:TextFormField(controller:c,enabled:enabled,maxLength:max,
    keyboardType:keyboard,decoration:InputDecoration(labelText:title,counterText:''),
    validator:mandatory?(v)=>v==null||v.trim().isEmpty?'هذا الحقل مطلوب':null:null));

Widget _selector(String title,String? value,VoidCallback? choose)=>Card(child:ListTile(
  leading:const Icon(Icons.search),title:Text(title),subtitle:Text(value??'اختر'),
  trailing:const Icon(Icons.chevron_left),onTap:choose));

/// Self-service address. The backend derives the own contact from the session.
class PersonalAddressPage extends StatefulWidget{
  final OdooDiscuss api;
  const PersonalAddressPage(this.api,{super.key});
  @override State<PersonalAddressPage> createState()=>_PersonalAddressPageState();
}
class _PersonalAddressPageState extends State<PersonalAddressPage>{
  final form=GlobalKey<FormState>();
  final fields=_controllers(['street','street2','city','zip']);
  int? country,region;
  String? countryName,regionName,revision,notice;
  bool busy=true,failed=false;
  @override void initState(){super.initState();load();}
  @override void dispose(){_dispose(fields);super.dispose();}
  void apply(Map data){
    final v=data['values'];
    if(v is! Map||data['revision'] is! String)throw const FormatException();
    _fill(fields,v);revision=data['revision'] as String;
    country=_id(v['country_id'])?v['country_id'] as int:null;
    region=_id(v['region_id'])?v['region_id'] as int:null;
    countryName=data['country'] as String?;regionName=data['region'] as String?;
  }
  Future<void> load()async{
    setState((){busy=true;notice=null;failed=false;});
    try{final data=await widget.api.mobile(MobileAction.editAddress);
      if(mounted)setState(()=>apply(data as Map));
    }catch(e){if(mounted)setState((){notice=_error(e);failed=true;revision=null;});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> place(bool state)async{
    if(busy||state&&country==null)return;
    final result=await _pick(context,state?'اختر المنطقة':'اختر الدولة',(q,c)=>widget.api.mobile(MobileAction.editPlaces,{
      'query':q,if(c!=null)'before_id':c,if(state)'country_id':country,
    }));
    if(!mounted||result==null)return;
    setState((){
      if(state){region=result['id'] as int;regionName=result['name'] as String;}
      else if(country!=result['id']){country=result['id'] as int;countryName=result['name'] as String;region=null;regionName=null;}
    });
  }
  Future<void> save()async{
    if(busy||revision==null||form.currentState?.validate()!=true||country==null)return;
    if(!await approve(context,'حفظ عنوان التوصيل','سيتم تحديث عنوان جهة اتصال حسابك في أودو. راجع عنوان أي طلب قبل اعتماده.')||!mounted)return;
    setState((){busy=true;notice=null;failed=false;});
    try{final data=await widget.api.mobile(MobileAction.editAddressSave,{
      'values':_values(fields),'country_id':country,'region_id':region,'revision':revision,
    });
      if(mounted)setState((){apply(data as Map);notice='تم حفظ العنوان.';});
    }catch(e){if(mounted)setState((){notice=_error(e);failed=true;});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('عنواني وبيانات التوصيل'),
    actions:[IconButton(onPressed:busy?null:load,tooltip:'تحميل العنوان',icon:const Icon(Icons.refresh))]),
    body:SafeArea(child:Form(key:form,child:ListView(padding:const EdgeInsets.all(12),children:[
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)ScreenNotice(notice!,error:failed,actionLabel:failed?'إعادة تحميل البيانات':null,onAction:failed?load:null),
      if(revision!=null)...[
        const ScreenSection('العنوان الشخصي'),
        _selector('الدولة',countryName,busy?null:()=>place(false)),
        _selector('المحافظة أو المنطقة',regionName,busy||country==null?null:()=>place(true)),
        if(region!=null)TextButton(onPressed:busy?null:()=>setState((){region=null;regionName=null;}),child:const Text('إزالة المنطقة')),
        _field(fields['city']!,'المدينة',mandatory:true,enabled:!busy),
        _field(fields['street']!,'الشارع والحي',mandatory:true,enabled:!busy),
        _field(fields['street2']!,'تفاصيل إضافية',enabled:!busy),
        _field(fields['zip']!,'الرمز البريدي (اختياري)',enabled:!busy),
        FilledButton.icon(onPressed:busy||country==null?null:save,icon:const Icon(Icons.save_outlined),label:const Text('حفظ العنوان')),
      ],
    ]))));
}

/// A company-owned supplier can be edited; shared contacts stay read-only.
class VendorEditorPage extends StatefulWidget{
  final OdooDiscuss api;
  final int company;
  final int? vendor;
  const VendorEditorPage(this.api,this.company,{super.key,this.vendor});
  @override State<VendorEditorPage> createState()=>_VendorEditorPageState();
}
class _VendorEditorPageState extends State<VendorEditorPage>{
  final form=GlobalKey<FormState>();
  final fields=_controllers(['name','phone','email','street','city']);
  final token=merchantRequestKey();
  String? revision,notice;
  bool busy=false,editable=true,loaded=false,uncertain=false;
  @override void initState(){super.initState();if(widget.vendor!=null)load();else loaded=true;}
  @override void dispose(){_dispose(fields);super.dispose();}
  Future<void> load()async{
    setState((){busy=true;notice=null;});
    try{
      final d=await _business(widget.api,widget.company,MobileAction.editVendor,{'vendor_id':widget.vendor});
      if(d is! Map||d['company_id']!=widget.company||d['id']!=widget.vendor||d['values'] is! Map||d['revision'] is! String)throw const FormatException();
      if(mounted)setState((){_fill(fields,d['values'] as Map);revision=d['revision'] as String;editable=d['editable']==true;loaded=true;uncertain=false;});
    }catch(e){if(mounted)setState(()=>notice=_error(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    if(busy||!editable||!loaded||form.currentState?.validate()!=true)return;
    if(!uncertain&&(!await approve(context,'حفظ المورد','حفظ بيانات المورد في جهة العمل الحالية؟')||!mounted))return;
    setState((){busy=true;notice=null;});
    try{
      final d=await _business(widget.api,widget.company,MobileAction.editVendorSave,{
        'values':_values(fields),'token':token,if(widget.vendor!=null)'vendor_id':widget.vendor,
        if(widget.vendor!=null)'revision':revision,
      });
      if(d is! Map||d['company_id']!=widget.company||!_id(d['id'])||(widget.vendor!=null&&d['id']!=widget.vendor))throw const FormatException();
      if(mounted){setState((){busy=false;uncertain=false;});Navigator.pop(context,true);}
    }catch(e){if(mounted)setState((){notice=_error(e);uncertain=true;});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final enabled=!busy&&editable&&loaded&&!uncertain;
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:Text(widget.vendor==null?'مورد جديد':'بيانات المورد')),
      body:SafeArea(child:Form(key:form,child:ListView(padding:const EdgeInsets.all(12),children:[
        if(busy)const LinearProgressIndicator(),
        if(notice!=null)ScreenNotice(notice!,error:true),
        if(!loaded&&widget.vendor!=null)OutlinedButton(onPressed:busy?null:load,child:const Text('إعادة التحميل')),
        if(loaded)...[
          if(!editable)const ScreenNotice('هذا مورد مشترك أو لا تملك صلاحية تعديل بياناته.'),
          _field(fields['name']!,'الاسم التجاري',mandatory:true,enabled:enabled),
          _field(fields['phone']!,'الهاتف',keyboard:TextInputType.phone,enabled:enabled),
          _field(fields['email']!,'البريد الإلكتروني',keyboard:TextInputType.emailAddress,max:254,enabled:enabled),
          _field(fields['city']!,'المدينة',enabled:enabled),
          _field(fields['street']!,'العنوان',enabled:enabled),
          if(editable)FilledButton.icon(onPressed:busy?null:save,icon:const Icon(Icons.save_outlined),
            label:Text(uncertain?'إعادة المحاولة بنفس البيانات':'حفظ المورد')),
          if(uncertain&&widget.vendor!=null)OutlinedButton(onPressed:busy?null:load,child:const Text('إعادة قراءة بيانات المورد')),
        ],
      ])))));
  }
}

class PurchaseDraftEditor extends StatefulWidget{
  final OdooDiscuss api;
  final int company;
  final String kind;
  final int? document,vendor;
  final String? vendorName,currency;
  const PurchaseDraftEditor(this.api,this.company,this.kind,{super.key,this.document,this.vendor,this.vendorName,this.currency});
  @override State<PurchaseDraftEditor> createState()=>_PurchaseDraftEditorState();
}
class _PurchaseDraftEditorState extends State<PurchaseDraftEditor>{
  final reference=TextEditingController();
  final token=merchantRequestKey();
  final List<Map<String,dynamic>> lines=[];
  int? vendor;
  String? vendorName,revision,notice,currency;
  late String day;
  bool busy=false,loaded=false,uncertain=false;
  bool get purchase=>widget.kind=='purchase';
  @override void initState(){super.initState();day=statementDate(DateTime.now());vendor=widget.vendor;vendorName=widget.vendorName;currency=widget.currency;
    if(widget.document==null)loaded=true;else load();}
  @override void dispose(){reference.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;notice=null;});
    try{
      final d=await _business(widget.api,widget.company,MobileAction.editDocument,{'kind':widget.kind,'document_id':widget.document});
      if(d is! Map||d['company_id']!=widget.company||d['id']!=widget.document||d['kind']!=widget.kind||d['values'] is! Map||d['revision'] is! String)throw const FormatException();
      final v=d['values'] as Map;
      final rows=records(v['lines']).map((r)=>Map<String,dynamic>.from(r)).toList();
      if(mounted)setState((){
        vendor=v['vendor'] as int;vendorName=v['vendor_name'] as String;reference.text=v['reference'] as String;
        day=v['day'] as String;currency=v['currency'] as String;lines..clear()..addAll(rows);
        revision=d['revision'] as String;loaded=true;uncertain=false;
      });
    }catch(e){if(mounted)setState(()=>notice=_error(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> selectVendor()async{
    final picked=await _pick(context,'اختر المورد',(q,c)=>_business(widget.api,widget.company,MobileAction.editOptions,
      {'kind':'vendor','query':q,if(c!=null)'before_id':c}),company:widget.company);
    if(mounted&&picked!=null)setState((){vendor=picked['id'] as int;vendorName=picked['name'] as String;});
  }
  Future<void> addProduct()async{
    if(lines.length>=50)return;
    final picked=await _pick(context,'اختر صنف الشراء',(q,c)=>_business(widget.api,widget.company,MobileAction.editOptions,
      {'kind':'product','query':q,if(c!=null)'before_id':c}),company:widget.company);
    if(!mounted||picked==null)return;
    await editLine({'product_id':picked['id'],'name':picked['name'],'unit':picked['unit'],'quantity':1,'price':0});
  }
  Future<void> editLine(Map<String,dynamic> row,{int? index})async{
    final qty=TextEditingController(text:'${row['quantity']}'),price=TextEditingController(text:'${row['price']}');
    final key=GlobalKey<FormState>();
    Map<String,dynamic>? result;
    try{
      result=await showDialog<Map<String,dynamic>>(context:context,builder:(ctx)=>AlertDialog(
        scrollable:true,title:Text(row['name'] as String),content:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[
          Text('الوحدة: ${row['unit']}'),
          TextFormField(controller:qty,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:const InputDecoration(labelText:'الكمية'),validator:(s)=>parseOdooQuantity(s??'',6,maximum:1000000000)==null?'أدخل كمية صحيحة':null),
          TextFormField(controller:price,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:'سعر الوحدة ${currency??"بعملة الشركة"}'),validator:(s)=>parseOdooQuantity(s??'',6,maximum:1000000000,allowZero:true)==null?'أدخل سعراً صحيحاً':null),
        ])),actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),
          FilledButton(onPressed:(){
            if(key.currentState?.validate()!=true)return;
            Navigator.pop(ctx,{...row,'quantity':parseOdooQuantity(qty.text,6,maximum:1000000000),
              'price':parseOdooQuantity(price.text,6,maximum:1000000000,allowZero:true)});
          },child:const Text('حفظ البند')),
        ]));
    }finally{qty.dispose();price.dispose();}
    if(mounted&&result!=null)setState((){if(index==null)lines.add(result!);else lines[index]=result!;});
  }
  Future<void> selectDate()async{
    final selected=await showDatePicker(context:context,initialDate:DateTime.tryParse(day)??DateTime.now(),
      firstDate:DateTime(1900),lastDate:DateTime(2100,12,31));
    if(mounted&&selected!=null)setState(()=>day=statementDate(selected));
  }
  Future<void> save()async{
    if(busy||!loaded||vendor==null||lines.isEmpty)return;
    if(!uncertain&&(!await approve(context,'حفظ المسودة','لن يتم ترحيل الفاتورة أو تأكيد أمر الشراء أو تسجيل دفع.')||!mounted))return;
    setState((){busy=true;notice=null;});
    try{
      final d=await _business(widget.api,widget.company,MobileAction.editDocumentSave,{
        'kind':widget.kind,'vendor':vendor,'reference':reference.text.trim(),'day':day,'token':token,
        if(widget.document!=null)'document_id':widget.document,if(widget.document!=null)'revision':revision,
        'lines':[for(final row in lines){'product_id':row['product_id'],'quantity':row['quantity'],'price':row['price'],if(row['line_id']!=null)'line_id':row['line_id']}],
      });
      if(d is! Map||d['company_id']!=widget.company||!_id(d['id'])||(widget.document!=null&&d['id']!=widget.document))throw const FormatException();
      if(mounted){setState((){busy=false;uncertain=false;});Navigator.pop(context,true);}
    }catch(e){if(mounted)setState((){notice=_error(e);uncertain=true;});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final enabled=loaded&&!busy&&!uncertain;
    final subtotal=lines.fold<num>(0,(sum,r)=>sum+(r['quantity'] as num)*(r['price'] as num));
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:Text(purchase?'مسودة أمر شراء':'مسودة فاتورة مورد')),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(busy)const LinearProgressIndicator(),
        if(notice!=null)ScreenNotice(notice!,error:true),
        if(!loaded&&widget.document!=null)OutlinedButton(onPressed:busy?null:load,child:const Text('إعادة تحميل المسودة')),
        if(loaded)...[
          const ScreenNotice('يُحفظ المستند كمسودة بعملة الشركة. أودو يحتسب الضرائب والإجمالي النهائي.'),
          _selector('المورد',vendorName,enabled&&widget.document==null?selectVendor:null),
          _field(reference,purchase?'مرجع المورد (اختياري)':'رقم فاتورة المورد (اختياري)',enabled:enabled),
          _selector(purchase?'تاريخ الاستلام المتوقع':'تاريخ الفاتورة',day,enabled?selectDate:null),
          const ScreenSection('بنود المستند'),
          for(var i=0;i<lines.length;i++)Card(child:ListTile(title:Text(lines[i]['name'] as String),
            subtitle:Text('${lines[i]['quantity']} ${lines[i]['unit']} × ${amount(lines[i]['price'] as num)}'),
            onTap:enabled?()=>editLine(lines[i],index:i):null,
            trailing:IconButton(onPressed:enabled?()=>setState(()=>lines.removeAt(i)):null,tooltip:'إزالة البند',icon:const Icon(Icons.delete_outline)))),
          OutlinedButton.icon(onPressed:enabled&&lines.length<50?addProduct:null,icon:const Icon(Icons.add),label:const Text('إضافة صنف')),
          Card(child:ListTile(title:const Text('إجمالي تقديري قبل الضريبة'),subtitle:Text(currency??'عملة الشركة'),
            trailing:Text(amount(subtotal),style:Theme.of(context).textTheme.titleLarge))),
          FilledButton.icon(onPressed:busy||vendor==null||lines.isEmpty?null:save,icon:const Icon(Icons.save_outlined),
            label:Text(uncertain?'إعادة المحاولة بنفس البيانات':'حفظ المسودة')),
          if(uncertain&&widget.document!=null)OutlinedButton(onPressed:busy?null:load,child:const Text('إعادة قراءة المسودة')),
          if(uncertain)const ScreenNotice('لم تتأكد النتيجة. راجع المستندات قبل إنشاء طلب آخر.'),
        ],
      ]))));
  }
}
