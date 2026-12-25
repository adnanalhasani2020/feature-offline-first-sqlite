import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../ui/screen_parts.dart';
import '../auth/identity_page.dart';
import 'account_tools.dart';
import 'customer_overview_panel.dart';
import 'data_editors.dart';
import 'family_tools.dart';
import 'financial_documents_panel.dart';
import 'merchant_chat.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'order_tools.dart';
import 'quote_panel.dart';
import 'remote_catalog_panel.dart';
import 'statement_panel.dart';
import 'voucher_panel.dart';

enum CustomerServiceKind { shopping, orders, finance }

class CustomerServicesPage extends StatelessWidget {
  final OdooDiscuss api;
  const CustomerServicesPage(this.api,{super.key});
  @override
  Widget build(BuildContext context) {
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder:(_)=>page));
    Widget tile(String title,String subtitle,IconData icon,Widget Function() page) =>
      Card(margin:const EdgeInsets.only(bottom:8),child:ListTile(
        leading:CircleAvatar(child:Icon(icon)),title:Text(title,style:const TextStyle(fontWeight:FontWeight.w700)),
        subtitle:Text(subtitle),trailing:const Icon(Icons.chevron_left),onTap:()=>open(page())));
    final colors=Theme.of(context).colorScheme;
    return Scaffold(appBar:AppBar(title:const Text('خدماتي')),body:SafeArea(child:ListView(
      padding:const EdgeInsets.all(12),children:[
        Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(
          color:colors.primaryContainer,borderRadius:BorderRadius.circular(20)),
          child:Row(children:[
            CircleAvatar(radius:24,backgroundColor:colors.primary,child:Icon(Icons.person_outline,color:colors.onPrimary)),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('حسابي الشخصي',style:Theme.of(context).textTheme.titleLarge?.copyWith(color:colors.onPrimaryContainer,fontWeight:FontWeight.bold)),
              Text('التسوق وإدارة الحسابات',style:TextStyle(color:colors.onPrimaryContainer)),
            ])),
          ])),
        const ScreenSection('التسوق والطلبات'),
        tile('التسوق من متاجري','الأصناف والكميات وسلة الطلب',Icons.shopping_cart_outlined,()=>CustomerStorePicker(api,CustomerServiceKind.shopping)),
        tile('طلباتي وعروض الأسعار','مراجعة العروض والتسليم والمرتجعات',Icons.local_shipping_outlined,()=>CustomerStorePicker(api,CustomerServiceKind.orders)),
        tile('اكتشاف المتاجر','البحث وطلب فتح حساب',Icons.storefront_outlined,()=>storeDirectory(api)),
        const ScreenSection('المال والحسابات'),
        tile('أرصدتي لدى التجار','قراءة الأرصدة حسب العملة',Icons.account_balance_wallet_outlined,
          ()=>Scaffold(appBar:AppBar(title:const Text('أرصدتي')),body:SafeArea(child:CustomerOverviewPanel(service:api)))),
        tile('مركز المستندات المالية','الفواتير والمدفوعات وكشوف الحساب والسندات',Icons.receipt_long_outlined,()=>CustomerStorePicker(api,CustomerServiceKind.finance)),
        tile('طلبات فتح حساباتي','متابعة حالة الطلبات',Icons.person_add_alt_1_outlined,()=>accountRequests(api)),
        tile('ائتماني','حدود الائتمان والتنبيهات',Icons.credit_card_outlined,()=>creditAccounts(api)),
        const ScreenSection('الأسرة والهوية'),
        tile('أسرتي','الأعضاء والصلاحيات',Icons.groups_outlined,()=>familyPage(api)),
        tile('عنواني وبيانات التوصيل','تعديل عنوان جهة الاتصال الشخصية',Icons.location_on_outlined,()=>PersonalAddressPage(api)),
        tile('حسابي وهويتي','إدارة رقم الجوال وكلمة المرور',Icons.verified_user_outlined,()=>IdentityPage.forApi(api)),
      ])));
  }
}

String customerServiceTitle(CustomerServiceKind kind) => switch(kind) {
  CustomerServiceKind.shopping=>'التسوق من متاجري',
  CustomerServiceKind.orders=>'طلباتي وعروض الأسعار',
  CustomerServiceKind.finance=>'مستنداتي المالية',
};

