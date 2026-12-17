import 'package:flutter/material.dart';
import 'odoo_discuss.dart';
import 'dynamic_chat_card.dart';

class AssistantTurn {
  final String? question;
  final AssistantReply? reply;
  const AssistantTurn.question(String value) : question = value, reply = null;
  const AssistantTurn.reply(AssistantReply value) : reply = value, question = null;
}

class AssistantChatPage extends StatefulWidget {
  final AssistantService service;
  const AssistantChatPage({super.key, required this.service});
  @override
  State<AssistantChatPage> createState() => _AssistantChatPageState();
}
class _AssistantChatPageState extends State<AssistantChatPage> with WidgetsBindingObserver {
  final composer = TextEditingController();
  List<AssistantTurn> turns = [];
  bool busy = false, active = true;
  int generation = 0;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (!active && mounted) clear();
  }
  void clear() {
    generation++;
    composer.clear();
    setState(() {turns = []; busy = false; error = null;});
  }
  Future<void> submit(String question, {AssistantChoice? choice, String? merchant}) async {
    final value = question.trim();
    if (!active || busy || value.isEmpty || value.length > 500) return;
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
        setState(() => turns = [...turns, AssistantTurn.reply(result)]);
      }
    } catch (e) {
      if (mounted && generation == token) setState(() => error = e is ChatFailure
        ? e.message : 'تعذر الاتصال بالمساعد. لا يمكن اعتبار الرصيد صفراً.');
    } finally {
      if (mounted && generation == token) setState(() => busy = false);
    }
  }
  Future<void> openCatalog() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssistantCatalogPage(service: widget.service)));
  }
  @override
  void dispose() {
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    composer.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مساعد متجري'), actions: [
      IconButton(onPressed: busy ? null : openCatalog, tooltip: 'البحث عن الأصناف', icon: const Icon(Icons.storefront)),
      IconButton(onPressed: clear, tooltip: 'مسح المحادثة', icon: const Icon(Icons.delete_outline))
    ]),
    body: SafeArea(child: Column(children: [
      const Padding(padding: EdgeInsets.all(12), child: Text('مساعد الاستعلام المحلي — قراءة فقط. لا ينشئ فواتير أو سندات ولا يرسل بياناتك إلى نموذج خارجي.')),
      Expanded(child: ListView.builder(reverse: true, padding: const EdgeInsets.all(12),
        itemCount: turns.length + 1, itemBuilder: (context, index) {
          if (index == turns.length) return const Card(child: Padding(padding: EdgeInsets.all(12),
            child: Text('مرحباً! اسألني عن رصيدك عند تاجر محدد. مثال: كم علي عند بقالة النور؟')));
          final turn = turns[turns.length - index - 1];
          if (turn.question != null) return Align(alignment: AlignmentDirectional.centerEnd,
            child: Card(color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(padding: const EdgeInsets.all(12), child: Text(turn.question!))));
          final reply = turn.reply!;
          return AssistantCard(reply: reply, onChoose: busy || index != 0 ? null : (choice) =>
            submit('اخترت ' + choice.merchant + ' — حساب ' + choice.id.toString(),
              choice: choice, merchant: reply.merchant));
        })),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.all(8), child: Text(error!,
        style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        Expanded(child: TextField(controller: composer, enabled: !busy, maxLength: 500,
          minLines: 1, maxLines: 3, onSubmitted: submit,
          decoration: const InputDecoration(hintText: 'اسأل عن رصيدك…', counterText: '', border: OutlineInputBorder()))),
        IconButton.filled(onPressed: busy ? null : () => submit(composer.text),
          tooltip: 'إرسال السؤال', icon: const Icon(Icons.send))
      ])),
    ])));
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
          DynamicChatCard(document: {
            'version': 1,
            'root': {'type': 'column', 'children': [
              {'type': 'text', 'text': reply.merchant!},
              {'type': 'metric',
                'label': amount > 0 ? 'المبلغ المستحق عليك' : amount < 0 ? 'رصيد لصالحك' : 'صافي الرصيد صفر',
                'value': '${amount.abs()} ${reply.currency!}'},
              {'type': 'text', 'text': 'تاريخ الرصيد: ${reply.date!}'},
              {'type': 'text', 'text': 'رقم الحساب: ${reply.accountId}'},
              {'type': 'text', 'text': 'رصيد محاسبي من أودو؛ ليس حد ائتمان أو إذناً بالشراء.'},
            ]},
          }),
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
