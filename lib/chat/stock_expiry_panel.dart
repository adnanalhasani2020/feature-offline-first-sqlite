import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity;

class StockExpiryPanel extends StatefulWidget {
  final StockExpiryService service;
  final int company,warehouse;
  final bool embedded;
  const StockExpiryPanel({super.key,required this.service,required this.company,required this.warehouse,this.embedded=false});
  @override
  State<StockExpiryPanel> createState()=>_StockExpiryPanelState();
}
class _StockExpiryPanelState extends State<StockExpiryPanel> with WidgetsBindingObserver {
  final query=TextEditingController();
  String status='attention';
  int days=30,generation=0;
  StockExpiryPage? page;
  bool busy=false,foreground=true;
  String? notice;
  static const labels={'attention':'تحتاج مراجعة','expired':'منتهية','soon':'قريبة الانتهاء أو التنبيه','missing':'دون تاريخ','removal':'حان السحب','all':'الكل'};
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){generation++;setState((){page=null;busy=false;});}
    else{load();}
  }
  Future<void> load({int after=0})async{
    if(busy||!foreground)return;
    final token=++generation;
    setState((){busy=true;page=null;notice=null;});
    try{
      final result=await widget.service.stockExpiry(widget.company,widget.warehouse,status,days,query.text.trim(),after:after);
      if(mounted&&foreground&&token==generation)setState(()=>page=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر تحميل تواريخ الصلاحية. تحقق من الاتصال والصلاحيات.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);query.dispose();super.dispose();}
  Widget lotCard(StockExpiryRow row){
    final color=row.state=='expired'?Theme.of(context).colorScheme.error:
      row.state=='valid'?Colors.green.shade700:Colors.orange.shade800;
    return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Expanded(child:Text(row.product,style:Theme.of(context).textTheme.titleMedium)),
          Icon(row.state=='valid'?Icons.check_circle_outline:Icons.warning_amber_rounded,color:color),
        ]),
        Text(labels[row.state]??'ضمن الصلاحية',style:TextStyle(color:color,fontWeight:FontWeight.w600)),
        Text('الدفعة: ${row.lot.isEmpty?'غير مسجلة':row.lot}'),
        Text(row.location),
        const SizedBox(height:6),
        Text('فعلي: ${formatOdooQuantity(row.quantity)} ${row.unit} · محجوز: ${formatOdooQuantity(row.reserved)}'),
        Text('انتهاء الصلاحية: ${row.expiration??'غير مسجل'}'),
        if(row.bestBefore!=null)Text('الأفضل قبل: ${row.bestBefore}'),
        if(row.alert!=null)Text('تاريخ التنبيه: ${row.alert}'),
        if(row.removal!=null)Text('تاريخ السحب: ${row.removal}'),
        if(row.removalDue)Text('حان موعد السحب من المخزون وفق أودو.',style:TextStyle(color:Theme.of(context).colorScheme.error)),
      ])));
  }
  @override
  Widget build(BuildContext context){
    final refresh=IconButton(tooltip:'تحديث الصلاحية',onPressed:busy?null:()=>load(),icon:const Icon(Icons.refresh));
    final content=Column(children:[
      if(widget.embedded)Align(alignment:AlignmentDirectional.centerEnd,child:refresh),
      Padding(padding:const EdgeInsets.fromLTRB(12,8,12,0),child:TextField(
        controller:query,enabled:!busy,maxLength:100,onSubmitted:(_)=>load(),
        decoration:InputDecoration(labelText:'الصنف أو رقم الدفعة أو الباركود',counterText:'',
          suffixIcon:IconButton(tooltip:'بحث',onPressed:busy?null:()=>load(),icon:const Icon(Icons.search))))),
      Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        Expanded(child:DropdownButtonFormField<String>(value:status,isExpanded:true,
          decoration:const InputDecoration(labelText:'الحالة'),
          items:[for(final e in labels.entries)DropdownMenuItem(value:e.key,child:Text(e.value))],
          onChanged:busy?null:(v){if(v!=null){setState(()=>status=v);load();}})),
        const SizedBox(width:8),
        Expanded(child:DropdownButtonFormField<int>(value:days,isExpanded:true,
          decoration:const InputDecoration(labelText:'الفترة القادمة'),
          items:[for(final d in expiryDays)DropdownMenuItem(value:d,child:Text('$d يوم'))],
          onChanged:busy?null:(v){if(v!=null){setState(()=>days=v);load();}})),
      ])),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Padding(padding:const EdgeInsets.all(8),child:Text(notice!)),
      if(page?.supported==false)const Padding(padding:EdgeInsets.all(12),child:Text(
        'وحدة صلاحية المنتجات product_expiry غير مثبتة في أودو. فعّلها واضبط تتبع الدفعات وتواريخ الصلاحية أولاً.')),
      if(page?.supported==true)Padding(padding:const EdgeInsets.all(6),child:Text('آخر قراءة: ${page!.asOf} UTC')),
      Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(page?.supported==true&&page!.rows.isEmpty)const Text('لا توجد أرصدة مطابقة للفترة والحالة المحددتين.'),
        for(final row in page?.rows??const <StockExpiryRow>[])lotCard(row),
        if(page?.next!=null)TextButton(onPressed:busy?null:()=>load(after:page!.next!),child:const Text('دفعات أخرى')),
        const Text('التقرير للتنبيه والمراجعة فقط. لا يسحب البضاعة ولا يغيّر المخزون تلقائياً. التواريخ بتوقيت UTC.'),
      ])),
    ]);
    if(widget.embedded)return content;
    return Scaffold(appBar:AppBar(title:const Text('صلاحية المنتجات'),actions:[refresh]),
      body:SafeArea(child:content));
  }
}
