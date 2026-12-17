import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'statement_service.dart' show statementDate, validStatementPeriod,parseStatementDate;
import 'remote_catalog_panel.dart' show formatOdooQuantity;

class StockHistoryPanel extends StatefulWidget {
  final StockHistoryService service;
  final int company,warehouse;
  final StockBalance product;
  const StockHistoryPanel({super.key,required this.service,required this.company,
    required this.warehouse,required this.product});
  @override
  State<StockHistoryPanel> createState()=>_StockHistoryPanelState();
}
class _StockHistoryPanelState extends State<StockHistoryPanel> with WidgetsBindingObserver {
  late String start,end;
  String direction='all';
  StockHistoryPage? page;
  bool busy=false,foreground=true;
  int generation=0;
  String? notice;
  static const labels={'all':'الكل','in':'دخول','out':'خروج','internal':'داخلي','inventory':'جرد'};
  @override
  void initState(){
    super.initState();
    final now=DateTime.now().toUtc();
    end=statementDate(now);start=statementDate(now.subtract(const Duration(days:29)));
    WidgetsBinding.instance.addObserver(this);load();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){
      generation++;
      setState((){busy=false;page=null;notice=null;});
    }else{load();}
  }
  Future<void> load({int? before})async{
    if(busy||!foreground||!validStatementPeriod(start,end))return;
    final token=++generation;
    setState((){busy=true;page=null;notice=null;});
    try{
      final result=await widget.service.stockHistory(widget.company,widget.warehouse,
        widget.product,start,end,direction,before:before);
      if(mounted&&foreground&&token==generation)setState(()=>page=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر قراءة سجل الحركات الأصلي.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  Future<void> chooseDate(bool from)async{
    if(busy||!foreground)return;
    final token=generation;
    final now=DateTime.now().toUtc();
    final chosen=await showDatePicker(context:context,
      initialDate:parseStatementDate(from?start:end)!,
      firstDate:DateTime(2000),lastDate:DateTime(now.year+1,12,31));
    if(!mounted||!foreground||token!=generation||chosen==null)return;
    final a=from?statementDate(chosen):start,b=from?end:statementDate(chosen);
    if(!validStatementPeriod(a,b)){
      setState(()=>notice='اختر فترة صحيحة لا تتجاوز 367 يوماً.');return;
    }
    setState((){start=a;end=b;});await load();
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);super.dispose();}
  Widget movement(StockMovement row){
    final color=row.delta>0?Colors.green.shade700:row.delta<0?
      Theme.of(context).colorScheme.error:Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Icon(row.direction=='in'?Icons.south_west:row.direction=='out'?Icons.north_east:Icons.swap_horiz,color:color),
          const SizedBox(width:8),
          Expanded(child:Text(row.inventory?'تسوية جرد · ${labels[row.direction]}':labels[row.direction]!,
            style:Theme.of(context).textTheme.titleMedium)),
          Text('${row.delta>0?'+':''}${formatOdooQuantity(row.delta)} ${widget.product.unit}',
            style:TextStyle(color:color,fontWeight:FontWeight.bold)),
        ]),
        Text('الكمية المنقولة: ${formatOdooQuantity(row.quantity)} ${widget.product.unit}'),
        Text('من: ${row.source}'),Text('إلى: ${row.destination}'),
        if(row.reference.isNotEmpty)Text('المرجع: ${row.reference}'),
        Text('${row.date} UTC',style:Theme.of(context).textTheme.bodySmall),
      ])));
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('حركات المخزون'),actions:[
      IconButton(tooltip:'تحديث الحركات',onPressed:busy?null:()=>load(),icon:const Icon(Icons.refresh)),
    ]),
    body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.all(8),child:Text(widget.product.name,
        style:Theme.of(context).textTheme.titleLarge)),
      Row(children:[
        Expanded(child:TextButton(onPressed:busy?null:()=>chooseDate(true),child:Text('من $start'))),
        Expanded(child:TextButton(onPressed:busy?null:()=>chooseDate(false),child:Text('إلى $end'))),
      ]),
      SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
        for(final entry in labels.entries)Padding(padding:const EdgeInsets.all(4),child:ChoiceChip(
          label:Text(entry.value),selected:direction==entry.key,onSelected:busy?null:(v){
            if(v){setState(()=>direction=entry.key);load();}
          })),
      ])),
      const Text('حركات منفذة فقط، بترتيب رقم السجل التنازلي. النقل الداخلي لا يغير رصيد المستودع.'),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      Expanded(child:ListView(padding:const EdgeInsets.all(8),children:[
        if(page?.rows.isEmpty==true)const Text('لا توجد حركات مطابقة.'),
        for(final item in page?.rows??const <StockMovement>[])movement(item),
        if(page?.next!=null)TextButton(onPressed:busy?null:()=>load(before:page!.next!),
          child:const Text('حركات أقدم في ترتيب السجل')),
      ])),
    ])));
}
