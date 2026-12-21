import 'package:flutter/material.dart';
import 'dart:io' show Platform;
import 'assistant_dictation.dart';
import 'odoo_discuss.dart';
import 'assistant_intents.dart';
import 'assistant_history.dart';
import 'today.dart' show loadMerchantToday, voucherQueue;
import 'account_tools.dart' show creditAccounts, storeDirectory, accountRequests;
import 'family_tools.dart' show familyPage;
import 'stock_admin.dart';
import 'stock_expiry_panel.dart';
import 'catalog_admin.dart';
import 'catalog_admin_panel.dart';
import 'stock_admin_panel.dart';
import 'quote_panel.dart';
import 'merchant_chat.dart';
import 'financial_documents.dart';
import 'financial_documents_panel.dart';
import 'statement_service.dart';
import 'statement_panel.dart';
import 'remote_catalog_panel.dart';
import 'voucher_reporting.dart';
import 'voucher_report_panel.dart';
import 'receivables_dashboard.dart';
import 'receivables_dashboard_panel.dart';
import 'customer_overview_panel.dart';
import 'profit_summary.dart';
import 'profit_summary_panel.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';

part 'assistant_workspace.dart';
part 'assistant_plan.dart';
part 'assistant_follow_up.dart';
part 'assistant_today.dart';
part 'assistant_archive.dart';

class AssistantTurn {
  final String? question;
  final AssistantReply? reply;
  final AssistantPlan? plan;
  final MerchantAssistantTool? tool;
  final String? orderStatus;
  const AssistantTurn.question(String value) : question = value, reply = null, tool = null, plan = null, orderStatus=null;
  const AssistantTurn.reply(AssistantReply value) : reply = value, question = null, tool = null, plan = null, orderStatus=null;
  AssistantTurn.tool(MerchantAssistantTool value,{this.orderStatus}) : question = null, reply = null, tool = value, plan = null;
  AssistantTurn.plan(this.plan) : question=null,reply=null,tool=null,orderStatus=null;
}

enum MerchantAssistantTool { expiry, catalog, stock, orders, invoices, payments, statement, shopping, voucherReport, receivables, customerOverview, profitSummary, family, credit, stores, dailyBrief }

enum AssistantToolGroup { inventory, commerce, finance, household }

const assistantGroupLabels = {
  AssistantToolGroup.inventory: 'الأصناف والمخزون',
  AssistantToolGroup.commerce: 'البيع والتسوق',
  AssistantToolGroup.finance: 'المالية والتقارير',
  AssistantToolGroup.household: 'الأسرة والحسابات',
};

class AssistantToolSpec {
  final MerchantAssistantTool tool;
  final String label, title;
  final IconData icon;
  final AssistantToolGroup group;
  final bool accountScoped;
  final List<String> aliases;
  const AssistantToolSpec(this.tool, this.label, this.title, this.icon, this.group,
    {this.accountScoped = false, this.aliases = const []});
}

