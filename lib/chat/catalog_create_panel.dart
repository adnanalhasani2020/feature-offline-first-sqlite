import 'package:flutter/material.dart';
import 'catalog_admin.dart';
import 'catalog_camera.dart';
import 'remote_catalog_panel.dart';

class CatalogCreatePanel extends StatefulWidget {
  final CatalogCreateService service;
  final int company;
  const CatalogCreatePanel({super.key,required this.service,required this.company});
  @override
  State<CatalogCreatePanel> createState()=>_CatalogCreatePanelState();
}

class _CatalogCreatePanelState extends State<CatalogCreatePanel> with WidgetsBindingObserver {
  final name=TextEditingController(),code=TextEditingController(),
      barcode=TextEditingController(),price=TextEditingController(),unitQuery=TextEditingController();
  CatalogUnitsPage? units;
  CatalogUnit? selected;
  bool loading=false,saving=false,foreground=true,reviewing=false;
  int generation=0;
  String term='';
  String? notice;
  Map<String,dynamic>? frozen;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);loadUnits();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){
      generation++;
      setState((){loading=false;saving=false;reviewing=false;units=null;});
    }else if(frozen==null){loadUnits();}
  }
  Future<void> loadUnits({int after=0})async{
    if(loading||saving||frozen!=null||!foreground)return;
    final token=++generation;
    if(after==0)term=unitQuery.text.trim();
    setState((){loading=true;units=null;notice=null;});
    try{
      final page=await widget.service.catalogUnits(widget.company,term,after:after);
      if(mounted&&token==generation&&foreground)setState(()=>units=page);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر تحميل وحدات أودو.');
    }finally{
      if(mounted&&token==generation)setState(()=>loading=false);
    }
  }
  Map<String,dynamic>? draft(){
    final value=parseOdooQuantity(price.text,15,maximum:1000000000000,allowZero:true);
    if(selected==null||value==null)return null;
    try{
      final data={'name':name.text.trim(),'code':code.text.trim(),'barcode':barcode.text.trim(),
        'unit_id':selected!.id,'base_price':value};
      return Map<String,dynamic>.from(catalogCreatePayload(widget.company,data)['draft'] as Map);
    }catch(_){return null;}
  }
  Future<void> scan()async{
    if(saving||reviewing||frozen!=null||!foreground)return;
    final value=await scanCatalogBarcode(context);
    if(!mounted||!foreground||frozen!=null||value==null)return;
    setState(()=>barcode.text=value);
  }
  Future<void> submit()async{
    if(saving||reviewing||loading||!foreground)return;
    final data=frozen??draft();
    if(data==null)return;
    final token=++generation;
    if(frozen==null){
      setState(()=>reviewing=true);
      final confirmed=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
        title:const Text('مراجعة الصنف الجديد'),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(data['name'] as String,style:Theme.of(context).textTheme.titleLarge),
          Text('الرمز الداخلي: ${data["code"]}'),
          if(data['barcode']!='')Text('الباركود: ${data["barcode"]}'),
          Text('الوحدة: ${selected!.name}'),
          Text('السعر الأساسي: ${data["base_price"]}'),
          const Text('ينشأ في أودو غير منشور للعملاء، دون تسجيل مخزون افتتاحي.'),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('رجوع')),
          FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('تأكيد إضافة الصنف')),
        ],
      ));
      if(!mounted||token!=generation||!foreground)return;
      setState(()=>reviewing=false);
      if(confirmed!=true)return;
    }
    setState((){saving=true;frozen=Map<String,dynamic>.unmodifiable(data);notice=null;});
    try{
      final result=await widget.service.createCatalogProduct(widget.company,data);
      if(mounted&&token==generation&&foreground)Navigator.of(context).pop(result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice=
        'لم يتأكد الإنشاء. أعد المحاولة بنفس البيانات أو ابحث عن الرمز في الأصناف قبل إنشاء صنف آخر.');
    }finally{
      if(mounted&&token==generation)setState(()=>saving=false);
    }
  }
  @override
  void dispose(){
    generation++;WidgetsBinding.instance.removeObserver(this);
    for(final c in [name,code,barcode,price,unitQuery]){c.dispose();}
    super.dispose();
  }
  @override
  Widget build(BuildContext context){
    final locked=saving||reviewing||frozen!=null||!foreground;
    return Scaffold(appBar:AppBar(title:const Text('إضافة صنف')),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text('بيانات الصنف',style:Theme.of(context).textTheme.titleLarge),
        const SizedBox(height:8),
        TextField(controller:name,maxLength:120,enabled:!locked,
          decoration:const InputDecoration(labelText:'اسم الصنف',prefixIcon:Icon(Icons.inventory_2_outlined)),
          onChanged:(_)=>setState((){})),
        TextField(controller:code,maxLength:64,enabled:!locked,
          decoration:const InputDecoration(labelText:'الرمز الداخلي (إلزامي)',helperText:'حروف لاتينية أو أرقام أو شرطة أو نقطة أو /'),
          onChanged:(_)=>setState((){})),
        TextField(controller:barcode,maxLength:64,enabled:!locked,
          decoration:InputDecoration(labelText:'الباركود (اختياري)',prefixIcon:const Icon(Icons.qr_code),
            suffixIcon:IconButton(tooltip:'مسح الباركود',onPressed:locked?null:scan,icon:const Icon(Icons.qr_code_scanner))),
          onChanged:(_)=>setState((){})),
        TextField(controller:price,maxLength:32,enabled:!locked,
          keyboardType:const TextInputType.numberWithOptions(decimal:true),
          decoration:const InputDecoration(labelText:'سعر البيع الأساسي'),
          onChanged:(_)=>setState((){})),
        const SizedBox(height:12),
        Text('وحدة القياس الأصلية',style:Theme.of(context).textTheme.titleMedium),
        if(selected!=null)ListTile(
          leading:const Icon(Icons.check_circle_outline),title:Text(selected!.name),
          subtitle:const Text('الوحدة المختارة'),
          trailing:IconButton(tooltip:'تغيير الوحدة',onPressed:locked?null:()=>setState(()=>selected=null),
            icon:const Icon(Icons.close))),
        if(selected==null&&!locked)...[
          TextField(controller:unitQuery,maxLength:100,enabled:!loading,
            decoration:InputDecoration(labelText:'ابحث عن وحدة',counterText:'',
              suffixIcon:IconButton(tooltip:'بحث الوحدات',onPressed:loading?null:()=>loadUnits(),icon:const Icon(Icons.search))),
            onSubmitted:(_)=>loadUnits()),
          if(loading)const LinearProgressIndicator(),
          if(units?.rows.isEmpty==true)const Text('لا توجد وحدات مطابقة.'),
          for(final unit in units?.rows??const <CatalogUnit>[])
            ListTile(title:Text(unit.name),trailing:const Icon(Icons.add_circle_outline),
              onTap:loading?null:()=>setState(()=>selected=unit)),
          if(units?.next!=null)TextButton(onPressed:loading?null:()=>loadUnits(after:units!.next!),
            child:const Text('وحدات أخرى')),
        ],
        if(notice!=null)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(notice!)),
        if(saving)const LinearProgressIndicator(),
        const Text('الرمز الداخلي ثابت لمنع تكرار الصنف. يمكن نشره للعملاء بعد التحقق من البيانات.'),
        FilledButton.icon(onPressed:saving||reviewing||loading||!foreground||(frozen==null&&draft()==null)?null:submit,
          icon:const Icon(Icons.save_outlined),label:Text(frozen==null?'مراجعة وحفظ':'إعادة المحاولة بنفس البيانات')),
      ])));
  }
}
