import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity,parseOdooQuantity;

class StockScrapPanel extends StatefulWidget {
  final StockScrapService service;
  final int company,warehouse;
  final StockBalance product;
  const StockScrapPanel({super.key,required this.service,required this.company,
    required this.warehouse,required this.product});
  @override
  State<StockScrapPanel> createState()=>_StockScrapPanelState();
}
class _StockScrapPanelState extends State<StockScrapPanel> with WidgetsBindingObserver {
  StockScrapOptions? options;
  ScrapLocation? selected;
  int? reason;
  final quantity=TextEditingController();
  bool busy=false,reviewing=false,attempted=false,foreground=true;
  int generation=0;
  String? notice;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){
      generation++;
      setState((){options=null;selected=null;reason=null;quantity.clear();busy=false;reviewing=false;});
    }else if(!attempted){load();}
  }
  Future<void> load()async{
    if(busy||reviewing||attempted||!foreground)return;
    final token=++generation;
    setState((){busy=true;options=null;selected=null;reason=null;quantity.clear();notice=null;});
    try{
      final result=await widget.service.stockScrapOptions(widget.company,widget.warehouse,widget.product);
      if(mounted&&foreground&&token==generation)setState(()=>options=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر قراءة مواقع الإتلاف. تحقق من الإعدادات والصلاحيات في أودو.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  num? get amount=>parseOdooQuantity(quantity.text,options?.precision);
  bool get ready=>!busy&&!reviewing&&!attempted&&foreground&&selected?.eligible==true&&
    reason!=null&&amount!=null&&amount!>0&&amount!<=selected!.available;
  Future<void> confirm()async{
    if(!ready)return;
    final row=selected!,qty=amount!,why=reason!,value=options!,token=++generation;
    final label=value.reasons.firstWhere((r)=>r.id==why).name;
    setState(()=>reviewing=true);
    final ok=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:const Text('تأكيد إتلاف البضاعة'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(widget.product.name),Text('${formatOdooQuantity(qty)} ${widget.product.unit}'),
          Text('من: ${row.location}'),Text('إلى: ${value.destination}'),Text('السبب: $label'),
          const Text('سيتم تسجيل حركة إتلاف أصلية في أودو وإخراج الكمية من المخزون القابل للبيع. قد يؤثر الإتلاف على تقييم المخزون.'),
        ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('اعتماد الإتلاف'))]));
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>reviewing=false);
    if(ok!=true)return;
    setState((){busy=true;attempted=true;notice=null;});
    try{
      final reference=await widget.service.applyStockScrap(widget.company,widget.warehouse,widget.product,row,qty,why);
      if(mounted&&foreground&&token==generation)Navigator.pop(context,reference);
    }catch(_){
      if(mounted&&token==generation)setState((){
        options=null;selected=null;notice='لم يتأكد الإتلاف. راجع سجل الحركات وحدّث المخزون قبل محاولة أخرى.';
      });
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);quantity.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('البضائع التالفة'),actions:[
      IconButton(tooltip:'تحديث الرصيد',onPressed:busy||reviewing||attempted?null:load,icon:const Icon(Icons.refresh)),
    ]),
    body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
      Text(widget.product.name,style:Theme.of(context).textTheme.titleLarge),
      const Text('سجل التالف أو غير الصالح للبيع من المخزون الموجود فعلياً.'),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      if(options!=null)...[
        Text('موقع الإتلاف: ${options!.destination}'),
        if(options!.reasons.isEmpty)const Text('لم تُضبط أسباب الإتلاف في أودو.'),
        if(options!.rows.isEmpty)const Text('لا توجد أرصدة مؤهلة في المستودع.'),
        for(final row in options!.rows)Card(child:ListTile(
          title:Text(row.location),
          subtitle:Text('متاح: ${formatOdooQuantity(row.available)} ${widget.product.unit}'),
          leading:Icon(selected?.id==row.id?Icons.radio_button_checked:Icons.radio_button_unchecked),
          enabled:row.eligible&&!busy&&!reviewing&&!attempted,
          onTap:()=>setState((){selected=row;quantity.clear();}),
        )),
        if(selected!=null)...[
          TextField(controller:quantity,maxLength:32,enabled:!busy&&!reviewing&&!attempted,
            keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:'الكمية التالفة — ${widget.product.unit}'),
            onChanged:(_)=>setState((){})),
          DropdownButtonFormField<int>(value:reason,isExpanded:true,
            decoration:const InputDecoration(labelText:'سبب الإتلاف'),
            items:[for(final item in options!.reasons)DropdownMenuItem(value:item.id,child:Text(item.name))],
            onChanged:busy||reviewing||attempted?null:(id)=>setState(()=>reason=id)),
          if(amount!=null&&amount!>selected!.available)const Text('الكمية تتجاوز الرصيد المتاح.'),
          const SizedBox(height:12),
          FilledButton(onPressed:ready?confirm:null,child:const Text('مراجعة الإتلاف')),
        ],
      ],
      if(attempted&&!busy)TextButton(onPressed:()=>Navigator.pop(context),child:const Text('العودة لتحديث المخزون')),
      const Text('الدفعات والأرقام التسلسلية والطرود والأرصدة المحجوزة تُعالج في أودو.'),
    ])));
}