/// Single source of truth for commands, labels, icons and account scope.
const assistantTools = <AssistantToolSpec>[
  AssistantToolSpec(MerchantAssistantTool.catalog, 'إدارة الأصناف', 'إدارة أصناف البقالة وأسعارها',
    Icons.inventory_2_outlined, AssistantToolGroup.inventory,
    aliases: ['أصناف البقالة', 'إدارة الأسعار', 'تعديل الأسعار', 'عرض الأصناف والأسعار', 'إضافة صنف']),
  AssistantToolSpec(MerchantAssistantTool.stock, 'إدارة المخزون', 'إدارة مخزون البقالة',
    Icons.warehouse_outlined, AssistantToolGroup.inventory,
    aliases: ['مخزون البقالة', 'عرض المخزون', 'جرد المخزون', 'استلام البضاعة']),
  AssistantToolSpec(MerchantAssistantTool.expiry, 'صلاحية المنتجات', 'تقرير صلاحية المنتجات',
    Icons.event_busy_outlined, AssistantToolGroup.inventory,
    aliases: ['صلاحية الأصناف', 'عرض صلاحية المنتجات', 'الأصناف المنتهية',
      'ما الأصناف التي قاربت على الانتهاء', 'ما الأصناف التي قاربت على انتهاء الصلاحية']),
  AssistantToolSpec(MerchantAssistantTool.orders, 'طلبات العملاء', 'طلبات العملاء وعروض الأسعار',
    Icons.shopping_bag_outlined, AssistantToolGroup.commerce,
    aliases: ['إدارة المبيعات', 'طلبات البقالة', 'عروض أسعار العملاء']),
  AssistantToolSpec(MerchantAssistantTool.shopping, 'التسوق', 'التسوق من تاجر معتمد',
    Icons.shopping_cart_outlined, AssistantToolGroup.commerce, accountScoped: true,
    aliases: ['اشتي اشتري','تسوق','شراء أصناف', 'طلب بضاعة', 'الشراء من تاجر']),
  AssistantToolSpec(MerchantAssistantTool.invoices, 'فواتيري', 'فواتير مشترياتي',
    Icons.receipt_long_outlined, AssistantToolGroup.finance, accountScoped: true,
    aliases: ['اشتي فواتيري','وين فواتيري','عرض الفواتير', 'فواتير مشترياتي']),
  AssistantToolSpec(MerchantAssistantTool.payments, 'مدفوعاتي', 'مدفوعاتي',
    Icons.payments_outlined, AssistantToolGroup.finance, accountScoped: true,
    aliases: ['عرض المدفوعات']),
  AssistantToolSpec(MerchantAssistantTool.statement, 'كشف الحساب', 'كشف الحساب',
    Icons.account_balance_outlined, AssistantToolGroup.finance, accountScoped: true,
    aliases: ['عرض كشف الحساب','اشتي كشف حساب','هات كشف حساب','اعرض كشف حسابي']),
  AssistantToolSpec(MerchantAssistantTool.voucherReport, 'تقرير السندات', 'تقرير نشاط السندات',
    Icons.analytics_outlined, AssistantToolGroup.finance, accountScoped: true,
    aliases: ['تحليل السندات', 'نشاط السندات']),
  AssistantToolSpec(MerchantAssistantTool.receivables, 'مديونيات العملاء', 'مديونيات العملاء',
    Icons.account_balance_wallet_outlined, AssistantToolGroup.finance,
    aliases: ['من عليه فلوس','من عليه ديون','تقرير ديون العملاء', 'الديون المتأخرة']),
  AssistantToolSpec(MerchantAssistantTool.customerOverview, 'أرصدتي عند التجار', 'أرصدتي لدى التجار',
    Icons.account_balance_wallet_outlined, AssistantToolGroup.finance,
    aliases: ['كل حساباتي', 'كم علي عند كل التجار', 'إجمالي ديوني عند التجار']),
  AssistantToolSpec(MerchantAssistantTool.profitSummary, 'الأرباح والخسائر', 'ملخص الأرباح والخسائر',
    Icons.trending_up, AssistantToolGroup.finance,
    aliases: ['كم ربحت','اشتي اعرف ارباحي','صافي الأرباح', 'تقرير الأرباح', 'عرض الأرباح والخسائر']),
  AssistantToolSpec(MerchantAssistantTool.family,'أسرتي','تفويضات الأسرة ومصروفاتها',
    Icons.groups_outlined,AssistantToolGroup.household,aliases:['الاسرة','تفويضات الاسرة','مصروفات الاسرة','ميزانية الاسرة','صلاحيات الشراء']),
  AssistantToolSpec(MerchantAssistantTool.credit,'ائتماني','حدود الائتمان لدى المتاجر',
    Icons.credit_score_outlined,AssistantToolGroup.household,aliases:['كم باقي لي من الائتمان','حد الائتمان','رصيدي الائتماني']),
  AssistantToolSpec(MerchantAssistantTool.stores,'دليل المتاجر','المتاجر وطلبات فتح الحساب',
    Icons.storefront_outlined,AssistantToolGroup.household,aliases:['ابحث عن متجر','فتح حساب عند تاجر','طلبات حساباتي']),
  AssistantToolSpec(MerchantAssistantTool.dailyBrief,'ملخص المتجر','متابعة المتجر الآن',
    Icons.today_outlined,AssistantToolGroup.commerce,aliases:['ملخص اليوم','ايش عندي اليوم','لخص لي يومي','لخص لي المتجر']),
];

String normalizeMerchantCommand(String value) => value.trim()
    .replaceAll(RegExp(r'[؟?!.]+$'), '').trim().replaceAll(RegExp(r'\s+'), ' ');

AssistantToolSpec merchantToolSpec(MerchantAssistantTool tool) =>
    assistantTools.firstWhere((spec) => spec.tool == tool);

// Explicit commands only open tools; they never write to Odoo.
MerchantAssistantTool? merchantAssistantTool(String value) {
  final command = simplifyArabic(normalizeMerchantCommand(value));
  for (final spec in assistantTools) {
    if ([spec.label,...spec.aliases].any((alias)=>simplifyArabic(alias)==command)) return spec.tool;
  }
  return null;
}

bool isStockExpiryQuestion(String value) => merchantAssistantTool(value) == MerchantAssistantTool.expiry;
bool isAccountTool(MerchantAssistantTool tool) => merchantToolSpec(tool).accountScoped;
String merchantToolTitle(MerchantAssistantTool tool) => merchantToolSpec(tool).title;

bool merchantToolSupported(AssistantService service, MerchantAssistantTool tool) {
  if(tool==MerchantAssistantTool.dailyBrief||merchantToolSpec(tool).group==AssistantToolGroup.household)return service is OdooDiscuss;
  if (tool == MerchantAssistantTool.customerOverview) return service is CustomerOverviewService;
  if (isAccountTool(tool)) {
    return switch (tool) {
      MerchantAssistantTool.invoices || MerchantAssistantTool.payments => service is FinancialDocumentService,
      MerchantAssistantTool.statement => service is StatementService,
      MerchantAssistantTool.voucherReport => service is VoucherReportingService,
      MerchantAssistantTool.shopping => service is MerchantChatService && service is RemoteCatalogService,
      _ => false,
    };
  }
  return service is MerchantChatService && (switch (tool) {
    MerchantAssistantTool.expiry => service is StockAdminService && service is StockExpiryService,
    MerchantAssistantTool.catalog => service is CatalogAdminService,
    MerchantAssistantTool.stock => service is StockAdminService,
    MerchantAssistantTool.orders => service is QuoteService && service is MerchantOrderInboxService,
    MerchantAssistantTool.receivables => service is ReceivablesDashboardService,
    MerchantAssistantTool.profitSummary => service is ProfitSummaryService,
    _ => false,
  });
}

