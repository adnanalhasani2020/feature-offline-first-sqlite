import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'stock_count_panel.dart';
import 'stock_scrap_panel.dart';
import 'stock_expiry_panel.dart';
import 'stock_history_panel.dart';
import 'stock_receipt_panel.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity;

class StockAdminPanel extends StatefulWidget {
  final StockAdminService service;
  final int company;
  final bool embedded;
  const StockAdminPanel({super.key,required this.service,required this.company,this.embedded=false});
  @override
  State<StockAdminPanel> createState()=>_StockAdminPanelState();
}
class _StockAdminPanelState extends State<StockAdminPanel> with WidgetsBindingObserver{
  final query=TextEditingController();
  List<StockWarehouse>? warehouses;
  StockAdminPage? page;
  int? warehouse;
  int generation=0;
  bool busy=false,foreground=true;
  String term='',filter='all';
  String? notice;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);loadWarehouses();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){
      generation++;
      setState((){busy=false;warehouses=null;page=null;warehouse=null;notice=null;});
    }else{loadWarehouses();}
  }
  Future<void> loadWarehouses()async{
    if(busy||!foreground)return;
    final token=++generation;
    setState((){busy=true;warehouses=null;page=null;warehouse=null;notice=null;});
    try{
      final rows=await widget.service.stockWarehouses(widget.company);
      if(!mounted||token!=generation||!foreground)return;
      setState(()=>warehouses=rows);
      if(rows.length==1){
        setState((){warehouse=rows.single.id;busy=false;});
        await load();
      }
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر تحميل المستودعات. تحقق من صلاحية المخزون وتثبيت الإضافة.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  Future<void> load({int after=0})async{
    final selected=warehouse;
    if(busy||selected==null||!foreground)return;
    if(after==0)term=query.text.trim();
    final token=++generation;
    setState((){busy=true;page=null;notice=null;});
    try{
      final result=await widget.service.stockAdminList(widget.company,selected,term,after:after);
      if(mounted&&token==generation&&foreground)setState(()=>page=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر قراءة المخزون الأصلي.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  Future<void> openReceipts()async{
    final service=widget.service,selected=warehouse;
    if(busy||!foreground||selected==null||service is! StockReceiptService)return;
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>StockReceiptPanel(
      service:service as StockReceiptService,company:widget.company,warehouse:selected)));
    if(mounted&&foreground)await load();
  }
  Future<void> openExpiry()async{
    final service=widget.service,selected=warehouse;
    if(busy||!foreground||selected==null||service is! StockExpiryService)return;
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>StockExpiryPanel(
      service:service as StockExpiryService,company:widget.company,warehouse:selected)));
  }
  Future<void> openScrap(StockBalance item)async{
    final service=widget.service,selected=warehouse;
    if(busy||!foreground||selected==null||!item.canCount||service is! StockScrapService)return;
    final reference=await Navigator.of(context).push<String>(MaterialPageRoute(builder:(_)=>StockScrapPanel(
      service:service as StockScrapService,company:widget.company,warehouse:selected,product:item)));
    if(!mounted||!foreground)return;
    await load();
    if(reference!=null&&mounted&&foreground)ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content:Text('تم تأكيد الإتلاف: $reference')));
  }
  Future<void> openHistory(StockBalance item)async{
    final service=widget.service,selected=warehouse;
    if(busy||!foreground||selected==null||service is! StockHistoryService)return;
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>StockHistoryPanel(
      service:service as StockHistoryService,company:widget.company,warehouse:selected,product:item)));
  }
  Future<void> openCount(StockBalance item) async{
    final service=widget.service,selected=warehouse;
    if(busy||!foreground||selected==null||!item.canCount||service is! StockCountService)return;
    final result=await Navigator.of(context).push<bool>(MaterialPageRoute(builder:(_)=>
      StockCountPanel(service:service as StockCountService,company:widget.company,warehouse:selected,product:item)));
    if(!mounted||!foreground)return;
    await load();
    if(result==true&&mounted&&foreground)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('تم تأكيد تسوية الجرد في أودو.')));
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);query.dispose();super.dispose();}
  Widget metric(String label,num value)=>Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:Theme.of(context).textTheme.labelSmall),
    Text(formatOdooQuantity(value),style:Theme.of(context).textTheme.titleMedium),
  ]));
  @override
  Widget build(BuildContext context){
    final rows=page?.rows.where((r)=>filter=='all'||(filter=='empty'?r.available<=0:r.reserved>0)).toList();
    final refresh=IconButton(tooltip:'تحديث المخزون',onPressed:busy?null:()=>warehouse==null?loadWarehouses():load(),
      icon:const Icon(Icons.refresh));
    final content=Column(children:[
      if(widget.embedded)Align(alignment:AlignmentDirectional.centerEnd,child:refresh),
      if(warehouses!=null)Padding(padding:const EdgeInsets.all(12),child:DropdownButtonFormField<int>(
        value:warehouse,isExpanded:true,decoration:const InputDecoration(labelText:'المستودع'),
        items:[for(final w in warehouses!)DropdownMenuItem(value:w.id,child:Text(w.name))],
        onChanged:busy?null:(id){setState(()=>warehouse=id);load();})),
      if(warehouses?.isEmpty==true)const Text('لا توجد مستودعات متاحة لهذه الشركة.'),
      if(warehouse!=null&&widget.service is StockReceiptService)
        FilledButton.tonalIcon(onPressed:busy?null:openReceipts,icon:const Icon(Icons.local_shipping_outlined),
          label:const Text('استلام بضائع الموردين')),
      if(warehouse!=null&&widget.service is StockExpiryService)
        OutlinedButton.icon(onPressed:busy?null:openExpiry,icon:const Icon(Icons.event_busy_outlined),
          label:const Text('صلاحية المنتجات')),
      if(warehouse!=null)Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:TextField(
        controller:query,maxLength:100,enabled:!busy,onSubmitted:(_)=>load(),
        decoration:InputDecoration(labelText:'اسم الصنف أو رمزه أو الباركود',counterText:'',
          suffixIcon:IconButton(tooltip:'بحث المخزون',onPressed:busy?null:()=>load(),icon:const Icon(Icons.search))))),
      if(page!=null)...[
        Text('تحديث أودو (UTC): ${page!.asOf}'),
        Wrap(spacing:8,children:[
          for(final entry in const {'all':'الكل','empty':'غير متاح','reserved':'محجوز'}.entries)
            ChoiceChip(label:Text(entry.value),selected:filter==entry.key,onSelected:(v){if(v)setState(()=>filter=entry.key);}),
        ]),
        const Text('الفلترة تخص الصفحة الحالية.'),
      ],
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(rows?.isEmpty==true)const Text('لا توجد أصناف مطابقة في هذه الصفحة.'),
        for(final item in rows??const <StockBalance>[])
          Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              Expanded(child:Text(item.name,style:Theme.of(context).textTheme.titleMedium)),
              Icon(item.available>0?Icons.check_circle_outline:Icons.warning_amber_rounded,
                color:item.available>0?Colors.green.shade700:Theme.of(context).colorScheme.error),
            ]),
            Text(item.unit),
            if(item.code.isNotEmpty)Text(item.code),
            const SizedBox(height:8),
            Row(children:[metric('فعلي',item.onHand),metric('محجوز',item.reserved),metric('متاح',item.available)]),
            if(item.available<0)const Text('رصيد متاح سالب — يحتاج مراجعة.'),
            if(widget.service is StockHistoryService)
              OutlinedButton.icon(onPressed:busy?null:()=>openHistory(item),
                icon:const Icon(Icons.history),label:const Text('حركات الصنف')),
            if(item.canCount&&widget.service is StockCountService)
              OutlinedButton.icon(onPressed:busy?null:()=>openCount(item),
                icon:const Icon(Icons.fact_check_outlined),label:const Text('جرد الصنف')),
            if(item.canCount&&widget.service is StockScrapService)
              OutlinedButton.icon(onPressed:busy?null:()=>openScrap(item),
                icon:const Icon(Icons.remove_circle_outline),label:const Text('تسجيل التالف')),
            if(item.tracking!='none')Text(item.tracking=='lot'?'متتبع بالدفعة':'متتبع بالرقم التسلسلي'),
          ]))),
        if(page?.next!=null)TextButton(onPressed:busy?null:()=>load(after:page!.next!),child:const Text('أصناف أخرى')),
        const Text('أرصدة أصلية داخل المستودع، لا تشمل مخزون الغير. تتم تسوية الجرد من شاشة مستقلة بعد التأكيد.'),
      ])),
    ]);
    if(widget.embedded)return content;
    return Scaffold(appBar:AppBar(title:const Text('مخزون البقالة'),actions:[refresh]),
      body:SafeArea(child:content));
  }
}