/// The server derives the customer from the authenticated session. No company
/// identifier is sent as a merchant scope when selecting personal accounts.
class CustomerStorePicker extends StatelessWidget {
  final OdooDiscuss api;
  final CustomerServiceKind kind;
  const CustomerStorePicker(this.api,this.kind,{super.key});
  @override
  Widget build(BuildContext context) => ToolPage(
    title:customerServiceTitle(kind),
    load:(_,cursor)async {
      final result=await api.merchantAccounts(before:cursor);
      final rows=result.rows;
      if(result.next!=null&&(result.next!<=0||(cursor!=null&&result.next!>=cursor)))throw const FormatException();
      return result;
    },
    content:(state,value){
      final page=value as MerchantChatAccountsPage;
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const ScreenSection('اختر المتجر',detail:'تظهر الحسابات التجارية النشطة والمعتمدة فقط.'),
        if(page.rows.isEmpty)ScreenEmpty('لا توجد حسابات نشطة في هذه الصفحة.',icon:Icons.storefront_outlined,
          actionLabel:'البحث عن متجر',onAction:()=>state.open(storeDirectory(api))),
        for(final account in page.rows)
          Card(margin:const EdgeInsets.only(bottom:8),child:ListTile(
            leading:const CircleAvatar(child:Icon(Icons.storefront_outlined)),
            title:Text(account.name),subtitle:Text(customerServiceTitle(kind)),
            trailing:const Icon(Icons.chevron_left),onTap:()=>state.open(CustomerStoreServices(api,account,kind)))),
        if(page.next!=null)OutlinedButton.icon(onPressed:()=>state.reload(cursor:page.next),
          icon:const Icon(Icons.chevron_left),label:const Text('الصفحة التالية')),
      ]);
    });
}

class CustomerStoreServices extends StatelessWidget {
  final OdooDiscuss api;
  final MerchantChatAccount account;
  final CustomerServiceKind kind;
  const CustomerStoreServices(this.api,this.account,this.kind,{super.key});
  @override
  Widget build(BuildContext context) {
    Widget page(String title,Widget Function(BuildContext) body)=>Scaffold(appBar:AppBar(title:Text(title)),body:SafeArea(child:Builder(builder:body)));
    void open(Widget target)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>target));
    Widget tile(String title,String detail,IconData icon,Widget Function() target)=>Card(child:ListTile(
      leading:CircleAvatar(child:Icon(icon)),title:Text(title),subtitle:Text(detail),
      trailing:const Icon(Icons.chevron_left),onTap:()=>open(target())));
    Widget quotes()=>page('طلبات ${account.name}',(ctx)=>QuotePanel(service:api,account:account.id,company:null,
      standalone:true,close:()=>Navigator.pop(ctx),
      draft:(text)async {
        final confirm=await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(
          title:const Text('طلب تعديل الكمية'),content:const Text('انسخ نص طلب التعديل وافتح محادثة التاجر لإكماله وإرساله بنفسك.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),
            FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('نسخ وفتح المحادثة'))]));
        if(confirm!=true||!ctx.mounted)return;
        await Clipboard.setData(ClipboardData(text:text));
        if(!ctx.mounted)return;
        await Navigator.push(ctx,MaterialPageRoute(builder:(_)=>MerchantAccountThread(service:api,account:account)));
      }));
    Widget catalog()=>page('أصناف ${account.name}',(ctx)=>RemoteCatalogPanel(service:api,account:account.id,
      autoLoad:true,standalone:true,keepUnconfirmedOpen:true,close:()=>Navigator.pop(ctx)));
    Widget financial(bool payments)=>page(payments?'مدفوعاتي':'فواتيري',(ctx)=>FinancialDocumentsPanel(
      service:api,account:account.id,autoLoad:true,initialPayments:payments,standalone:true,close:()=>Navigator.pop(ctx)));
    return Scaffold(appBar:AppBar(title:Text(account.name,maxLines:1,overflow:TextOverflow.ellipsis)),body:SafeArea(child:ListView(
      padding:const EdgeInsets.all(12),children:[
        ScreenSection(customerServiceTitle(kind)),
        if(kind==CustomerServiceKind.shopping)...[
          tile('كتالوج الأصناف','اختر الكميات وأنشئ طلب شراء',Icons.shopping_basket_outlined,catalog),
          tile('عروض الأسعار','تابع الطلب بعد إرساله',Icons.receipt_long_outlined,quotes),
          tile('التسوق لدى الشركاء','بحث لدى متجر شريك إن كان متاحًا',Icons.store_mall_directory_outlined,()=>partners(api,account.id,account.name)),
        ],
        if(kind==CustomerServiceKind.orders)...[
          tile('طلباتي وعروض الأسعار','الحالة ومراجعة العرض والتسليم',Icons.local_shipping_outlined,quotes),
          tile('طلب جديد','الانتقال إلى الكتالوج',Icons.add_shopping_cart,catalog),
        ],
        if(kind==CustomerServiceKind.finance)...[
          tile('الفواتير','المستندات المالية وتفاصيل البنود',Icons.receipt_long_outlined,()=>financial(false)),
          tile('المدفوعات','الدفعات المسجلة',Icons.payments_outlined,()=>financial(true)),
          tile('كشف الحساب','الحركات حسب الفترة',Icons.account_balance_wallet_outlined,
            ()=>page('كشف الحساب',(ctx)=>StatementPanel(service:api,account:account.id,standalone:true,close:()=>Navigator.pop(ctx)))),
          tile('السندات','طلبات السندات وحالاتها',Icons.request_quote_outlined,
            ()=>page('السندات',(ctx)=>VoucherPanel(service:api,account:account.id,company:null,standalone:true,close:()=>Navigator.pop(ctx)))),
        ],
      ])));
  }
}
