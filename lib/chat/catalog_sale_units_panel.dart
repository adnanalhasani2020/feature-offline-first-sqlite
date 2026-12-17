import 'package:flutter/material.dart';
import 'catalog_admin.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity;

class CatalogSaleUnitsPanel extends StatefulWidget {
  final CatalogSaleUnitService service;
  final int company;
  final CatalogAdminProduct product;
  const CatalogSaleUnitsPanel({super.key,required this.service,required this.company,required this.product});
  @override
  State<CatalogSaleUnitsPanel> createState()=>_CatalogSaleUnitsPanelState();
}
class _CatalogSaleUnitsPanelState extends State<CatalogSaleUnitsPanel> with WidgetsBindingObserver {
  final query=TextEditingController();
  late CatalogAdminProduct current;
  CatalogSaleUnitPage? page;
  bool busy=false,reviewing=false,foreground=true,needsRefresh=false;
  String term='';
  String? notice;
  int generation=0;
  @override
  void initState(){super.initState();current=widget.product;WidgetsBinding.instance.addObserver(this);load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){
      generation++;
      setState((){if(busy||reviewing)needsRefresh=true;busy=false;reviewing=false;page=null;});
    }else if(!needsRefresh){load();}
  }
  Future<void> load({int after=0}) async{
    if(busy||reviewing||needsRefresh||!foreground)return;
    if(after==0)term=query.text.trim();
    final token=++generation;
    setState((){busy=true;page=null;notice=null;});
    try{
      final value=await widget.service.catalogSaleUnits(widget.company,current,term,after:after);
      if(mounted&&token==generation&&foreground)setState(()=>page=value);
    }catch(_){
      if(mounted&&token==generation)setState((){needsRefresh=true;notice='تعذر التحقق من وحدات الصنف. ارجع إلى القائمة وحدّث البيانات.';});
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  Future<void> change(CatalogSaleUnit unit) async{
    if(busy||reviewing||needsRefresh||!foreground||(!unit.enabled&&unit.baseQuantity==null))return;
    final token=++generation;
    setState(()=>reviewing=true);
    final result=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:Text(unit.enabled?'إيقاف وحدة البيع':'تفعيل وحدة البيع'),
      content:Text('${unit.name} — ${current.name}\nلن يتغير المخزون أو وحدة القياس الأساسية. قد يلزم تحديث عروض الأسعار المفتوحة.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('تأكيد')),
      ],
    ));
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>reviewing=false);
    if(result!=true)return;
    setState(()=>busy=true);
    try{
      final next=await widget.service.changeCatalogSaleUnit(widget.company,current,unit.id,!unit.enabled);
      if(!mounted||token!=generation||!foreground)return;
      current=next;
      setState(()=>busy=false);
      await load();
      if(mounted&&foreground&&!needsRefresh){
        final enabled=page?.configured.any((u)=>u.id==unit.id);
        if(enabled==!unit.enabled){
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم التحقق من إعداد الوحدة في أودو.')));
        }else{
          setState((){needsRefresh=true;notice='لم يتأكد إعداد الوحدة. حدّث الصنف قبل المحاولة.';});
        }
      }
    }catch(_){
      if(mounted&&token==generation)setState((){needsRefresh=true;notice='لم يتأكد الحفظ. حدّث الصنف قبل إعادة المحاولة.';});
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  Widget tile(CatalogSaleUnit unit)=>Card(child:ListTile(
    title:Text(unit.name),
    subtitle:Text(unit.baseQuantity==null?'وحدة غير صالحة للبيع':
      '1 ${unit.name} = ${formatOdooQuantity(unit.baseQuantity!)} ${current.unit}'),
    trailing:OutlinedButton(onPressed:busy||reviewing||needsRefresh||!foreground||
      (!unit.enabled&&unit.baseQuantity==null)?null:()=>change(unit),
      child:Text(unit.enabled?'إيقاف':'تفعيل')),
  ));
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);query.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('وحدات البيع')),
    body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
      Text(current.name,style:Theme.of(context).textTheme.titleLarge),
      Card(child:ListTile(leading:const Icon(Icons.inventory_2_outlined),
        title:Text('وحدة المخزون: ${current.unit}'),subtitle:const Text('ثابتة في هذه الشاشة'))),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      if(needsRefresh)TextButton(onPressed:()=>Navigator.pop(context),child:const Text('العودة لتحديث الصنف')),
      if(page!=null&&!needsRefresh)...[
        const SizedBox(height:8),
        Text('الوحدات المفعلة',style:Theme.of(context).textTheme.titleMedium),
        if(page!.configured.isEmpty)const Text('لا توجد وحدات إضافية.'),
        for(final unit in page!.configured)tile(unit),
        const SizedBox(height:12),
        TextField(controller:query,maxLength:100,enabled:!busy&&!reviewing,
          onSubmitted:(_)=>load(),decoration:InputDecoration(labelText:'البحث عن وحدة متوافقة',
            suffixIcon:IconButton(tooltip:'بحث الوحدات',onPressed:busy||reviewing?null:()=>load(),
              icon:const Icon(Icons.search)))),
        for(final unit in page!.rows.where((u)=>!u.enabled))tile(unit),
        if(page!.next!=null)TextButton(onPressed:busy||reviewing?null:()=>load(after:page!.next!),
          child:const Text('وحدات أخرى')),
        const Text('تُستخدم وحدات أودو الموجودة فقط. إنشاء وحدة عامة أو تعديل معاملها يتم من إعدادات أودو.'),
      ],
    ])));
}
