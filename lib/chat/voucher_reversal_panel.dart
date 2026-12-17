import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_service.dart';
import 'voucher_reversal.dart';

class VoucherReversalPanel extends StatefulWidget {
  final VoucherReversalService service;
  final int account, company;
  final VoucherRow row;
  final VoidCallback close;
  final ValueChanged<VoucherRow> resolved;
  const VoucherReversalPanel({super.key,required this.service,required this.account,
    required this.company,required this.row,required this.close,required this.resolved});
  @override
  State<VoucherReversalPanel> createState()=>_VoucherReversalPanelState();
}
class _VoucherReversalPanelState extends State<VoucherReversalPanel>{
  String? action, notice;
  String reason='', reversal='';
  bool verified=false,busy=false,attempted=false;
  static const labels={'resolve':'إغلاق الإلغاء بعد إلغاء الدفعة في أودو',
    'link':'ربط قيد عكسي موجود','create':'إنشاء قيد عكسي أصلي'};
  bool get ready => !busy && !attempted && verified && action!=null &&
    reason.trim().isNotEmpty && (action!='link' || (int.tryParse(reversal.trim())??0)>0);
  Future<void> submit() async {
    if(!ready)return;
    final selected=action!;
    setState((){busy=true;attempted=true;notice=null;});
    try{
      final result=await widget.service.reverseVoucher(widget.account,widget.company,widget.row,
        selected,reason.trim(),reversalId:selected=='link'?int.tryParse(reversal.trim()):null,confirmed:true);
      if(mounted)widget.resolved(result);
    }catch(_){
      if(mounted)setState(()=>notice='لم يتأكد الإجراء. راجع المحاسبة وحدّث السند قبل أي محاولة أخرى.');
    }finally{
      if(mounted)setState(()=>busy=false);
    }
  }
  @override
  Widget build(BuildContext context)=>Column(children:[
    TextButton(onPressed:busy?null:widget.close,child:const Text('العودة إلى السندات')),
    if(busy)const LinearProgressIndicator(),
    Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
      MatjariTextCard(lines:['معالجة إلغاء السند #${widget.row.id}',
        'الدفعة الأصلية: ${widget.row.nativePayment ?? "#${widget.row.paymentId}"}','المبلغ: ${widget.row.amount} ${widget.row.currency}',
        'النسخة: ${widget.row.revision}']),
      const Text('يتطلب الإجراء اتفاق الطرفين وصلاحية المحاسب. لا يحذف القيد الأصلي. إنشاء العكس مقتصر على الحالات النقدية البسيطة التي يسمح بها أودو.'),
      if(notice!=null)Text(notice!),
      for(final item in voucherReversalActions(widget.row,widget.company))
        OutlinedButton(onPressed:busy||attempted?null:()=>setState((){action=item;verified=false;}),
          child:Text('${action==item?"✓ ":""}${labels[item]}')),
      if(action!=null)...[
        if(action=='link')TextFormField(enabled:!attempted,initialValue:reversal,
          keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'المعرف الداخلي للقيد العكسي في أودو'),
          onChanged:(v)=>setState((){reversal=v;verified=false;})),
        TextFormField(enabled:!attempted,initialValue:reason,maxLength:1000,maxLines:2,
          decoration:const InputDecoration(labelText:'سبب المعالجة'),
          onChanged:(v)=>setState((){reason=v;verified=false;})),
        CheckboxListTile(value:verified,onChanged:busy||attempted?null:(v)=>setState(()=>verified=v==true),
          title:const Text('راجعت القيد الأصلي وأؤكد الإجراء المحاسبي المحدد')),
        FilledButton(onPressed:ready?submit:null,child:const Text('تأكيد المعالجة المحاسبية')),
      ],
    ])),
  ]);
}
