import '../setup/store_setup_page.dart';
import '../auth/identity_page.dart';
import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'mobile_invoice.dart';
import 'sale_history_page.dart';
import 'merchant_operations_page.dart';
import 'catalog_tools_page.dart';
import 'receivables_dashboard_panel.dart';
import 'profit_summary_panel.dart';
import 'account_tools.dart';
import 'catalog_admin_panel.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'stock_admin_panel.dart';
import 'supplier_offers.dart';
import 'voucher_panel.dart';
import 'voucher_reporting.dart';
import 'voucher_service.dart';

Future<Map> loadMerchantToday(OdooDiscuss api,int company) async {
  if(api.workspace?.id!=company)throw const ChatFailure('تغيرت جهة العمل.');
  final scope={'company_id':company};
  final data=await api.mobile(MobileAction.today,scope);
  if(data is! Map||data['company_id']!=company||api.workspace?.id!=company)throw const FormatException();
  VoucherCounts? counts;
  try{
    counts=parseVoucherCounts(await api.mobile(MobileAction.voucherTotals,scope));
  }catch(_){ /* An optional service must not hide order and stock queues. */ }
  if(api.workspace?.id!=company)throw const ChatFailure('تغيرت جهة العمل.');
  return {...data,'vouchers':counts};
}

Widget today(OdooDiscuss api,int company,Future<void> Function(String) inbox,
    {VoidCallback? customers,VoidCallback? logout})=>ToolPage(onLogout:logout,title:'اليوم',
  header:(state)=>StoreHeader(
    name:state.data is Map && state.data['company'] is String ? state.data['company'] as String : 'متجري',
    updated:state.data == null ? null : state.updated,
    customers:customers,setup:state.busy?null:()=>state.open(storeSetupPage(api,company)),
    identity:state.busy?null:()=>state.open(IdentityPage.forApi(api))),
  load:(_,cursor)=>loadMerchantToday(api,company),
  content:(s,data){
  final orders=data['orders'];
  final counts=data['vouchers'] as VoucherCounts?;
  final manager=api.workspace?.id==company&&api.workspace?.manager==true;
  int? count(Object? value)=>value is int&&value>=0?value:null;
  Widget item(IconData icon,String name,int? number,VoidCallback open) {
    final pending = number != null && number > 0;
    final colors=Theme.of(s.context).colorScheme;
    return Card(margin:const EdgeInsets.only(bottom:6),child: InkWell(onTap: open, borderRadius: BorderRadius.circular(14),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10,vertical: 9),
        child: Row(children: [
          CircleAvatar(radius: 17,
            backgroundColor: pending ? colors.tertiaryContainer : colors.primaryContainer,
            child: Icon(icon,size: 19,color: pending ? colors.onTertiaryContainer : colors.onPrimaryContainer)),
          const SizedBox(width: 10),
          Expanded(child: Text(name,style: const TextStyle(fontWeight: FontWeight.w600))),
          if(number!=null) ...[
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(s.context).width * .24),
              child: FittedBox(fit: BoxFit.scaleDown,child: Text(amount(number),
                style: Theme.of(s.context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold,color:pending?colors.primary:colors.onSurfaceVariant)))),
          ],
          Icon(Icons.chevron_left,color: colors.onSurfaceVariant,size:19),
        ]))));
  }
  Widget section(String name) => ScreenSection(name);
  Widget managementShortcuts(List<Widget> children)=>LayoutBuilder(builder:(context,box){
    final wide=box.maxWidth>=300*MediaQuery.textScalerOf(context).scale(14)/14;
    final width=wide?(box.maxWidth-8)/2:box.maxWidth;
    return Wrap(spacing:8,runSpacing:8,children:[
      for(final child in children)SizedBox(width:width,child:child),
    ]);
  });
  Widget shortcut(IconData icon,String label,VoidCallback action)=>Card(
    margin:EdgeInsets.zero,child:InkWell(borderRadius:BorderRadius.circular(14),onTap:action,
      child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        Icon(icon,size:21,color:Theme.of(s.context).colorScheme.primary),const SizedBox(width:8),
        Expanded(child:Text(label,style:Theme.of(s.context).textTheme.labelLarge)),
        const Icon(Icons.chevron_left,size:16),
      ]))));
  Future<void> showOrders(String stage)async{
    await inbox(stage);
    if(s.mounted)await s.reload();
  }
  return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    if(api.workspace?.id==company&&api.workspace?.invoice==true)...[
      const SizedBox(height:8),
      FilledButton.icon(onPressed:()=>s.open(MobileInvoice(api)),icon:const Icon(Icons.receipt_long),label:const Text('فاتورة بيع جديدة')),
      item(Icons.receipt_long_outlined,'سجل فواتير البيع',null,()=>s.open(SaleHistoryPage(api,company))),
    ],
    section('طلبات العملاء'),
    if(orders is Map)...[
      item(Icons.shopping_bag_outlined,'طلبات جديدة',count(orders['requested']),()=>showOrders('requested')),
      item(Icons.task_alt,'وافق عليها العميل',count(orders['accepted']),()=>showOrders('accepted')),
      item(Icons.receipt_long_outlined,'كل الطلبات المفتوحة',null,()=>showOrders('open')),
    ],
    item(Icons.person_add_alt,'طلبات فتح حساب واردة',count(data['incoming']),
      ()=>s.open(accountRequests(api,company:company))),
    item(Icons.store_mall_directory_outlined,'طلبات التجار الشركاء',null,()=>s.open(supplierInbox(api,company))),
    section('السندات'),
    if(counts!=null)...[
      item(Icons.article_outlined,'سندات تحتاج ردك',counts.review,()=>s.open(voucherQueue(api,company,false))),
      item(Icons.payments_outlined,'بانتظار المحاسب',counts.accounting,()=>s.open(voucherQueue(api,company,true))),
    ]else const ScreenNotice('تعذّر تحديث عدّاد السندات.'),
    if(manager)...[
      section('الشؤون المالية'),
      item(Icons.dashboard_customize_outlined,'إدارة المشتريات والمحاسبة والتقارير',null,()=>s.open(merchantOperations(api,company))),
      item(Icons.account_balance_wallet_outlined,'مديونيات العملاء',null,()=>s.open(Scaffold(appBar:AppBar(title:const Text('مديونيات العملاء')),body:SafeArea(child:ReceivablesDashboardPanel(service:api,company:company))))),
      item(Icons.insights_outlined,'ملخص الأرباح',null,()=>s.open(Scaffold(appBar:AppBar(title:const Text('ملخص الأرباح')),body:SafeArea(child:ProfitSummaryPanel(service:api,company:company))))),
    ],
    if(manager||data['stock']==true||data['catalog']==true)section('إدارة المتجر'),
    if(data['stock']==true)item(Icons.inventory_2_outlined,
      data['expiry']==null?'المخزون والاستلام':'أرصدة تتطلب مراجعة الصلاحية خلال 30 يومًا',
      count(data['expiry']),()=>s.open(StockAdminPanel(service:api,company:company))),
    managementShortcuts([
      if(data['catalog']==true)shortcut(Icons.sell_outlined,'الأصناف والأسعار',()=>s.open(CatalogAdminPanel(service:api,company:company))),
      if(manager)...[
        shortcut(Icons.local_offer_outlined,'العروض والخصومات',()=>s.open(catalogOffers(api,company))),
        shortcut(Icons.qr_code_scanner,'الباركود',()=>s.open(catalogBarcodes(api,company))),
        shortcut(Icons.inventory_2_outlined,'حدود المخزون',()=>s.open(catalogStockLimits(api,company))),
      ],
    ]),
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

