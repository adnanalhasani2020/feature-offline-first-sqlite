import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'voucher_service.dart';
import 'voucher_settlement.dart';

class VoucherCrossCurrencyPanel extends StatefulWidget {
  final VoucherCrossCurrencyService service;
  final int account, company;
  final VoucherRow row;
  final VoidCallback close;
  final ValueChanged<VoucherRow> settled;
  const VoucherCrossCurrencyPanel({super.key,required this.service,required this.account,
    required this.company,required this.row,required this.close,required this.settled});
  @override
  State<VoucherCrossCurrencyPanel> createState()=>_VoucherCrossCurrencyPanelState();
}
class _VoucherCrossCurrencyPanelState extends State<VoucherCrossCurrencyPanel>{
  CrossCurrencyPage? page;
  CrossCurrencyPlan? selected;
  bool busy=false,verified=false,attempted=false;
  String? error;
  int generation=0;
  @override
  void initState(){super.initState();load();}
  Future<void> load({int? before}) async{
    if(busy||attempted)return;
    final token=++generation;
    setState((){busy=true;page=null;selected=null;verified=false;error=null;});
    try{
      final value=await widget.service.crossCurrencyOptions(widget.account,widget.company,widget.row,before:before);
      if(mounted&&generation==token)setState(()=>page=value);
    }catch(_){
      if(mounted&&generation==token)setState(()=>error='تعذر جلب الخيارات. تحقق من صلاحيات المحاسب وتفعيل العملات الأجنبية وسعر الصرف التاريخي في أودو.');
    }finally{
      if(mounted&&generation==token)setState(()=>busy=false);
    }
  }
  Future<void> confirm() async{
    final plan=selected;
    if(busy||attempted||!verified||plan==null)return;
    final token=++generation;
    setState((){busy=true;attempted=true;error=null;});
    try{
      final result=await widget.service.confirmCrossCurrency(widget.account,widget.company,widget.row,plan,confirmed:true);
      if(mounted&&generation==token)widget.settled(result);
    }catch(_){
      if(mounted&&generation==token)setState(()=>error='لم تتأكد التسوية. حدّث السند من القائمة قبل أي محاولة أخرى.');
    }finally{
      if(mounted&&generation==token)setState(()=>busy=false);
    }
  }
  @override
  void dispose(){generation++;super.dispose();}
  @override
  Widget build(BuildContext context){
    final plan=selected;
    final data=plan?.values;
    return Column(children:[
      Row(children:[
        Expanded(child:TextButton(onPressed:busy?null:widget.close,child:const Text('العودة إلى السندات'))),
        IconButton(onPressed:busy||attempted?null:()=>load(),icon:const Icon(Icons.refresh),tooltip:'تحديث خيارات العملات'),
      ]),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
        MatjariTextCard(lines:['تسوية بين عملتين — سند #${widget.row.id}',
          'الدفعة: ${widget.row.nativePayment??"—"}','النسخة: ${widget.row.revision}']),
        const Text('معاينة أصلية من أودو باستخدام أسعار الصرف التاريخية. إحدى العملتين يجب أن تكون عملة الشركة. لا يتم إنشاء دفعة جديدة.'),
        if(error!=null)Text(error!),
        if(data!=null)...[
          Text('الفاتورة: ${data["invoice_name"]}'),
          MatjariTableSurface(headers:const ['البيان','الدفعة','الفاتورة'],rows:[
            ['العملة','${data["payment_currency"]}','${data["invoice_currency"]}'],
            ['قبل التسوية','${data["payment_before"]}','${data["invoice_before"]}'],
            ['المخصص','${data["payment_amount"]}','${data["invoice_amount"]}'],
            ['بعد التسوية','${data["payment_after"]}','${data["invoice_after"]}'],
          ]),
          Text('قيمة التخصيص بعملة الشركة: ${data["company_amount"]} (معرف العملة ${data["company_currency_id"]})'),
          Text(data['exchange_expected']==true?'يتوقع أودو قيد فرق صرف.':'لا يتوقع أودو قيد فرق صرف.'),
          CheckboxListTile(value:verified,onChanged:busy||attempted?null:(v)=>setState(()=>verified=v==true),
            title:const Text('راجعت المبالغ بالعملتين وأؤكد التسوية')),
          FilledButton(onPressed:busy||attempted||!verified?null:confirm,child:const Text('تأكيد التسوية بين العملتين')),
          if(!attempted)TextButton(onPressed:busy?null:()=>setState((){selected=null;verified=false;}),child:const Text('اختيار فاتورة أخرى')),
        ]else if(page!=null)...[
          if(page!.rows.isEmpty)const Text('لا توجد فواتير مؤهلة في هذه الصفحة.'),
          for(final item in page!.rows)
            OutlinedButton(onPressed:busy?null:()=>setState((){selected=item;verified=false;}),
              child:Text('${item.values["invoice_name"]} — ${item.values["invoice_currency"]}')),
          if(page!.next!=null)TextButton(onPressed:busy?null:()=>load(before:page!.next),child:const Text('فواتير أقدم')),
        ],
      ])),
    ]);
  }
}