class AssistantChatPage extends StatefulWidget {
  final AssistantService service;
  const AssistantChatPage({super.key, required this.service});
  @override
  State<AssistantChatPage> createState() => _AssistantChatPageState();
}
class _AssistantChatPageState extends State<AssistantChatPage> with WidgetsBindingObserver {
  final composer = TextEditingController();
  final inputFocus = FocusNode();
  final history = ScrollController();
  AssistantPlan? currentPlan;
  AssistantAccountHint? accountHint;
  bool sameAccountOnly=false;
  bool dictating=false;
  Future<void> dictate()async{
    if(!active||dictating||busy||shoppingOpen)return;
    inputFocus.unfocus();
    final token=generation;
    dictating=true;
    try{
      final spoken=await Navigator.of(context).push<String>(MaterialPageRoute(
        builder:(_)=>const AssistantDictation()));
      if(!mounted||!active||generation!=token||spoken==null||busy||shoppingOpen)return;
      final value=[composer.text.trimRight(),spoken].where((s)=>s.isNotEmpty).join(' ');
      if(value.length>500){
        setState(()=>error='النص مع المسودة يتجاوز 500 حرف. اختصر رسالتك وأعد الإملاء.');
        return;
      }
      setState(()=>error=null);
      edit(value);
    }finally{dictating=false;}
  }
  void rememberAccount(MerchantChatAccount row){
    accountHint=(id:row.id,name:row.name,company:row.companyId);
  }
  void showPlan(AssistantPlan plan,{String? question}) {
    if(!active||busy||shoppingOpen)return;
    generation++;
    if(question!=null)composer.clear();
    setState((){
      error=null;currentPlan=plan;
      turns=[...turns,if(question!=null)AssistantTurn.question(question),AssistantTurn.plan(plan)];
    });
    latest();
  }
  void openStep(AssistantPlan plan,MerchantAssistantTool tool){
    if(!active||busy||shoppingOpen||!plan.steps.contains(tool)||!merchantToolSupported(widget.service,tool))return;
    currentPlan=plan;
    submit(merchantToolSpec(tool).label,fromPlan:true);
  }
  void latest() {
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted&&history.hasClients)history.jumpTo(0);
    });
  }
  void edit(String value){
    if (!active || busy || shoppingOpen) return;
    composer.value=TextEditingValue(text:value,selection:TextSelection.collapsed(offset:value.length));
    inputFocus.requestFocus();
  }
  Future<void> browse() async {
    if (!active || busy || shoppingOpen) return;
    final item=await showModalBottomSheet<MerchantAssistantTool>(context:context,isScrollControlled:true,
      showDragHandle:true,builder:(_)=>_ToolPicker(widget.service));
    if(mounted&&item!=null)await submit(merchantToolSpec(item).label);
  }
  Future<void> suggest(String text) async {
    final api=widget.service;
    if(api is! OdooDiscuss||busy||shoppingOpen||!active)return;
    final previous=generation;
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(scrollable:true,
      title:const Text('اقتراح أداة عبر نموذج خارجي؟'),
      content:Text('سيُرسل النص التالي فقط إلى مزود النموذج الذي يحدده خادم المتجر. قد تُحتسب تكلفة. احذف أي معلومات حساسة قبل الإرسال.\n\n$text'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('إرسال هذه الرسالة'))]));
    if(!mounted||confirmed!=true||previous!=generation||!active||busy||shoppingOpen)return;
    final token=++generation;
    setState((){busy=true;error=null;});
    try{
      final raw=await api.suggestAssistantTool(text);
      if(!mounted||!active||token!=generation)return;
      final plan=suggestedPlan(raw,api);
      if(plan!=null){
        setState((){currentPlan=plan;turns=[...turns,AssistantTurn.plan(plan)];});
        latest();
        return;
      }
      final tool=assistantSuggestion(raw,api);
      if(tool==null)throw const FormatException();
      final spec=merchantToolSpec(tool);
      setState(()=>turns=[...turns,AssistantTurn.reply(AssistantReply('suggestion',spec.label))]);
      latest();
    }catch(_){
      if(mounted&&generation==token)setState(()=>error='تعذّر الحصول على اقتراح. يمكنك استخدام الأدوات المحلية.');
    }finally{if(mounted&&generation==token)setState(()=>busy=false);}
  }
  List<AssistantTurn> turns = [];
  bool busy = false, active = true, shoppingOpen = false;
  AssistantToolGroup? toolGroup;
  int generation = 0;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() => active = state == AppLifecycleState.resumed);
    // Retain the active cart and retry key in memory, hidden while inactive.
    // Android microphone permission temporarily makes the app inactive.
    if (!active && !shoppingOpen && !(dictating && state==AppLifecycleState.inactive)) clear();
  }
  void clear() {
    if (shoppingOpen) return;
    generation++;
    composer.clear();
    setState(() {turns = []; currentPlan=null; accountHint=null; sameAccountOnly=false; busy = false; error = null;});
  }
  Future<void> submit(String question, {AssistantChoice? choice, String? merchant,bool fromPlan=false,String? orderStatus}) async {
    final value = question.trim();
    if (!active || busy || shoppingOpen || value.isEmpty || value.length > 500) return;
    final service = widget.service;
    final typed=choice==null&&!fromPlan;
    final follow=typed?_followUp(value,currentPlan,turns.lastOrNull?.tool):null;
    if(follow!=null&&follow.tool==null){
      inputFocus.unfocus();
      if(follow.notice!=null){
        setState(()=>error=follow.notice);
      }else{
        showPlan(currentPlan!,question:value);
      }
      return;
    }
    final plan=typed?localAssistantPlan(value,service):null;
    if(plan!=null){
      accountHint=null;
      inputFocus.unfocus();
      showPlan(plan,question:value);
      return;
    }
    final tool = choice == null ? follow?.tool??_matchTask(value) ??
        (shoppingHints(value).isNotEmpty ? MerchantAssistantTool.shopping : null) : null;
    if(follow?.sameAccount==true&&accountHint==null){
      setState(()=>error='اختر حساب التاجر أولًا من أداة الفواتير أو كشف الحساب.');
      return;
    }
    if(follow!=null&&tool!=null&&!merchantToolSupported(service,tool)){
      setState(()=>error='هذه الأداة غير متاحة في حسابك.');
      return;
    }
    if(!fromPlan&&(tool==null||currentPlan?.steps.contains(tool)!=true))currentPlan=null;
    if(tool==null||!isAccountTool(tool))accountHint=null;
    sameAccountOnly=follow?.sameAccount==true;
    inputFocus.unfocus();
    latest();
    if (tool != null && merchantToolSupported(service, tool)) {
      if(currentPlan?.steps.contains(tool)==true)currentPlan!.opened.add(tool);
      generation++;
      composer.clear();
      setState(() {
        error = null;
        turns = [...turns, AssistantTurn.question(value), AssistantTurn.tool(tool,orderStatus:orderStatus)];
      });
      return;
    }
    final token = ++generation;
    setState(() {
      error = null; busy = true;
      turns = [...turns, AssistantTurn.question(value)];
    });
    composer.clear();
    try {
      final result = choice == null
        ? await widget.service.askAssistant(value)
        : await widget.service.selectAssistantAccount(merchant!, choice.id);
      if (mounted && generation == token && active) {
        if(result.kind=='balance'&&result.accountId!=null&&result.merchant!=null){
          accountHint=(id:result.accountId!,name:result.merchant!,company:null);
        }
        setState(() => turns = [...turns, AssistantTurn.reply(result)]);
      }
    } catch (e) {
      if (mounted && generation == token) setState(() => error = e is ChatFailure
        ? e.message : 'تعذر الاتصال بالمساعد. لا يمكن اعتبار الرصيد صفراً.');
    } finally {
      if (mounted && generation == token) setState(() => busy = false);
    }
  }
  Future<void> openHistory()async{
    final service=widget.service;
    if(busy||shoppingOpen||!active||service is! OdooDiscuss)return;
    final store=service.assistantHistory;
    if(store==null||!store.active())return;
    final token=generation;
    inputFocus.unfocus();
    final result=await Navigator.push<_ArchiveResult>(context,MaterialPageRoute(
      builder:(_)=>_ArchivePage(store,_snapshot(turns),
        [for(final tool in currentPlan?.steps??const <MerchantAssistantTool>[])tool.name],
        composer.text.isNotEmpty)));
    if(!mounted||!active||result==null||generation!=token||!store.active()||
        widget.service!=service||shoppingOpen||busy)return;
    final draft=result.draft;
    if(draft!=null){edit(draft);return;}
    final chat=result.resume;
    if(chat==null)return;
    final steps=[for(final key in chat.steps)assistantSuggestion(key,service)].whereType<MerchantAssistantTool>().toList();
    final plan=steps.length>=2&&steps.length==chat.steps.length?AssistantPlan._(steps):null;
    clear();
    setState((){
      currentPlan=plan;
      turns=[
        for(final line in chat.lines)
          if(line.question)AssistantTurn.question(line.text)
          else AssistantTurn.reply(AssistantReply('saved',line.text)),
        if(plan!=null)AssistantTurn.plan(plan),
      ];
    });
    latest();
  }
  Future<void> openCatalog() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssistantCatalogPage(service: widget.service)));
  }
  @override
  void dispose() {
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    inputFocus.dispose(); history.dispose(); composer.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !shoppingOpen,
    child: Scaffold(
    appBar: AppBar(title: const Text('مساعد متجري'), actions: [
      if(widget.service is OdooDiscuss&&(widget.service as OdooDiscuss).assistantHistory!=null)
        IconButton(tooltip:'المحادثات المحفوظة',icon:const Icon(Icons.bookmarks_outlined),
          onPressed:busy||shoppingOpen||!active?null:openHistory),
      IconButton(onPressed: busy || shoppingOpen || !active ? null : openCatalog, tooltip: 'البحث عن الأصناف', icon: const Icon(Icons.storefront)),
      IconButton(onPressed: shoppingOpen || !active ? null : clear, tooltip: 'مسح المحادثة', icon: const Icon(Icons.delete_outline))
    ]),
    body: Offstage(offstage: !active, child: SafeArea(child: Column(children: [

      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        PopupMenuButton<String>(
          tooltip: 'تصنيف أدوات المحادثة',
          enabled: active && !busy && !shoppingOpen,
          initialValue: toolGroup?.name ?? 'all',
          icon: Icon(Icons.tune, color: toolGroup == null ? null : Theme.of(context).colorScheme.primary),
          onSelected: (value) => setState(() => toolGroup = value == 'all'
            ? null : AssistantToolGroup.values.byName(value)),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'all', child: Text('كل الأدوات')),
            for (final entry in assistantGroupLabels.entries)
              if (assistantTools.any((spec) => spec.group == entry.key && merchantToolSupported(widget.service, spec.tool)))
                PopupMenuItem(value: entry.key.name, child: Text(entry.value)),
          ],
        ),
        Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final spec in assistantTools)
              if ((toolGroup == null || spec.group == toolGroup) && merchantToolSupported(widget.service, spec.tool))
                Padding(padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ActionChip(label: Text(spec.label), avatar: Icon(spec.icon, size: 18),
                    onPressed: busy || shoppingOpen || !active ? null : () => submit(spec.label))),
          ]))),
      ])),
      if (toolGroup != null) Align(alignment: AlignmentDirectional.centerStart, child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 24, bottom: 4),
        child: Text(assistantGroupLabels[toolGroup]!, style: Theme.of(context).textTheme.labelSmall))),
      Expanded(child: ListView.builder(controller:history, reverse: true, padding: const EdgeInsets.all(12),
        itemCount: turns.length + 1, itemBuilder: (context, index) {
          if(index==turns.length)return turns.isEmpty
              ? _AssistantWelcome(service:widget.service,onExample:edit,browse:browse)
              : const SizedBox.shrink();
          final turn = turns[turns.length - index - 1];
          if (turn.question != null) return _AssistantQuestion(turn.question!,
              busy||shoppingOpen?null:()=>edit(turn.question!));
          final plan=turn.plan;
          if(plan!=null){
            if(index!=0)return Card(child:ListTile(leading:const Icon(Icons.checklist_rounded),
              title:Text('خطوات طلبك · ${plan.opened.length}/${plan.steps.length}'),
              trailing:const Icon(Icons.chevron_left),onTap:busy||shoppingOpen?null:()=>showPlan(plan)));
            return _PlanCard(plan,busy||shoppingOpen?null:(tool)=>openStep(plan,tool));
          }
          final tool = turn.tool;
          if (tool != null) {
            if (index != 0) return Card(child: ListTile(
              leading: Icon(merchantToolSpec(tool).icon),
              title: Text(merchantToolTitle(tool)),
              subtitle: const Text('فتح البيانات الحالية'),
              trailing:const Icon(Icons.refresh),onTap: busy||shoppingOpen?null:()=>submit(merchantToolSpec(tool).label,orderStatus:turn.orderStatus)));
            if(tool==MerchantAssistantTool.dailyBrief){
              return _TodayCard(key:ObjectKey(turn),api:widget.service as OdooDiscuss,
                open:(target,status){
                  final activePlan=currentPlan;
                  submit(merchantToolSpec(target).label,fromPlan:activePlan!=null,orderStatus:status);
                });
            }
            if(merchantToolSpec(tool).group==AssistantToolGroup.household) {
              return _HouseholdCard(api:widget.service as OdooDiscuss,tool:tool);
            }
            if (tool == MerchantAssistantTool.customerOverview) return Card(
              key: ObjectKey(turn), child: Padding(padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(merchantToolTitle(tool), style: Theme.of(context).textTheme.titleMedium),
                  SizedBox(height: (MediaQuery.sizeOf(context).height * .65).clamp(320.0, 500.0).toDouble(),
                    child: CustomerOverviewPanel(service: widget.service as CustomerOverviewService)),
                ])));
            if (tool == MerchantAssistantTool.expiry) return AssistantExpiryCard(
              key: ObjectKey(turn),
              merchant: widget.service as MerchantChatService,
              warehouses: widget.service as StockAdminService,
              expiry: widget.service as StockExpiryService);
            if (isAccountTool(tool)) return AssistantAccountToolCard(
              key: ObjectKey(turn), service: widget.service, tool: tool,
              accountHint:accountHint,sameAccountOnly:sameAccountOnly,onAccount:rememberAccount,
              hints: tool==MerchantAssistantTool.shopping && turns.length>=2
                ? shoppingHints(turns[turns.length-2].question??'') : const [],
              onShoppingOpen: (value) => setState(() => shoppingOpen = value));
            return AssistantMerchantCard(key: ObjectKey(turn), service: widget.service, tool: tool,
              orderStatus:turn.orderStatus);
          }
          final reply = turn.reply!;
          if(reply.kind=='suggestion')return Card(child:ListTile(
            leading:const Icon(Icons.auto_awesome_outlined),title:Text(reply.text),
            subtitle:const Text('أداة مقترحة · اضغط لفتحها'),trailing:const Icon(Icons.chevron_left),
            onTap:busy||shoppingOpen?null:()=>submit(reply.text)));
          if(index==0 && (reply.kind=='help'||reply.kind=='notice')){
            final question=turns.length>=2?turns[turns.length-2].question:null;
            return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(
              crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                Text(reply.text),const SizedBox(height:8),
                FilledButton.tonalIcon(onPressed:busy?null:browse,icon:const Icon(Icons.grid_view),label:const Text('اختيار أداة')),
                if(question!=null&&widget.service is OdooDiscuss&&reply.kind=='help')
                  TextButton.icon(onPressed:busy?null:()=>suggest(question),icon:const Icon(Icons.auto_awesome_outlined),
                    label:const Text('اقتراح عبر نموذج خارجي')),
              ])));
          }
          if(index==0&&reply.kind=='balance'&&accountHint!=null&&!busy&&active){
            return Column(children:[AssistantCard(reply:reply),_BalanceActions(widget.service,submit)]);
          }
          return AssistantCard(reply: reply, onChoose: busy || index != 0 ? null : (choice) =>
            submit('اخترت ' + choice.merchant + ' — حساب ' + choice.id.toString(),
              choice: choice, merchant: reply.merchant));
        })),
      if(currentPlan!=null&&!busy&&!shoppingOpen&&turns.isNotEmpty&&turns.last.tool!=null)
        _PlanBar(currentPlan!,turns.last.tool,()=>showPlan(currentPlan!),()=>setState(()=>currentPlan=null),
          (tool)=>openStep(currentPlan!,tool)),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.all(8), child: Text(error!,
        style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (shoppingOpen) const Padding(padding: EdgeInsets.all(6),
        child: Text('أغلق أداة التسوق قبل بدء طلب أو محادثة أخرى.')),
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        IconButton(tooltip:'قائمة الأدوات',onPressed:busy||shoppingOpen?null:browse,icon:const Icon(Icons.add_circle_outline)),
        Expanded(child: TextField(controller: composer, focusNode:inputFocus, enabled: !busy && !shoppingOpen, maxLength: 500,
          minLines: 1, maxLines: 3, textInputAction:TextInputAction.send, onSubmitted: submit,
          decoration: const InputDecoration(hintText: 'اكتب سؤالاً أو اختر أداة…', counterText: '', border: OutlineInputBorder()))),
        if(Platform.isAndroid)IconButton(tooltip:'إملاء صوتي',onPressed:busy||shoppingOpen?null:dictate,
          icon:const Icon(Icons.mic_none_rounded)),
        IconButton.filled(onPressed: busy || shoppingOpen ? null : () => submit(composer.text),
          tooltip: 'إرسال السؤال', icon: const Icon(Icons.send))
      ])),
    ])))));
}