class StoreHeader extends StatelessWidget {
  final String name;
  final DateTime? updated;
  final VoidCallback? customers, setup, identity;
  const StoreHeader({super.key, required this.name, this.updated, this.customers, this.setup, this.identity});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [Color(0xff0d383c), Color(0xff07675d)])),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(Icons.storefront_rounded, color: Color(0xffd0f6df), size: 32),
        const SizedBox(width: 12),
        Expanded(child: Text(name, style: const TextStyle(fontSize: 21,
          fontWeight: FontWeight.bold, color: Colors.white))),
        if(identity!=null)IconButton(onPressed:identity,tooltip:'حسابي وهويتي',
          icon:const Icon(Icons.manage_accounts_outlined,color:Colors.white)),
      ]),
      if (updated != null) Padding(padding: const EdgeInsets.only(top: 8),
        child: Text('آخر تحديث · ${TimeOfDay.fromDateTime(updated!).format(context)}',
          style: const TextStyle(color: Color(0xffddf1ea)))),
      const SizedBox(height: 16),
      LayoutBuilder(builder: (context, constraints) {
        final inline = customers != null && constraints.maxWidth >=
            300 * MediaQuery.textScalerOf(context).scale(14) / 14;
        final width = inline ? (constraints.maxWidth - 8) / 2 : constraints.maxWidth;
        Widget shortcut(String label, IconData icon, VoidCallback? onTap, bool primary) =>
          SizedBox(width: width, child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: primary ? const Color(0xffd0f6df) : const Color(0xff24645f),
              disabledBackgroundColor: Colors.white12,
              disabledForegroundColor: Colors.white70,
              foregroundColor: primary ? const Color(0xff103e42) : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12)),
            onPressed: onTap, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 19), const SizedBox(width: 6),
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ])));
        return Wrap(spacing: 8, runSpacing: 8, children: [
          if (customers != null) shortcut('عملائي ومتاجري', Icons.people_outline, customers, true),
          shortcut('تجهيز المتجر', Icons.tune, setup, customers == null),
        ]);
      }),
    ]));
}
