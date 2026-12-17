import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'odoo_discuss.dart';
import 'trade_card.dart';
import 'quote_panel.dart';
import 'catalog_admin.dart';
import 'catalog_admin_panel.dart';
import 'remote_catalog_panel.dart';
import 'statement_service.dart';
import 'statement_panel.dart';
import 'financial_documents.dart';
import 'financial_documents_panel.dart';
import 'voucher_service.dart';
import 'voucher_panel.dart';
import 'voucher_proof_panel.dart';

class MerchantChatDirectory extends StatefulWidget {
  final MerchantChatService service;
  final bool familyMode;
  const MerchantChatDirectory({super.key, required this.service, this.familyMode = false});
  @override
  State<MerchantChatDirectory> createState() => _MerchantChatDirectoryState();
}
class _MerchantChatDirectoryState extends State<MerchantChatDirectory> {
  List<MerchantChatAccount> rows = [];
  int? company, next;
  bool merchant = false, busy = false;
  String? error;
  @override
  void initState() {super.initState(); initialize();}
  Future<void> initialize() async {
    try {
      final value = await widget.service.merchantCompany();
      if (mounted) setState(() => company = value);
    } catch (_) {}
    if (mounted) await load();
  }
  Future<void> load({bool append = false}) async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      final data = await widget.service.merchantAccounts(companyId: merchant ? company : null, before: append ? next : null);
      if (mounted) setState(() {
        rows = append ? [...rows, ...data.rows.where((r) => !rows.any((old) => old.id == r.id))] : data.rows;
        next = data.next;
      });
    } catch (e) {
      if (mounted) setState(() {rows = []; next = null; error = e is ChatFailure ? e.message : 'تعذر تحميل الحسابات.';});
    } finally {if (mounted) setState(() => busy = false);}
  }
  Future<void> openCatalogAdmin() async {
    final service=widget.service, selectedCompany=company;
    if(busy||widget.familyMode||selectedCompany==null||service is! CatalogAdminService)return;
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>CatalogAdminPanel(
      service:service as CatalogAdminService,company:selectedCompany)));
  }
  Future<void> openInbox() async {
    final service=widget.service, selectedCompany=company;
    if(busy||widget.familyMode||selectedCompany==null||
      service is! QuoteService||service is! MerchantOrderInboxService)return;
    await Navigator.of(context).push(MaterialPageRoute(builder:(context)=>Scaffold(
      appBar:AppBar(title:const Text('طلبات البقالة')),
      body:SafeArea(child:QuotePanel(
        service:service as QuoteService,account:0,company:selectedCompany,merchantInbox:true,
        refreshInterval:const Duration(seconds:20),draft:(_){},
        close:()=>Navigator.of(context).pop(),
        openCustomer:(account,name)=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>
          MerchantAccountThread(service:widget.service,account:MerchantChatAccount(account,selectedCompany,name),
            company:selectedCompany))),
      )),
    )));
    if(mounted)load();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.familyMode ? 'محادثات الأسرة' : 'المحادثات التجارية'), actions: [
      if(!widget.familyMode&&company!=null&&widget.service is CatalogAdminService)
        IconButton(tooltip:'إدارة أصناف البقالة',icon:const Icon(Icons.inventory_2_outlined),
          onPressed:busy?null:openCatalogAdmin),
      if(!widget.familyMode&&company!=null&&widget.service is QuoteService&&widget.service is MerchantOrderInboxService)
        IconButton(tooltip:'طلبات البقالة',icon:const Icon(Icons.shopping_bag_outlined),
          onPressed:busy?null:openInbox),
      IconButton(onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh), tooltip: 'تحديث')
    ]),
    body: SafeArea(child: Column(children: [
      if (!widget.familyMode && company != null) SegmentedButton<bool>(segments: const [
        ButtonSegment(value: false, label: Text('تجار حساباتي')),
        ButtonSegment(value: true, label: Text('عملاء مؤسستي')),
      ], selected: {merchant}, onSelectionChanged: busy ? null : (value) {
        setState(() {merchant = value.single; rows = []; next = null;});
        load();
      }),
      if(!widget.familyMode&&merchant&&company!=null&&widget.service is QuoteService&&widget.service is MerchantOrderInboxService)
        Padding(padding:const EdgeInsets.fromLTRB(12,8,12,0),child:FilledButton.icon(
          onPressed:busy?null:openInbox,icon:const Icon(Icons.shopping_bag_outlined),
          label:const Text('إدارة طلبات العملاء'))),
      Padding(padding: const EdgeInsets.all(12), child: Text(widget.familyMode ? 'المحادثة الخاصة بين رب الأسرة والعضو المعتمد.' : 'المحادثات متاحة للحسابات التجارية النشطة والمعتمدة فقط.')),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      Expanded(child: ListView(children: [
        if (!busy && error == null && rows.isEmpty) ListTile(title: Text(widget.familyMode ? 'لا توجد عضويات أسرية نشطة' : 'لا توجد حسابات نشطة')),
        for (final account in rows) ListTile(leading: Icon(widget.familyMode || merchant ? Icons.person : Icons.storefront),
          title: Text(account.name), subtitle: Text(widget.familyMode ? 'عضوية معتمدة' : 'حساب معتمد'),
          onTap: busy ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
            MerchantAccountThread(service: widget.service, account: account, company: merchant ? company : null, familyMode: widget.familyMode)))),
        if (next != null) TextButton(onPressed: busy ? null : () => load(append: true), child: const Text('تحميل المزيد'))
      ])),
    ])));
}