// Private merchant report. Reuse the native report, with company and warehouse
// derived from the authenticated session, not from user-supplied identifiers.
class AssistantExpiryCard extends StatefulWidget {
  final MerchantChatService merchant;
  final StockAdminService warehouses;
  final StockExpiryService expiry;
  const AssistantExpiryCard({super.key, required this.merchant,
    required this.warehouses, required this.expiry});
  @override
  State<AssistantExpiryCard> createState() => _AssistantExpiryCardState();
}

class _AssistantExpiryCardState extends State<AssistantExpiryCard> {
  int? company, selected;
  List<StockWarehouse>? rows;
  bool loading = false;
  String? error;
  @override
  void initState() {super.initState(); load();}
  Future<void> load() async {
    if (loading) return;
    setState(() {loading = true; error = null; company = null; selected = null; rows = null;});
    try {
      final scope = await widget.merchant.merchantCompany();
      if (!mounted) return;
      if (scope == null || scope <= 0) {
        setState(() => error = 'هذا التقرير متاح لصاحب متجر مصرح له فقط.');
        return;
      }
      final result = await widget.warehouses.stockWarehouses(scope);
      if (!mounted) return;
      setState(() {
        company = scope; rows = result;
        if (result.length == 1) selected = result.single.id;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر قراءة المستودعات المصرح بها.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('تقرير صلاحية المنتجات', style: Theme.of(context).textTheme.titleMedium),
      const Text('قراءة خاصة من أودو — لا تغيّر المخزون.'),
      if (loading) const LinearProgressIndicator(),
      if (error != null) ...[
        Text(error!),
        TextButton(onPressed: load, child: const Text('إعادة التحقق')),
      ],
      if (rows?.isEmpty == true) const Text('لا توجد مستودعات مصرح بها.'),
      if (rows?.isNotEmpty == true)
        DropdownButtonFormField<int>(
          value: selected, isExpanded: true,
          decoration: const InputDecoration(labelText: 'المستودع'),
          items: [for (final row in rows!) DropdownMenuItem(
            value: row.id, child: Text(row.name))],
          onChanged: (value) => setState(() => selected = value)),
      if (company != null && selected != null)
        SizedBox(height: 440, child: StockExpiryPanel(
          key: ValueKey('expiry:$company:$selected'), service: widget.expiry,
          company: company!, warehouse: selected!, embedded: true)),
    ]),
  ));
}

