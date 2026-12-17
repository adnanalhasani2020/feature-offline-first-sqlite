import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'supplier_return_panel.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity, parseOdooQuantity;

String receiptStateLabel(String state)=>const {'waiting':'بانتظار عملية سابقة','confirmed':'بانتظار التجهيز',
  'assigned':'جاهز','done':'تم الاستلام','draft':'مسودة'}[state]??state;

class StockReceiptPanel extends StatefulWidget {
  final StockReceiptService service;
  final int company,warehouse;
  const StockReceiptPanel({super.key,required this.service,required this.company,required this.warehouse});
  @override
  State<StockReceiptPanel> createState()=>_StockReceiptPanelState();
}
class _StockReceiptPanelState extends State<StockReceiptPanel> with WidgetsBindingObserver {
  final query=TextEditingController();
  String status='open',term='';
  StockReceiptPage? page;
  StockReceiptDetail? detail;
  int? selected;
  bool busy=false,foreground=true,editing=false,reviewing=false;
  final inputs=<int,String>{};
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
      setState((){page=null;detail=null;busy=false;notice=null;editing=false;reviewing=false;inputs.clear();});
    }else if(selected!=null){open(selected!);}else{load();}
  }
  Future<void> load({int? before})async{
    if(busy||reviewing||!foreground)return;
    final token=++generation;
    if(before==null)term=query.text.trim();
    setState((){busy=true;page=null;detail=null;selected=null;notice=null;editing=false;inputs.clear();});
    try{
      final result=await widget.service.stockReceipts(widget.company,widget.warehouse,status,term,before:before);
      if(mounted&&foreground&&token==generation)setState(()=>page=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر تحميل عمليات الاستلام.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  Future<void> open(int id)async{
    if(busy||!foreground)return;
    final token=++generation;
    setState((){selected=id;detail=null;busy=true;notice=null;editing=false;inputs.clear();});
    try{
      final result=await widget.service.stockReceipt(widget.company,widget.warehouse,id);
      if(mounted&&foreground&&token==generation)setState(()=>detail=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر قراءة تفاصيل الاستلام.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  Future<void> openReturn()async{
    final service=widget.service,value=detail;
    if(busy||reviewing||!foreground||value==null||value.receipt.state!='done'||service is! SupplierReturnService)return;
    final number=await Navigator.of(context).push<String>(MaterialPageRoute(builder:(_)=>SupplierReturnPanel(
      service:service as SupplierReturnService,company:widget.company,warehouse:widget.warehouse,receipt:value.receipt.id)));
    if(!mounted||!foreground)return;
    await open(value.receipt.id);
    if(number!=null&&mounted&&foreground)ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content:Text('تم إنشاء مسودة المرتجع: $number')));
  }
  Map<int,num>? reviewedQuantities(){
    final value=detail;
    if(value==null||value.revision==null)return null;
    final quantities=<int,num>{};
    for(final line in value.lines){
      final qty=parseOdooQuantity(inputs[line.id]??'',value.precision,allowZero:true);
      if(qty==null||qty>line.demand)return null;
      quantities[line.id]=qty;
    }
    return quantities.values.any((q)=>q>0)?quantities:null;
  }
  Future<void> confirmReceipt()async{
    final service=widget.service,value=detail,quantities=reviewedQuantities();
    if(busy||reviewing||!foreground||!editing||service is! StockReceiptValidationService||
      value==null||quantities==null)return;
    final token=++generation;
    setState(()=>reviewing=true);
    final ok=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:const Text('مراجعة الاستلام الفعلي'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          for(final line in value.lines)Padding(padding:const EdgeInsets.only(bottom:8),child:Text(
            '${line.product}: استلام ${formatOdooQuantity(quantities[line.id]!)} ${line.unit}، متبقٍ ${formatOdooQuantity(line.demand-quantities[line.id]!)}')),
          const Text('سيعتمد أودو المستلم فقط، ويبقي كل كمية ناقصة في استلام لاحق. لا تنشأ فاتورة مورد تلقائياً من التطبيق.'),
        ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('رجوع')),
        FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('تأكيد الاستلام')),
      ]));
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>reviewing=false);
    if(ok!=true)return;
    setState((){busy=true;editing=false;inputs.clear();notice=null;});
    try{
      final result=await (service as StockReceiptValidationService).validateReceipt(
        widget.company,widget.warehouse,value,Map.unmodifiable(quantities));
      if(mounted&&token==generation&&foreground)setState((){
        detail=result;notice='تم تأكيد الاستلام في أودو.';
      });
    }catch(_){
      if(mounted&&token==generation)setState((){
        detail=null;notice='لم يتأكد الاستلام. حدّث العملية وراجع حالتها قبل المحاولة مرة أخرى.';
      });
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);query.dispose();super.dispose();}
  Widget summary(StockReceipt receipt,{bool link=true})=>Card(child:ListTile(
    leading:Icon(receipt.state=='done'?Icons.check_circle_outline:Icons.local_shipping_outlined),
    title:Text(receipt.number),
    subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(receiptStateLabel(receipt.state)),
      if(receipt.supplier.isNotEmpty)Text('المورد: ${receipt.supplier}'),
      if(receipt.origin.isNotEmpty)Text('المرجع: ${receipt.origin}'),
      if(receipt.receivedAt!=null)Text('الاستلام: ${receipt.receivedAt} UTC')
      else if(receipt.scheduled!=null)Text('الموعد: ${receipt.scheduled} UTC'),
    ]),
    trailing:link?const Icon(Icons.chevron_right):null,
    onTap:link&&!busy&&receipt.state!='draft'?()=>open(receipt.id):null,
  ));
  Widget metric(String label,num? amount,String unit)=>Expanded(child:Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(label,style:Theme.of(context).textTheme.labelSmall),
      Text(amount==null?'—':'${formatOdooQuantity(amount)} $unit',style:Theme.of(context).textTheme.titleMedium),
    ]));
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text(selected==null?'استلام الموردين':'تفاصيل الاستلام'),actions:[
      IconButton(tooltip:'تحديث الاستلام',onPressed:busy||reviewing?null:()=>selected==null?load():open(selected!),
        icon:const Icon(Icons.refresh)),
    ]),body:SafeArea(child:Column(children:[
      if(selected==null)...[
        Padding(padding:const EdgeInsets.all(12),child:TextField(controller:query,maxLength:100,enabled:!busy,
          onSubmitted:(_)=>load(),decoration:InputDecoration(labelText:'رقم الاستلام أو المورد أو المرجع',
            counterText:'',suffixIcon:IconButton(tooltip:'بحث الاستلام',onPressed:busy?null:()=>load(),icon:const Icon(Icons.search))))),
        Wrap(spacing:8,children:[
          for(final e in const {'open':'منتظرة','done':'مستلمة','all':'الكل'}.entries)
            ChoiceChip(label:Text(e.value),selected:status==e.key,onSelected:busy?null:(v){
              if(v){setState(()=>status=e.key);load();}
            }),
        ]),
      ]else TextButton.icon(onPressed:busy||reviewing?null:()=>load(),icon:const Icon(Icons.list),label:const Text('قائمة الاستلام')),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(selected==null)...[
          if(page?.rows.isEmpty==true)const Text('لا توجد عمليات استلام مطابقة.'),
          for(final item in page?.rows??const <StockReceipt>[])summary(item),
          if(page?.next!=null)TextButton(onPressed:busy?null:()=>load(before:page!.next!),child:const Text('عمليات أخرى')),
        ]else if(detail!=null)...[
          summary(detail!.receipt,link:false),
          Text('إلى: ${detail!.destination}'),
          if(detail!.revision!=null&&widget.service is StockReceiptValidationService&&!editing)
            FilledButton.icon(onPressed:busy||reviewing?null:()=>setState((){editing=true;inputs.clear();}),
              icon:const Icon(Icons.fact_check_outlined),label:const Text('تسجيل الاستلام الفعلي')),
          if(editing)const Text('أدخل العدد المستلم فعلياً لكل صنف، واكتب صفر للأصناف غير المستلمة.'),
          if(detail!.receipt.state=='done'&&widget.service is SupplierReturnService)
            OutlinedButton.icon(onPressed:busy||reviewing?null:openReturn,icon:const Icon(Icons.assignment_return_outlined),
              label:const Text('إرجاع للمورد')),
          if(detail!.lines.isEmpty)const Text('لا توجد أصناف في العملية.'),
          for(final line in detail!.lines)
            Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(line.product,style:Theme.of(context).textTheme.titleMedium),
              const SizedBox(height:8),
              Row(children:[
                metric('مطلوب',line.demand,line.unit),
                metric(line.received!=null?'مستلم فعلياً':'مجهز (غير مستلم)',line.received??line.prepared,line.unit),
              ]),
              if(editing)TextFormField(key:ValueKey('receipt:${detail!.receipt.id}:${line.id}'),
                initialValue:inputs[line.id]??'',enabled:!busy&&!reviewing,maxLength:32,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:InputDecoration(labelText:'مستلم فعلياً — ${line.unit}'),
                onChanged:(v)=>setState(()=>inputs[line.id]=v)),
              if(line.tracking!='none')Text(line.tracking=='lot'?'متتبع بالدفعة':'متتبع بالرقم التسلسلي'),
            ]))),
          if(editing)...[
            FilledButton(onPressed:busy||reviewing||reviewedQuantities()==null?null:confirmReceipt,
              child:const Text('مراجعة واعتماد الاستلام')),
            TextButton(onPressed:busy||reviewing?null:()=>setState((){editing=false;inputs.clear();}),
              child:const Text('إلغاء الإدخال')),
          ],
          if(detail!.backorders.isNotEmpty)...[
            Text('عمليات استكمال الكميات',style:Theme.of(context).textTheme.titleMedium),
            for(final item in detail!.backorders)summary(item),
          ],
        ],
        const Text('تُعتمد العمليات البسيطة المؤهلة فقط. الدفعات والطرود والاستلام المركب تُراجع في أودو.'),
      ])),
    ])));
}
