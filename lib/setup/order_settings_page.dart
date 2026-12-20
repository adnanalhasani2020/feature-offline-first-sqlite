import 'package:flutter/material.dart';
import '../chat/mobile_tools.dart' show ToolPage,approve;
import '../chat/odoo_discuss.dart' show ChatFailure;
import '../auth/account_layout.dart' show AccountNotice;
import 'store_setup.dart';

Widget orderSettingsPage(StoreSetup setup,Widget Function() catalog)=>ToolPage(
  title:'الطلبات والدفع والتوصيل',
  load:(_,__)=>setup.orderSettings(),
  content:(s,d)=>OrderSettingsEditor(key:ValueKey(s.updated),setup:setup,
    original:d as OrderSettings,openCatalog:()=>s.open(catalog()),onSaved:()=>s.reload()),
);

class OrderSettingsEditor extends StatefulWidget{
  final StoreSetup setup;
  final OrderSettings original;
  final VoidCallback openCatalog;
  final Future<void> Function() onSaved;
  const OrderSettingsEditor({super.key,required this.setup,required this.original,
    required this.openCatalog,required this.onSaved});
  @override
  State<OrderSettingsEditor> createState()=>_OrderSettingsEditorState();
}
class _OrderSettingsEditorState extends State<OrderSettingsEditor>{
  late final draft=Map<String,bool>.of(widget.original.flags);
  bool busy=false,uncertain=false;
  String? error;
  Future<void> save()async{
    if(busy||uncertain||widget.original.changes(draft).isEmpty)return;
    final next=Map<String,bool>.of(draft);
    final message=next[orderEnabled]!
        ? 'سيصبح استقبال طلبات الأصناف المنشورة متاحًا للعملاء أصحاب الحسابات النشطة. تبقى موافقة التاجر وضوابط الائتمان مطلوبة.'
        : 'سيُعطّل استقبال الطلبات عن بُعد. لن تُحذف الأصناف أو الطلبات الموجودة.';
    if(!await approve(context,'حفظ إعدادات الطلبات؟',message)||!mounted||busy)return;
    setState((){busy=true;error=null;});
    try{
      await widget.setup.saveOrderSettings(widget.original,next);
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم حفظ الإعدادات في أودو.')));
      await widget.onSaved();
    }catch(e){
      if(mounted)setState((){uncertain=true;error=e is ChatFailure?e.message:'لم يتأكد الحفظ. حدّث الصفحة قبل أي محاولة.';});
    }finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context){
    final enabled=draft[orderEnabled]!;
    final locked=busy||uncertain;
    Widget flag(String key,IconData icon,String title,String description,{bool available=true})=>Card(
      child:SwitchListTile(secondary:Icon(icon),title:Text(title,style:const TextStyle(fontWeight:FontWeight.w600)),
        subtitle:Text(description),value:draft[key]!,onChanged:!available||locked?null:(v)=>setState(()=>draft[key]=v)));
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),
        gradient:const LinearGradient(colors:[Color(0xff103e42),Color(0xff09695d)])),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Icon(Icons.storefront_outlined,color:Colors.white,size:30),const SizedBox(height:8),
          Text(enabled?'الطلبات مفعّلة':'الطلبات متوقفة',style:const TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.bold)),
          const SizedBox(height:5),
          Text('${widget.original.productCount} صنف مرتبط بكتالوج الطلبات',style:const TextStyle(color:Colors.white70)),
        ])),
      const SizedBox(height:14),
      flag(orderEnabled,Icons.shopping_bag_outlined,'استقبال الطلبات عن بُعد','للعملاء الذين لديهم حساب نشط ومُعتمد.'),
      Card(child:ListTile(leading:const Icon(Icons.inventory_2_outlined),title:const Text('الأصناف المنشورة'),
        subtitle:const Text('اختر الأصناف المتاحة في كتالوج العملاء.'),trailing:const Icon(Icons.chevron_left),
        onTap:locked?null:widget.openCatalog)),
      if(enabled&&widget.original.productCount==0)const AccountNotice('لم تُنشر أصناف بعد. انشر أصنافًا من الكتالوج ليجدها العملاء.',error:false),
      const Padding(padding:EdgeInsets.fromLTRB(5,16,5,4),child:Text('خيارات طلب الدفع',style:TextStyle(fontWeight:FontWeight.bold))),
      flag(orderCash,Icons.payments_outlined,'طلبات الدفع النقدي','استفسار عن السداد النقدي، لا يسجّل قبضًا ولا يتجاوز الائتمان.',available:enabled),
      flag(orderBank,Icons.account_balance_outlined,'طلبات الدفع البنكي','استفسار عن التحويل، لا يُرحّل مبلغًا تلقائيًا.',available:enabled),
      const Padding(padding:EdgeInsets.fromLTRB(5,16,5,4),child:Text('طريقة الاستلام',style:TextStyle(fontWeight:FontWeight.bold))),
      flag(orderDelivery,Icons.local_shipping_outlined,'السماح بطلب التوصيل','إلى عنوان العميل المتاح في أودو. الاستلام من المتجر متاح وفق شروط الطلب.',available:enabled),
      if(!enabled)const Text('خيارات الدفع والتوصيل محفوظة، لكنها لا تُستخدم ما دامت الطلبات متوقفة.'),
      const SizedBox(height:12),
      if(error!=null)AccountNotice(error!),
      FilledButton.icon(icon:busy?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.save_outlined),
        onPressed:locked||widget.original.changes(draft).isEmpty?null:save,label:const Text('حفظ الإعدادات')),
      if(uncertain)OutlinedButton(onPressed:busy?null:widget.onSaved,child:const Text('تحديث الحالة')),
    ]);
  }
}