class AssistantMerchantCard extends StatefulWidget {
  final AssistantService service;
  final MerchantAssistantTool tool;
  final String? orderStatus;
  const AssistantMerchantCard({super.key, required this.service, required this.tool, this.orderStatus});
  @override
  State<AssistantMerchantCard> createState() => _AssistantMerchantCardState();
}
class _AssistantMerchantCardState extends State<AssistantMerchantCard> {
  int? company;
  bool loading = false;
  String? error;
  @override
  void initState() {super.initState(); resolveCompany();}
  Future<void> resolveCompany() async {
    if (loading) return;
    setState(() {loading = true; company = null; error = null;});
    try {
      final scope = await (widget.service as MerchantChatService).merchantCompany();
      if (!mounted) return;
      if (scope == null || scope <= 0) {
        setState(() => error = 'هذه الأداة متاحة لصاحب متجر مصرح له فقط.');
      } else {
        setState(() => company = scope);
      }
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر التحقق من صلاحيات المتجر.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(merchantToolTitle(widget.tool), style: Theme.of(context).textTheme.titleMedium),
        const Text('بيانات أودو الأصلية. التعديلات من الأدوات وبعد التأكيد فقط.'),
        if (loading) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!),
          TextButton(onPressed: resolveCompany, child: const Text('إعادة التحقق')),
        ],
        if (company != null) SizedBox(height: 500, child: switch (widget.tool) {
          MerchantAssistantTool.catalog => CatalogAdminPanel(service: widget.service as CatalogAdminService,
              company: company!, embedded: true),
          MerchantAssistantTool.stock => StockAdminPanel(service: widget.service as StockAdminService,
              company: company!, embedded: true),
          MerchantAssistantTool.receivables => ReceivablesDashboardPanel(
            service: widget.service as ReceivablesDashboardService, company: company!),
          MerchantAssistantTool.profitSummary => ProfitSummaryPanel(
            service: widget.service as ProfitSummaryService, company: company!),
          MerchantAssistantTool.orders => QuotePanel(service: widget.service as QuoteService,
            account: 0, company: company!, merchantInbox: true, initialStatus:widget.orderStatus??'open',
            close: () => setState(() => company = null), draft: (_) {},
            openCustomer: (account, name) => Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
              MerchantAccountThread(service: widget.service as MerchantChatService,
                account: MerchantChatAccount(account, company!, name), company: company!)))),
          _ => const SizedBox.shrink(),
        }),
        if (company == null && !loading && error == null)
          TextButton(onPressed: resolveCompany, child: const Text('فتح الأداة مجدداً')),
      ],
    ),
  ));
}

