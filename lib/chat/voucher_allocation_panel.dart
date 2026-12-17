import 'package:flutter/material.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_service.dart';
import 'voucher_settlement.dart';

class VoucherAllocationPanel extends StatefulWidget {
  final VoucherAllocationHistoryService service;
  final int account;
  final int? company;
  final VoucherRow row;
  final VoidCallback close;
  const VoucherAllocationPanel({super.key,required this.service,required this.account,
    required this.company,required this.row,required this.close});
  @override
  State<VoucherAllocationPanel> createState()=>_VoucherAllocationPanelState();
}
class _VoucherAllocationPanelState extends State<VoucherAllocationPanel> {
  AllocationHistory? history;
  bool busy=false;
  String? error;
  int generation=0;
  @override
  void initState(){super.initState();load();}
  Future<void> load() async {
    if(busy)return;
    final token=++generation;
    setState((){busy=true;history=null;error=null;});
    try{
      final value=await widget.service.allocationHistory(widget.account,widget.company,widget.row);
      if(mounted&&token==generation)setState(()=>history=value);
    }catch(_){
      if(mounted&&token==generation)setState(()=>error='تعذر قراءة تخصيصات الدفعة من أودو.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  @override
  void dispose(){generation++;super.dispose();}
  @override
  Widget build(BuildContext context){
    final value=history;
    return Column(children:[
      Row(children:[
        Expanded(child:TextButton(onPressed:widget.close,child:const Text('العودة إلى السندات'))),
        IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh),tooltip:'تحديث التسويات'),
      ]),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ListView(padding:const EdgeInsets.all(8),children:[
        MatjariTextCard(lines:['تخصيصات السند #${widget.row.id}',
          'الدفعة: ${widget.row.nativePayment??"—"}','مبلغ السند: ${widget.row.amount} ${widget.row.currency}']),
        const Text('التخصيصات المحاسبية الحالية من أودو وليست سجل العمليات التاريخي.'),
        if(error!=null)Text(error!),
        if(value!=null)...[
          if(value.status!='linked')const Text('الدفعة غير مرتبطة حالياً أو تحتاج مراجعة.'),
          if(value.status=='linked')...[
            Text(value.available==null?'المبلغ غير المخصص غير متاح في هذه الحالة.':
              'المبلغ غير المخصص: ${value.available} ${widget.row.currency}'),
            if(value.hidden)const Text('توجد مطابقات محاسبية أخرى لا يعرضها هذا الكشف. راجع المحاسب.'),
            if(value.rows.isEmpty)const Text('لا توجد تخصيصات فواتير معروضة.'),
            for(var i=0;i<value.rows.length;i+=25)
              MatjariTableSurface(key:ValueKey('alloc:$i'),headers:const ['الفاتورة','عملة الدفعة','عملة الفاتورة'],
                rows:value.rows.skip(i).take(25).toList()),
          ],
        ],
      ])),
    ]);
  }
}
