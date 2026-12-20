import '../setup/store_setup_page.dart';
import 'package:flutter/material.dart';
import 'account_tools.dart';
import 'catalog_admin_panel.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'stock_admin_panel.dart';
import 'voucher_panel.dart';
import 'voucher_reporting.dart';
import 'voucher_service.dart';

Widget today(OdooDiscuss api,int company,Future<void> Function(String) inbox,
    {VoidCallback? customers,VoidCallback? logout})=>ToolPage(onLogout:logout,onDirectory:customers,title:'اليوم',
  setup:()=>storeSetupPage(api,company),load:(_,cursor)async{
  final scope={'company_id':company};
  final data=await api.mobile(MobileAction.today,scope);
  if(data is! Map||data['company_id']!=company)throw const FormatException();
  VoucherCounts? counts;
  try{
    counts=parseVoucherCounts(await api.mobile(MobileAction.voucherTotals,scope));
  }catch(_){ /* An optional service must not hide order and stock queues. */ }
  return {...data,'vouchers':counts};
},content:(s,data){
  final orders=data['orders'];
  final counts=data['vouchers'] as VoucherCounts?;
  Widget item(IconData icon,String name,int? number,VoidCallback open)=>Card(child:ListTile(
    leading:Icon(icon),title:Text(name),onTap:open,
    trailing:Row(mainAxisSize:MainAxisSize.min,children:[
      if(number!=null)Text(amount(number),style:Theme.of(s.context).textTheme.titleLarge),
      const Icon(Icons.chevron_left),
    ])));
  Future<void> showOrders(String stage)async{
    await inbox(stage);
    if(s.mounted)await s.reload();
  }
  return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(data['company'] as String,
      style:Theme.of(s.context).textTheme.headlineSmall)),
    const SizedBox(height:14),
    Text('بانتظار المتابعة',style:Theme.of(s.context).textTheme.titleMedium),
    if(orders is Map)...[
      item(Icons.shopping_bag_outlined,'طلبات جديدة',orders['requested']??0,()=>showOrders('requested')),
      item(Icons.task_alt,'وافق عليها العميل',orders['accepted']??0,()=>showOrders('accepted')),
      item(Icons.receipt_long_outlined,'كل الطلبات المفتوحة',null,()=>showOrders('open')),
    ],
    item(Icons.person_add_alt,'طلبات فتح حساب واردة',data['incoming'] as int,
      ()=>s.open(accountRequests(api,company:company))),
    if(counts!=null)...[
      item(Icons.article_outlined,'سندات تحتاج ردك',counts.review,()=>s.open(voucherQueue(api,company,false))),
      item(Icons.payments_outlined,'بانتظار المحاسب',counts.accounting,()=>s.open(voucherQueue(api,company,true))),
    ]else const Text('تعذّر تحديث عدّاد السندات.'),
    if(data['stock']==true)item(Icons.inventory_2_outlined,
      data['expiry']==null?'المخزون والاستلام':'أرصدة تتطلب مراجعة الصلاحية خلال 30 يومًا',
      data['expiry'] as int?,()=>s.open(StockAdminPanel(service:api,company:company))),
    if(data['catalog']==true)item(Icons.sell_outlined,'الأصناف والأسعار',null,
      ()=>s.open(CatalogAdminPanel(service:api,company:company))),
  ]);
});

Widget voucherQueue(OdooDiscuss api,int company,bool accounting)=>ToolPage(
  title:accounting?'بانتظار المحاسب':'مراجعة السندات',
  load:(_,cursor)=>api.mobile(MobileAction.voucherQueue,{'company_id':company,
    'state':accounting?'confirmed':'pending',if(cursor!=null)'before_id':cursor}),
  content:(s,d)=>s.rows(records(d['rows']).where((r)=>accounting||r['awaiting_my_review']==true).toList(),
    (s,r){
      final v=parseVoucher(r,r['account_id'] as int,company);
      return info('سند رقم ${v.id} · ${r["customer"]}','${amount(v.amount)} ${v.currency} · ${v.date}',
        actions:[option('سندات الحساب',()=>s.open(Scaffold(
          appBar:AppBar(title:Text(r['customer'] as String)),
          body:SafeArea(child:Builder(builder:(ctx)=>VoucherPanel(service:api,
            account:v.account,company:company,close:()=>Navigator.pop(ctx)))))))]);
    },next:d['next_before_id'],empty:'لا توجد سندات بانتظارك في هذه الصفحة.'));