// Account-scoped customer tools. No IDs are taken from free-form text.
class AssistantAccountToolCard extends StatefulWidget {
  final AssistantService service;
  final MerchantAssistantTool tool;
  final ValueChanged<bool> onShoppingOpen;
  final List<ShoppingHint> hints;
  final AssistantAccountHint? accountHint;
  final bool sameAccountOnly;
  final ValueChanged<MerchantChatAccount>? onAccount;
  const AssistantAccountToolCard({super.key,this.accountHint,this.sameAccountOnly=false,this.onAccount, required this.service, required this.tool,
    required this.onShoppingOpen,this.hints=const []});
  @override
  State<AssistantAccountToolCard> createState() => _AssistantAccountToolCardState();
}
class _AssistantAccountToolCardState extends State<AssistantAccountToolCard> with AutomaticKeepAliveClientMixin {
  @override bool get wantKeepAlive=>opened && widget.tool==MerchantAssistantTool.shopping;
  List<MerchantChatAccount> accounts = [];
  int? selected, next;
  bool busy = false, opened = false;
  String? error;
  @override
  void initState() {super.initState(); load();}
  Future<void> load({bool append = false}) async {
    if (busy || opened) return;
    final cursor = append ? next : null;
    setState(() {busy = true; error = null; if (!append) {accounts = []; selected = null; next = null;}});
    try {
      final result = await widget.service.assistantMerchants(before: cursor);
      if (!mounted) return;
      setState(() {
        accounts = [...accounts, ...result.rows.where((row) => !accounts.any((old) => old.id == row.id))];
        next = result.next;
      });
    } catch (_) {
      if (mounted) setState(() {accounts = []; selected = null; next = null;
        error = 'تعذر قراءة الحسابات التجارية المعتمدة.';});
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  void openTool() {
    final account=accounts.where((row)=>row.id==selected).firstOrNull;
    if(account==null||busy)return;
    widget.onAccount?.call(account);
    if (widget.tool == MerchantAssistantTool.shopping) widget.onShoppingOpen(true);
    setState(() => opened = true);
    updateKeepAlive();
  }
  void closeTool() {
    setState(() => opened = false);
    updateKeepAlive();
    if (widget.tool == MerchantAssistantTool.shopping) widget.onShoppingOpen(false);
  }
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final hint=widget.accountHint;
    final previous=hint==null?null:accounts.where((row)=>_matchesAccount(hint,row)).firstOrNull;
    final account = accounts.where((row) => row.id == selected).firstOrNull;
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(merchantToolTitle(widget.tool), style: Theme.of(context).textTheme.titleMedium),
        if(widget.hints.isNotEmpty&&!opened)...[
          const Text('قائمة مقترحة · اختر التاجر ثم طابق كل صنف مع كتالوجه.'),
          Wrap(spacing:6,children:[for(final item in widget.hints)Chip(label:Text(item.label))]),
        ],
        const Text('اختر حساب التاجر المعتمد. لا تُعرض بيانات حساب آخر.'),
        if (busy) const LinearProgressIndicator(),
        if (error != null) ...[Text(error!), TextButton(onPressed: () => load(), child: const Text('إعادة المحاولة'))],
        if (!busy && error == null && accounts.isEmpty && next == null) const Text('لا توجد حسابات معتمدة.'),
        if(!busy&&!opened&&previous!=null&&selected==null)
          ActionChip(avatar:const Icon(Icons.history,size:18),
            label:Text('نفس الحساب · ${previous.name} — ${previous.id}',overflow:TextOverflow.ellipsis),
            onPressed:()=>setState(()=>selected=previous.id)),
        if(widget.sameAccountOnly&&!busy&&error==null&&previous==null)
          Text(next!=null?'حمّل المزيد للبحث عن الحساب السابق.':'لم يعد الحساب السابق متاحًا. افتح الأداة من جديد لاختيار تاجر.'),
        if (accounts.isNotEmpty&&(!widget.sameAccountOnly||previous!=null)) DropdownButtonFormField<int>(
          value: selected, isExpanded: true,
          decoration: const InputDecoration(labelText: 'حساب التاجر'),
          items: [for (final row in accounts) if(!widget.sameAccountOnly||row==previous) DropdownMenuItem(value: row.id,
            child: Text('${row.name} — ${row.id}', overflow: TextOverflow.ellipsis))],
          onChanged: busy || opened ? null : (value) => setState(() => selected = value)),
        if (next != null && !opened) TextButton(onPressed: busy ? null : () => load(append: true),
          child: const Text('المزيد من الحسابات')),
        if (account != null && !opened) FilledButton(
          onPressed: busy ? null : openTool,
          child: Text(widget.tool == MerchantAssistantTool.shopping ? 'فتح كتالوج التاجر' :
            widget.tool == MerchantAssistantTool.statement ? 'عرض كشف الحساب' :
            widget.tool == MerchantAssistantTool.voucherReport ? 'فتح تقرير السندات' : 'عرض المستندات')),
        if (account != null && opened) SizedBox(
          height: (MediaQuery.sizeOf(context).height * .65).clamp(320.0, 480.0).toDouble(),
          child: switch (widget.tool) {
          MerchantAssistantTool.shopping => RemoteCatalogPanel(
            key: ValueKey('shopping:${account.id}'),
            service: widget.service as RemoteCatalogService, account: account.id,
            autoLoad: true, keepUnconfirmedOpen: true, hints:widget.hints, close: closeTool),
          MerchantAssistantTool.statement => StatementPanel(service: widget.service as StatementService,
            account: account.id, close: closeTool),
          MerchantAssistantTool.voucherReport => VoucherReportPanel(
            service: widget.service as VoucherReportingService, account: account.id,
            company: null, close: closeTool),
          _ => FinancialDocumentsPanel(service: widget.service as FinancialDocumentService,
            account: account.id, initialPayments: widget.tool == MerchantAssistantTool.payments,
            autoLoad: true, close: closeTool),
        }),
      ],
    )));
  }
}

