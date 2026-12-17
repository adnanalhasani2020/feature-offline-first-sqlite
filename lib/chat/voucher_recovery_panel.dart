import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_recovery.dart';
import 'voucher_service.dart';

class VoucherRecoveryPanel extends StatefulWidget {
  final VoucherRecoveryService service;
  final int account;
  final int? company;
  final VoidCallback close;
  final ValueChanged<VoucherRow> recovered;
  const VoucherRecoveryPanel({super.key,required this.service,required this.account,
    required this.company,required this.close,required this.recovered});
  @override
  State<VoucherRecoveryPanel> createState()=>_VoucherRecoveryPanelState();
}

class _VoucherRecoveryPanelState extends State<VoucherRecoveryPanel>{
  PendingVoucher? pending;
  bool busy=false,verified=false,loaded=false;
  String? error;
  int generation=0;
  @override
  void initState(){super.initState();load();}
  Future<void> load() async{
    if(busy)return;
    final token=++generation;
    setState((){busy=true;pending=null;verified=false;error=null;loaded=false;});
    try{
      final value=await widget.service.pendingVoucher(widget.account,widget.company);
      if(mounted&&token==generation)setState((){pending=value;loaded=true;});
    }catch(_){
      if(mounted&&token==generation)setState(()=>error='تعذرت قراءة سجل الاستعادة المشفر. لا تنشئ طلباً بديلاً قبل مراجعة السندات.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  Future<void> check() async{
    final value=pending,service=widget.service;
    if(busy||value==null||service is! VoucherStatusService)return;
    final token=++generation;
    setState((){busy=true;verified=false;error=null;});
    try{
      final row=await (service as VoucherStatusService).checkPendingVoucher(widget.account,widget.company,value);
      if(!mounted||token!=generation)return;
      if(row!=null){widget.recovered(row);}
      else{setState(()=>error='لم يعثر أودو على الطلب الآن. لا تحذف الطلب المحلي؛ يمكنك إعادة إرساله بنفس المفتاح.');}
    }catch(_){
      if(mounted&&token==generation)setState(()=>error='تعذر التحقق من التسجيل. يبقى الطلب محفوظاً. تحقق من الاتصال وتحديث إضافة السندات.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  Future<void> retry() async{
    final value=pending;
    if(busy||!verified||value==null)return;
    final token=++generation;
    setState((){busy=true;verified=false;error=null;});
    try{
      final row=await widget.service.retryPendingVoucher(widget.account,widget.company,value);
      if(mounted&&token==generation)widget.recovered(row);
    }catch(_){
      if(mounted&&token==generation)setState(()=>error='لم يتأكد الطلب. يبقى محفوظاً؛ تحقق من الاتصال والحساب قبل إعادة المحاولة.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  @override
  void dispose(){generation++;super.dispose();}
  @override
  Widget build(BuildContext context){
    final value=pending,draft=value?.draft;
    return Column(children:[
      Row(children:[
        Expanded(child:TextButton(onPressed:busy?null:widget.close,child:const Text('العودة إلى السندات'))),
        IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh),tooltip:'تحديث سجل الاستعادة'),
      ]),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
        const Text('استعادة الطلبات غير المؤكدة لهذا الحساب فقط. لا يوجد إرسال تلقائي.'),
        if(error!=null)Text(error!),
        if(loaded&&value==null)const Text('لا يوجد طلب غير مؤكد محفوظ لهذا الحساب.'),
        if(value!=null&&draft!=null)...[
          MatjariTextCard(lines:[
            draft.kind=='receipt'?'طلب قبض':'طلب صرف',
            if(value.original!=null)'بديل عن السند #${value.original}',
            '${draft.amount} ${draft.currency.code}',draft.date,
            const {'cash':'نقدي','bank':'تحويل بنكي','other':'أخرى'}[draft.method]!,
            if(draft.reference.isNotEmpty)'المرجع: ${draft.reference}',
            if(draft.note.isNotEmpty)'الملاحظة: ${draft.note}',
          ]),
          const Text('قد يكون أودو قد استلم هذا الطلب بالفعل. ستستخدم المحاولة نفس البيانات ومفتاح منع التكرار؛ لن تنشئ طلباً مختلفاً.'),
          if(widget.service is VoucherStatusService)
            OutlinedButton(onPressed:busy?null:check,child:const Text('تحقق من التسجيل في أودو دون إعادة إرسال')),
          CheckboxListTile(value:verified,onChanged:busy?null:(v)=>setState(()=>verified=v==true),
            title:const Text('راجعت الطلب وأوافق على إعادة إرساله بنفس البيانات')),
          FilledButton(onPressed:busy||!verified?null:retry,child:const Text('استعادة الطلب نفسه')),
        ],
      ])),
    ]);
  }
}
