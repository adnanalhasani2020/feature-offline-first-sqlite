import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity;

class SupplierReturnDispatchPanel extends StatefulWidget {
  final SupplierReturnDispatchService service;
  final int company,warehouse,receipt,returned;
  const SupplierReturnDispatchPanel({super.key,required this.service,required this.company,
    required this.warehouse,required this.receipt,required this.returned});
  @override
  State<SupplierReturnDispatchPanel> createState()=>_SupplierReturnDispatchPanelState();
}
class _SupplierReturnDispatchPanelState extends State<SupplierReturnDispatchPanel> with WidgetsBindingObserver {
  ReturnDispatchPreview? preview;
  bool busy=false,reviewing=false,foreground=true,attempted=false;
  int generation=0;
  String? notice;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){generation++;setState((){preview=null;busy=false;reviewing=false;});}
    else if(!attempted){load();}
  }
  Future<void> load()async{
    if(busy||reviewing||!foreground||attempted)return;
    final token=++generation;
    setState((){busy=true;preview=null;notice=null;});
    try{
      final result=await widget.service.returnDispatchOptions(widget.company,widget.warehouse,widget.receipt,widget.returned);
      if(mounted&&foreground&&token==generation)setState(()=>preview=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر قراءة المرتجع. راجع حالته أو تفاصيله في أودو.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  Future<void> confirm()async{
    final value=preview;
    if(busy||reviewing||attempted||!foreground||value==null||!value.canDispatch)return;
    final token=++generation;
    setState(()=>reviewing=true);
    final ok=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:const Text('تأكيد إخراج البضاعة للمورد'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(value.number),
        for(final row in value.rows)Text('${row.product}: ${formatOdooQuantity(row.quantity)} ${row.unit}'),
        const Text('أكد فقط إذا كانت البضاعة قد سُلّمت للمورد فعلياً. سيعتمد أودو حركة الخروج الأصلية، وقد يتأثر تقييم المخزون. لا ينشئ هذا الإجراء إشعاراً دائناً للمورد.'),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('تأكيد خروج البضاعة'))]));
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>reviewing=false);
    if(ok!=true)return;
    setState((){busy=true;attempted=true;notice=null;});
    try{
      await widget.service.dispatchSupplierReturn(widget.company,widget.warehouse,widget.receipt,widget.returned,value);
      if(mounted&&foreground&&token==generation)Navigator.pop(context,true);
    }catch(_){
      if(mounted&&token==generation)setState((){
        preview=null;
        notice='لم يتأكد اعتماد المرتجع. ارجع وحدّث حالته قبل أي محاولة أخرى.';
      });
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('اعتماد المرتجع'),actions:[
    IconButton(tooltip:'تحديث الرصيد',onPressed:busy||reviewing||attempted?null:load,icon:const Icon(Icons.refresh)),
  ]),body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
    if(busy)const LinearProgressIndicator(),
    if(notice!=null)Text(notice!),
    if(preview!=null)...[
      Text(preview!.number,style:Theme.of(context).textTheme.titleLarge),
      for(final row in preview!.rows)Card(child:ListTile(
        leading:Icon(row.eligible?Icons.check_circle_outline:Icons.warning_amber_outlined),
        title:Text(row.product),
        subtitle:Text('مرتجع: ${formatOdooQuantity(row.quantity)} ${row.unit}\nمتاح في موقع الخروج: ${formatOdooQuantity(row.available)} ${row.unit}'),
      )),
      if(!preview!.canDispatch)const Text('الرصيد غير كافٍ أو يتطلب مراجعة في أودو.'),
      FilledButton(onPressed:busy||reviewing||attempted||!preview!.canDispatch?null:confirm,
        child:const Text('مراجعة واعتماد المرتجع')),
      const Text('الاعتماد للمرتجعات البسيطة فقط، ولا يتجاوز الحجوزات أو يفرض مخزوناً سالباً.'),
    ],
    if(attempted&&!busy)TextButton(onPressed:()=>Navigator.pop(context),child:const Text('العودة لتحديث المرتجعات')),
  ])));
}