class AssistantCard extends StatelessWidget {
  final AssistantReply reply;
  final ValueChanged<AssistantChoice>? onChoose;
  const AssistantCard({super.key, required this.reply, this.onChoose});
  @override
  Widget build(BuildContext context) {
    final amount = reply.balance;
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.auto_awesome_outlined), SizedBox(width: 8), Text('مساعد متجري')]),
        const SizedBox(height: 8),
        Text(reply.text),
        if (reply.kind == 'balance' && amount != null) ...[
          MatjariBalanceSummary(
            merchant: reply.merchant!,
            label: amount > 0 ? 'المبلغ المستحق عليك' : amount < 0 ? 'رصيد لصالحك' : 'صافي الرصيد صفر',
            amount: '${amount.abs()} ${reply.currency!}',
            date: reply.date!,
            account: '${reply.accountId}',
          ),
        ],
        if (reply.kind == 'choose_account')
          for (final choice in reply.choices) ListTile(
            title: Text(choice.merchant),
            subtitle: Text('حساب ' + choice.id.toString() + ' · ' + choice.state),
            trailing: OutlinedButton(onPressed: onChoose == null ? null : () => onChoose!(choice),
              child: const Text('اختيار'))),
      ])));
  }
}

class AssistantCatalogPage extends StatefulWidget {
  final AssistantService service;
  const AssistantCatalogPage({super.key, required this.service});
  @override
  State<AssistantCatalogPage> createState() => _AssistantCatalogPageState();
}
class _AssistantCatalogPageState extends State<AssistantCatalogPage> with WidgetsBindingObserver {
  final query = TextEditingController();
  List<MerchantChatAccount> accounts = [];
  int? selected, next;
  AssistantCatalog? result;
  bool busy = false, active = true;
  int generation = 0;
  String? error;
  @override
  void initState() {
    super.initState(); WidgetsBinding.instance.addObserver(this); loadAccounts();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (!mounted) return;
    if (!active) {
      generation++; query.clear();
      setState(() {accounts = []; selected = null; next = null; result = null; error = null; busy = false;});
    } else {loadAccounts();}
  }
  Future<void> loadAccounts({bool append = false}) async {
    if (busy || !active) return;
    final token = ++generation;
    setState(() {busy = true; error = null;});
    try {
      final page = await widget.service.assistantMerchants(before: append ? next : null);
      if (mounted && token == generation) setState(() {
        accounts = append ? [...accounts, ...page.rows.where((r) => !accounts.any((a) => a.id == r.id))] : page.rows;
        next = page.next;
        if (!accounts.any((a) => a.id == selected)) selected = null;
      });
    } catch (e) {
      if (mounted && token == generation) setState(() {
        accounts = []; selected = null; next = null; result = null;
        error = e is ChatFailure ? e.message : 'تعذر قراءة الحسابات المعتمدة.';
      });
    } finally {if (mounted && token == generation) setState(() => busy = false);}
  }
  Future<void> search() async {
    final account = selected, text = query.text.trim();
    if (!active || busy || account == null || text.isEmpty || text.length > 100) return;
    final token = ++generation;
    setState(() {busy = true; error = null; result = null;});
    try {
      final found = await widget.service.searchAssistantCatalog(account, text);
      if (mounted && generation == token) setState(() => result = found);
    } catch (e) {
      if (mounted && generation == token) setState(() => error = e is ChatFailure ? e.message : 'تعذر البحث في كتالوج أودو.');
    } finally {if (mounted && generation == token) setState(() => busy = false);}
  }
  @override
  void dispose() {
    generation++; WidgetsBinding.instance.removeObserver(this); query.dispose(); super.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مساعد المبيعات — البحث'), actions: [
      IconButton(onPressed: busy ? null : () => loadAccounts(), tooltip: 'تحديث الحسابات', icon: const Icon(Icons.refresh))
    ]),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(12), children: [
      const Text('اختر التاجر المعتمد قبل البحث. الأسعار النهائية تحددها عروض أودو.'),
      const SizedBox(height: 8),
      DropdownButton<int>(isExpanded: true, value: selected, hint: const Text('اختر حساب التاجر'),
        items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name + ' — ' + a.id.toString()))).toList(),
        onChanged: busy ? null : (id) => setState(() {selected = id; result = null; error = null;})),
      if (next != null) TextButton(onPressed: busy ? null : () => loadAccounts(append: true), child: const Text('المزيد من الحسابات')),
      Row(children: [
        Expanded(child: TextField(controller: query, enabled: selected != null && !busy,
          maxLength: 100, onSubmitted: (_) => search(),
          decoration: const InputDecoration(labelText: 'اسم الصنف', counterText: ''))),
        IconButton(onPressed: selected == null || busy ? null : search, tooltip: 'بحث في الكتالوج', icon: const Icon(Icons.search)),
      ]),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if (result?.products.isEmpty == true) const Text('لا توجد أصناف مطابقة.'),
      if (result != null)
        for (final p in result!.products) Card(child: ListTile(
          title: Text(p.name), subtitle: Text('الوحدة: ' + p.unit),
          trailing: Text(p.availability == 'available' ? 'متوفر' : p.availability == 'out_of_stock' ? 'غير متوفر' : 'غير محدد'))),
      if (result?.more == true) const Text('هناك نتائج إضافية. ضيّق البحث باسم أكثر تحديداً.'),
    ])));
}