String merchantRequestKey() {
  final random = Random.secure();
  return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

class MerchantAccountThread extends StatefulWidget {
  final MerchantChatService service;
  final MerchantChatAccount account;
  final int? company;
  final bool familyMode;
  const MerchantAccountThread({super.key, required this.service, required this.account, this.company, this.familyMode = false});
  @override
  State<MerchantAccountThread> createState() => _MerchantAccountThreadState();
}
class _MerchantAccountThreadState extends State<MerchantAccountThread> with WidgetsBindingObserver {
  bool showCard = false, quotesOpen = false, catalogOpen = false, statementOpen = false, documentsOpen = false, vouchersOpen = false, pickingProof = false;
  final composer = TextEditingController();
  List<ChatMessage> rows = [];
  bool loading = false, sending = false, allowed = false, more = true, foreground = true;
  String? error, retryKey, retryText;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!vouchersOpen && !documentsOpen && !statementOpen && !catalogOpen && !quotesOpen && !showCard && foreground && mounted && ModalRoute.of(context)?.isCurrent == true && rows.length <= 50) load();
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground && mounted) setState(() {allowed = false; quotesOpen = false; showCard = false; catalogOpen = false; statementOpen = false; documentsOpen = false; if (!pickingProof) vouchersOpen = false; rows = [];});
    if (foreground && mounted && !pickingProof) load();
  }
  Future<void> load({bool older = false}) async {
    if (loading || sending || !foreground || pickingProof) return;
    setState(() {loading = true; error = null;});
    try {
      final result = await widget.service.merchantMessages(widget.account.id, companyId: widget.company,
        before: older && rows.isNotEmpty ? rows.last.id : null);
      if (mounted && foreground) setState(() {
        rows = older ? [...rows, ...result.where((m) => !rows.any((old) => old.id == m.id))] : result;
        allowed = true; more = result.length == 50;
      });
    } catch (e) {
      if (mounted) setState(() {rows = []; allowed = false; quotesOpen = false; showCard = false; catalogOpen = false; statementOpen = false; documentsOpen = false; vouchersOpen = false; error = e is ChatFailure ? e.message : 'المحادثة غير متاحة.';});
    } finally {if (mounted) setState(() => loading = false);}
  }
  Future<Uint8List?> selectProof() async {
    if (!mounted || !foreground || !allowed || pickingProof || !vouchersOpen ||
        widget.familyMode) return null;
    setState(() {pickingProof = true; allowed = false; rows = [];});
    Uint8List? selected;
    Object? pickerError;
    try {
      selected = await pickVoucherProof();
    } catch (e) {
      pickerError = e;
    }
    if (!mounted) return null;
    try {
      if (!foreground || !vouchersOpen) return null;
      final result = await widget.service.merchantMessages(widget.account.id, companyId: widget.company);
      if (!mounted || !foreground || !vouchersOpen) return null;
      setState(() {allowed = true; rows = result; more = result.length == 50;});
      if (pickerError != null) throw const FormatException('Invalid selected image');
      return selected;
    } finally {
      if (mounted) setState(() {
        pickingProof = false;
        if (!allowed || !foreground) {vouchersOpen = false; allowed = false; rows = [];}
      });
    }
  }

  Future<void> send() async {
    if (!allowed || sending || loading || composer.text.trim().isEmpty) return;
    final body = composer.text.trim();
    if (retryText != null && retryText != body) return;
    retryKey ??= merchantRequestKey();
    retryText = body;
    setState(() {sending = true; error = null;});
    try {
      await widget.service.merchantSend(widget.account.id, body, retryKey!, companyId: widget.company);
      if (mounted) {composer.clear(); retryKey = null; retryText = null;}
    } catch (e) {
      if (mounted) setState(() => error = 'لم يتأكد الإرسال. أعد المحاولة بنفس النص بعد التحديث.');
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  @override
  void dispose() {timer?.cancel(); composer.dispose(); WidgetsBinding.instance.removeObserver(this); super.dispose();}
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.account.name), actions: [
      if (!widget.familyMode && widget.company == null &&
          widget.service is RemoteCatalogService && !catalogOpen && !statementOpen && !documentsOpen && !vouchersOpen)
        IconButton(tooltip: 'كتالوج التاجر', icon: const Icon(Icons.storefront),
          onPressed: allowed && !quotesOpen && !showCard && !loading && !sending && retryKey == null
            ? () => setState(() => catalogOpen = true) : null),
      if (!widget.familyMode && widget.service is QuoteService && !quotesOpen && !catalogOpen && !statementOpen && !documentsOpen && !vouchersOpen)
        IconButton(tooltip: 'عروض الأسعار', icon: const Icon(Icons.receipt_long_outlined),
          onPressed: allowed && !showCard && !loading && !sending && retryKey == null
            ? () => setState(() => quotesOpen = true) : null),
      if (!widget.familyMode && widget.company == null &&
          widget.service is StatementService && !statementOpen && !vouchersOpen && !documentsOpen && !catalogOpen && !quotesOpen)
        IconButton(tooltip: 'كشف الحساب', icon: const Icon(Icons.account_balance_wallet_outlined),
          onPressed: allowed && !showCard && !loading && !sending && retryKey == null
            ? () => setState(() => statementOpen = true) : null),
      if (!widget.familyMode && widget.company == null &&
          widget.service is FinancialDocumentService && !vouchersOpen && !documentsOpen &&
          !statementOpen && !catalogOpen && !quotesOpen)
        IconButton(tooltip: 'الفواتير والمدفوعات', icon: const Icon(Icons.description_outlined),
          onPressed: allowed && !showCard && !loading && !sending && retryKey == null
            ? () => setState(() => documentsOpen = true) : null),
      if (!widget.familyMode && widget.service is VoucherService && !vouchersOpen &&
          !documentsOpen && !statementOpen && !catalogOpen && !quotesOpen)
        IconButton(tooltip: 'طلبات السندات', icon: const Icon(Icons.request_quote_outlined),
          onPressed: allowed && !showCard && !loading && !sending && retryKey == null
            ? () => setState(() => vouchersOpen = true) : null),
      IconButton(onPressed: vouchersOpen || documentsOpen || statementOpen || catalogOpen || quotesOpen || showCard || loading || sending ? null : () => load(), icon: const Icon(Icons.refresh), tooltip: 'تحديث')
    ]),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(8), child: Text(widget.familyMode ? 'محادثة أسرية خاصة' : 'محادثة خاصة بالحساب التجاري')),
      if (loading || sending) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if (vouchersOpen && (allowed || pickingProof) && !widget.familyMode)
        Expanded(child: Offstage(
          offstage: !allowed || !foreground || pickingProof,
          child: VoucherPanel(
            service: widget.service as VoucherService, account: widget.account.id, company: widget.company,
            pickProof: selectProof,
            close: () {setState(() => vouchersOpen = false); load();})))
      else if (documentsOpen && allowed && !widget.familyMode && widget.company == null)
        Expanded(child: FinancialDocumentsPanel(
          service: widget.service as FinancialDocumentService, account: widget.account.id,
          close: () {setState(() => documentsOpen = false); load();}))
      else if (statementOpen && allowed && !widget.familyMode && widget.company == null)
        Expanded(child: StatementPanel(
          service: widget.service as StatementService, account: widget.account.id,
          close: () {setState(() => statementOpen = false); load();}))
      else if (catalogOpen && allowed && !widget.familyMode && widget.company == null)
        Expanded(child: RemoteCatalogPanel(
          service: widget.service as RemoteCatalogService, account: widget.account.id,
          close: () {setState(() => catalogOpen = false); load();}))
      else if (quotesOpen)
        Expanded(child: QuotePanel(service: widget.service as QuoteService,
          account: widget.account.id, company: widget.company,
          refreshInterval: const Duration(seconds: 20),
          close: () {
            setState(() => quotesOpen = false);
            load();
          },
          draft: (message) {
            final value = composer.text.isEmpty ? message : '${composer.text}\n$message';
            if (value.length > 4000) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('اختصر المسودة أولاً.')));
              return;
            }
            composer.value = TextEditingValue(text: value,
              selection: TextSelection.collapsed(offset: value.length));
            setState(() => quotesOpen = false);
            load();
          }))
      else if (showCard && allowed && !widget.familyMode)
        Expanded(child: TradeCard(
          merchant: widget.company != null,
          onCancel: () => setState(() => showCard = false),
          onInsert: (line) {
            final text = composer.text.isEmpty ? line : '${composer.text}\n$line';
            if (text.length > 4000) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('اختصر الرسالة قبل إضافة البطاقة.')));
              return;
            }
            composer.value = TextEditingValue(text: text,
              selection: TextSelection.collapsed(offset: text.length));
            setState(() => showCard = false);
          },
        ))
      else
      Expanded(child: ListView.builder(reverse: true, padding: const EdgeInsets.all(12), itemCount: rows.length + 1,
        itemBuilder: (_, index) {
          if (index == rows.length) return more && rows.isNotEmpty
            ? TextButton(onPressed: loading || sending ? null : () => load(older: true), child: const Text('رسائل أقدم'))
            : const SizedBox.shrink();
          final m = rows[index];
          return Align(alignment: m.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: Container(margin: const EdgeInsets.symmetric(vertical: 4), padding: const EdgeInsets.all(12),
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
              decoration: BoxDecoration(color: m.mine ? Theme.of(context).colorScheme.primaryContainer
                : Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.author, style: Theme.of(context).textTheme.labelMedium),
                SelectableText(m.body), Text(m.date, style: Theme.of(context).textTheme.labelSmall)
              ])));
        })),
      if (retryKey != null) const Text('حُفظ مفتاح المحاولة لهذه الرسالة حتى تأكيدها.'),
      if (!vouchersOpen && !documentsOpen && !statementOpen && !showCard && !quotesOpen && !catalogOpen)
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        if (!widget.familyMode)
          IconButton(
            tooltip: widget.company == null ? 'استفسار عن صنف' : 'رد عن صنف',
            icon: const Icon(Icons.add_box_outlined),
            onPressed: allowed && !loading && !sending && retryKey == null
                ? () {
                    FocusScope.of(context).unfocus();
                    setState(() => showCard = true);
                  }
                : null,
          ),
        Expanded(child: TextField(controller: composer, enabled: allowed && !sending && retryKey == null,
          maxLength: 4000, minLines: 1, maxLines: 3,
          decoration: const InputDecoration(hintText: 'اكتب رسالة…', counterText: '', border: OutlineInputBorder()))),
        IconButton.filled(onPressed: allowed && !loading && !sending ? send : null,
          tooltip: retryKey == null ? 'إرسال' : 'إعادة المحاولة', icon: const Icon(Icons.send)),
      ])),
    ])));
}
