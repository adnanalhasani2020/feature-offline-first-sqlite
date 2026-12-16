import 'package:flutter/material.dart';
import 'odoo_discuss.dart';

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
          const Divider(),
          Text(reply.merchant!, style: Theme.of(context).textTheme.titleMedium),
          Text(amount > 0 ? 'المبلغ المستحق عليك' : amount < 0 ? 'رصيد لصالحك' : 'صافي الرصيد صفر'),
          Text(amount.abs().toString() + ' ' + reply.currency!, style: Theme.of(context).textTheme.headlineSmall),
          Text('تاريخ الرصيد: ' + reply.date!),
          Text('رقم الحساب: ' + reply.accountId.toString()),
          const Text('رصيد محاسبي من أودو؛ ليس حد ائتمان أو إذناً بالشراء.'),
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
