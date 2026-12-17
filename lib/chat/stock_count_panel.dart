import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'remote_catalog_panel.dart' show parseOdooQuantity,formatOdooQuantity;

class StockCountPanel extends StatefulWidget {
  final StockCountService service;
  final int company,warehouse;
  final StockBalance product;
  const StockCountPanel({super.key,required this.service,required this.company,
    required this.warehouse,required this.product});
  @override
  State<StockCountPanel> createState()=>_StockCountPanelState();
}
class _StockCountPanelState extends State<StockCountPanel> with WidgetsBindingObserver {
  StockCountOptions? options;
  StockCountRow? row;
  final quantity=TextEditingController(),reason=TextEditingController();
  bool busy=false,reviewing=false,foreground=true,attempted=false;
  String? notice;
  int generation=0;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){
      generation++;
      setState((){options=null;row=null;busy=false;reviewing=false;quantity.clear();reason.clear();});
    }else if(!attempted){load();}
  }
  Future<void> load()async{
    if(busy||attempted||!foreground)return;
    final token=++generation;
    setState((){busy=true;notice=null;options=null;});
    try{
      final value=await widget.service.stockCountOptions(widget.company,widget.warehouse,widget.product);
      if(mounted&&token==generation&&foreground)setState(()=>options=value);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر قراءة مواقع الجرد. تحقق من صلاحية مسؤول المخزون.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  num? get counted=>parseOdooQuantity(quantity.text,options?.precision,allowZero:true);
  bool get canSave=>!busy&&!reviewing&&!attempted&&foreground&&row!=null&&row!.canCount&&
    counted!=null&&counted!=row!.quantity&&reason.text.trim().isNotEmpty&&reason.text.trim().length<=200;
  Future<void> apply()async{
    if(!canSave)return;
    final selected=row!,value=counted!,why=reason.text.trim(),token=++generation;
    setState(()=>reviewing=true);
    final ok=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:const Text('اعتماد فرق الجرد'),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(widget.product.name),Text(selected.location),
        Text('قبل: ${formatOdooQuantity(selected.quantity)} ${widget.product.unit}'),
        Text('الجرد الفعلي: ${formatOdooQuantity(value)}'),
        Text('الفرق: ${formatOdooQuantity(value-selected.quantity)}'),
        Text('السبب: $why'),
        const Text('سينشئ أودو حركة تسوية مخزون أصلية، وقد تؤثر على التقييم المحاسبي. لا تستخدم الجرد بدل فاتورة الشراء.'),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('تأكيد التسوية')),
      ],
    ));
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>reviewing=false);
    if(ok!=true)return;
    setState((){busy=true;attempted=true;notice=null;});
    try{
      await widget.service.applyStockCount(widget.company,widget.warehouse,widget.product,selected,value,why);
      if(mounted&&token==generation&&foreground)Navigator.pop(context,true);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='لم يتأكد اعتماد الجرد. حدّث المخزون وراجع الحركات قبل إعادة المحاولة.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);quantity.dispose();reason.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('جرد الصنف')),
    body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
      Text(widget.product.name,style:Theme.of(context).textTheme.titleLarge),
      Text('وحدة الجرد: ${widget.product.unit}'),
      const Text('الجرد هنا للرصيد الموجود في موقع محدد دون حجوزات أو دفعات أو طرود.'),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      if(attempted&&!busy)TextButton(onPressed:()=>Navigator.pop(context),child:const Text('العودة لتحديث المخزون')),
      if(options?.rows.isEmpty==true)const Text('لا يوجد رصيد مؤهل. استخدم عمليات المخزون الأصلية لإنشاء الرصيد أو معالجة الدفعات.'),
      for(final item in options?.rows??const <StockCountRow>[])
        Card(child:ListTile(title:Text(item.location),
          subtitle:Text('فعلي: ${formatOdooQuantity(item.quantity)} · محجوز: ${formatOdooQuantity(item.reserved)}'),
          trailing:Icon(row?.id==item.id?Icons.check_circle:Icons.radio_button_unchecked),
          enabled:!busy&&!reviewing&&!attempted&&item.canCount,
          onTap:()=>setState((){row=item;quantity.text=formatOdooQuantity(item.quantity);reason.clear();}))),
      if(row!=null)...[
        TextField(controller:quantity,maxLength:32,enabled:!busy&&!reviewing&&!attempted,
          decoration:InputDecoration(labelText:'الكمية المعدودة — ${widget.product.unit}'),
          keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(_)=>setState((){})),
        if(counted!=null)Text('فرق الجرد: ${formatOdooQuantity(counted!-row!.quantity)}'),
        TextField(controller:reason,maxLength:200,enabled:!busy&&!reviewing&&!attempted,
          decoration:const InputDecoration(labelText:'سبب التسوية'),onChanged:(_)=>setState((){})),
        FilledButton(onPressed:canSave?apply:null,child:const Text('مراجعة فرق الجرد')),
      ],
    ])));
}
