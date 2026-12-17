import 'package:flutter/material.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_service.dart';
import 'voucher_purchase_allocations.dart';

class VoucherPurchasePanel extends StatefulWidget {
  final VoucherPurchaseAllocationService service;
  final VoucherRow row;
  final int account;
  final int? company;
  final VoidCallback close;
  const VoucherPurchasePanel({super.key,required this.service,required this.row,
    required this.account,required this.company,required this.close});
  @override
  State<VoucherPurchasePanel> createState()=>_VoucherPurchasePanelState();
}
class _VoucherPurchasePanelState extends State<VoucherPurchasePanel>{
  List<OwnedVoucherFamily>? families;
  PurchaseAllocations? data;
  int? family;
  bool busy=false,familyMode=false;
  int generation=0;
  String? notice;
  Future<void> load({required bool forFamily}) async{
    if(busy||(forFamily&&widget.company!=null))return;
    final token=++generation;
    setState((){busy=true;familyMode=forFamily;families=null;data=null;family=null;notice=null;});
    try{
      if(forFamily){
        final result=await widget.service.voucherFamilies(widget.account,widget.row);
        if(mounted&&generation==token)setState(()=>families=result);
      }else{
        final result=await widget.service.posVoucherAllocations(widget.account,widget.company,widget.row);
        if(mounted&&generation==token)setState(()=>data=result);
      }
    }catch(_){
      if(mounted&&generation==token)setState(()=>notice='تعذر جلب التخصيصات. تحقق من تثبيت الإضافة الاختيارية والصلاحيات في أودو.');
    }finally{
      if(mounted&&generation==token)setState(()=>busy=false);
    }
  }
  Future<void> loadFamily(int id) async{
    if(busy||!familyMode||widget.company!=null||
        !(families?.any((f)=>f.id==id)??false))return;
    final token=++generation;
    setState((){busy=true;family=id;data=null;notice=null;});
    try{
      final result=await widget.service.familyVoucherAllocations(widget.account,widget.row,id);
      if(mounted&&generation==token)setState(()=>data=result);
    }catch(_){
      if(mounted&&generation==token)setState(()=>notice='تعذر قراءة تخصيصات الأسرة. يلزم أن تكون مالك الأسرة وصاحب السند.');
    }finally{
      if(mounted&&generation==token)setState(()=>busy=false);
    }
  }
  @override
  void dispose(){generation++;super.dispose();}
  @override
  Widget build(BuildContext context){
    final result=data;
    return Column(children:[
      TextButton(onPressed:widget.close,child:const Text('العودة إلى السندات')),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ListView(padding:const EdgeInsets.all(8),children:[
        MatjariTextCard(lines:['تخصيصات مشتريات سند #${widget.row.id}',
          'الدفعة الأصلية: ${widget.row.nativePayment??"—"}']),
        const Text('عرض فقط للتسويات الأصلية الحالية. لا ينشئ دفعات نقاط بيع ولا يعيد سقف شراء الأسرة.'),
        Wrap(spacing:8,children:[
          OutlinedButton(onPressed:busy?null:()=>load(forFamily:false),child:const Text('مشتريات نقاط البيع الآجلة')),
          if(widget.company==null)
            OutlinedButton(onPressed:busy?null:()=>load(forFamily:true),child:const Text('مشتريات أسرتي')),
        ]),
        if(notice!=null)Text(notice!),
        if(familyMode&&families!=null)...[
          const Text('اختر إحدى الأسر التي تملكها. العضوية وحدها لا تمنح صلاحية مالية.'),
          if(families!.isEmpty)const Text('لا توجد أسرة تملكها.'),
          for(final item in families!)
            OutlinedButton(onPressed:busy?null:()=>loadFamily(item.id),
              child:Text('${family==item.id?"✓ ":""}${item.name}${item.archived?" (مؤرشفة)":""}')),
        ],
        if(result!=null)...[
          if(result.status!='linked')const Text('الدفعة غير مرتبطة حالياً أو تحتاج مراجعة.'),
          if(result.excluded)const Text('توجد تخصيصات أخرى مستبعدة من هذا العرض.'),
          if(result.rows.isEmpty)const Text('لا توجد تخصيصات مشتريات مؤهلة.'),
          if(result.rows.isNotEmpty)const Text('المبلغ يظهر مرة واحدة لكل فاتورة، حتى عند ارتباطها بعدة طلبات.'),
          for(var i=0;i<result.rows.length;i+=25)
            MatjariTableSurface(key:ValueKey('purchase:$familyMode:$family:$i'),
              headers:const ['الفاتورة','المصدر','الطلب','المخصص للفاتورة'],
              rows:result.rows.skip(i).take(25).toList()),
        ],
      ])),
    ]);
  }
}
