import 'package:flutter/material.dart';
import 'stock_admin.dart';
import 'supplier_return_dispatch_panel.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity,parseOdooQuantity;

class SupplierReturnPanel extends StatefulWidget {
  final SupplierReturnService service;
  final int company,warehouse,receipt;
  const SupplierReturnPanel({super.key,required this.service,required this.company,required this.warehouse,required this.receipt});
  @override
  State<SupplierReturnPanel> createState()=>_SupplierReturnPanelState();
}
class _SupplierReturnPanelState extends State<SupplierReturnPanel> with WidgetsBindingObserver {
  SupplierReturnOptions? options;
  final inputs=<int,String>{};
  bool busy=false,reviewing=false,foreground=true,attempted=false;
  int generation=0;
  String? notice;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){generation++;setState((){options=null;inputs.clear();busy=false;reviewing=false;});}
    else if(!attempted){load();}
  }
  Future<void> load()async{
    if(busy||reviewing||!foreground)return;
    final token=++generation;
    setState((){busy=true;options=null;inputs.clear();notice=null;});
    try{
      final result=await widget.service.supplierReturnOptions(widget.company,widget.warehouse,widget.receipt);
      if(mounted&&foreground&&token==generation)setState(()=>options=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر قراءة المرتجعات. قد تتطلب العملية مراجعة في أودو.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  Future<void> openDispatch(SupplierReturnRef item)async{
    final service=widget.service;
    if(busy||reviewing||!foreground||item.state!='draft'||service is! SupplierReturnDispatchService)return;
    final result=await Navigator.of(context).push<bool>(MaterialPageRoute(builder:(_)=>
      SupplierReturnDispatchPanel(service:service as SupplierReturnDispatchService,company:widget.company,
        warehouse:widget.warehouse,receipt:widget.receipt,returned:item.id)));
    if(!mounted||!foreground)return;
    await load();
    if(result==true&&mounted&&foreground)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('تم تأكيد خروج المرتجع في أودو.')));
  }
  Map<int,num>? quantities(){
    final value=options;
    if(value==null||!value.canCreate)return null;
    final result=<int,num>{};
    for(final row in value.rows){
      final qty=parseOdooQuantity(inputs[row.id]??'0',value.precision,allowZero:true);
      if(qty==null||qty>row.remaining)return null;
      result[row.id]=qty;
    }
    return result.values.any((v)=>v>0)?result:null;
  }
  Future<void> confirm()async{
    final value=options,amounts=quantities();
    if(busy||reviewing||attempted||!foreground||value==null||amounts==null)return;
    final token=++generation;
    setState(()=>reviewing=true);
    final ok=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:const Text('مراجعة مسودة المرتجع'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        for(final row in value.rows.where((r)=>amounts[r.id]!>0))
          Text('${row.product}: ${formatOdooQuantity(amounts[row.id]!)} ${row.unit}'),
        const Text('تُنشأ مسودة مرتبطة بالاستلام الأصلي. لا يخرج المخزون ولا يصدر إشعار دائن بمجرد إنشاء المسودة.'),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('إنشاء مسودة'))]));
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>reviewing=false);
    if(ok!=true)return;
    setState((){busy=true;attempted=true;notice=null;});
    try{
      final number=await widget.service.createSupplierReturn(widget.company,widget.warehouse,widget.receipt,value,Map.unmodifiable(amounts));
      if(mounted&&foreground&&token==generation)Navigator.pop(context,number);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='لم يتأكد إنشاء المرتجع. حدّث البيانات وراجع المرتجعات الموجودة قبل إجراء جديد.');
    }finally{if(mounted&&token==generation)setState(()=>busy=false);}
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('إرجاع للمورد')),
    body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
      const Text('المرتجع مرتبط بعملية الاستلام الأصلية، وليس فاتورة أو تسوية جرد.'),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Text(notice!),
      if(attempted&&!busy)TextButton(onPressed:()=>Navigator.pop(context),child:const Text('العودة لمراجعة الاستلام')),
      if(options!=null)...[
        for(final row in options!.rows)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(row.product,style:Theme.of(context).textTheme.titleMedium),
            Text('مستلم: ${formatOdooQuantity(row.received)} ${row.unit}'),
            Text('مرتجع منفذ: ${formatOdooQuantity(row.returned)} · قيد الإرجاع: ${formatOdooQuantity(row.pending)}'),
            Text('الحد المتبقي: ${formatOdooQuantity(row.remaining)} ${row.unit}'),
            if(options!.canCreate&&!attempted&&row.remaining>0)TextFormField(
              key:ValueKey(row.id),initialValue:inputs[row.id]??'0',enabled:!busy&&!reviewing,maxLength:32,
              keyboardType:const TextInputType.numberWithOptions(decimal:true),
              decoration:InputDecoration(labelText:'كمية المرتجع — ${row.unit}'),
              onChanged:(v)=>setState(()=>inputs[row.id]=v)),
          ]))),
        if(options!.returns.isNotEmpty)...[
          const Text('المرتجعات المرتبطة'),
          for(final item in options!.refs)ListTile(
            leading:const Icon(Icons.assignment_return_outlined),title:Text(item.number),
            subtitle:Text(item.state=='done'?'منفذ':item.state=='draft'?'مسودة':'غير منفذ'),
            trailing:item.state=='draft'&&widget.service is SupplierReturnDispatchService?
              OutlinedButton(onPressed:busy||reviewing?null:()=>openDispatch(item),child:const Text('اعتماد')):null),
        ],
        if(!options!.canCreate)const Text('لا يمكن إنشاء مرتجع إضافي حالياً. راجع الكميات أو المرتجع المفتوح في أودو.'),
        if(options!.canCreate&&!attempted)FilledButton(onPressed:busy||reviewing||quantities()==null?null:confirm,
          child:const Text('مراجعة المرتجع')),
      ],
    ])));
}
