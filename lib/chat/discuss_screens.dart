import 'dart:async';
import 'package:flutter/material.dart';
import 'odoo_discuss.dart';

class DiscussLogin extends StatefulWidget {
  const DiscussLogin({super.key});
  @override
  State<DiscussLogin> createState() => _DiscussLoginState();
}
class _DiscussLoginState extends State<DiscussLogin> {
  final server = TextEditingController(), db = TextEditingController(),
      login = TextEditingController(), password = TextEditingController();
  bool busy = false;
  String? error;
  OdooDiscuss? pending;
  Future<void> connect() async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    OdooDiscuss? service;
    try {
      service = OdooDiscuss(server.text);
      pending = service;
      await service.login(db.text.trim(), login.text.trim(), password.text);
      if (!mounted) {service.close(); return;}
      password.clear();
      pending = null;
      final active = service;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => Inbox(service: active)));
    } catch (e) {
      service?.close();
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تسجيل الدخول.');
    } finally {
      pending = null;
      if (mounted) setState(() {busy = false; password.clear();});
    }
  }
  @override
  void dispose() {
    pending?.close();
    for (final c in [server, db, login, password]) {c.dispose();}
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('متجري | المحادثات')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(24), children: [
      Icon(Icons.forum_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
      const Text('اتصل بحسابك في أودو', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const Text('تستخدم المحادثات جلسة أودو وصلاحياتك. لا نخزن كلمة المرور.'),
      TextField(controller: server, enabled: !busy, keyboardType: TextInputType.url,
        decoration: const InputDecoration(labelText: 'عنوان الخادم HTTPS')),
      TextField(controller: db, enabled: !busy, decoration: const InputDecoration(labelText: 'قاعدة البيانات')),
      TextField(controller: login, enabled: !busy, decoration: const InputDecoration(labelText: 'رقم الجوال أو اسم الدخول')),
      TextField(controller: password, enabled: !busy, obscureText: true,
        decoration: const InputDecoration(labelText: 'كلمة المرور'), onSubmitted: (_) => connect()),
      const SizedBox(height: 20),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      FilledButton(onPressed: busy ? null : connect, child: Text(busy ? 'جارٍ الاتصال…' : 'دخول')),
    ])),
  );
}

class Inbox extends StatefulWidget {
  final DiscussService service;
  const Inbox({super.key, required this.service});
  @override
  State<Inbox> createState() => _InboxState();
}
class _InboxState extends State<Inbox> {
  List<Conversation> rows = [];
  String search = '', filter = 'all';
  String? error;
  bool busy = false, more = true, leaving = false;
  int offset = 0;
  @override
  void initState() {super.initState(); refresh();}
  Future<void> refresh({bool append = false}) async {
    if (busy || leaving) return;
    setState(() {busy = true; error = null;});
    try {
      final data = await widget.service.conversations(offset: append ? offset : 0);
      if (!mounted) return;
      setState(() {
        rows = append ? {...{for (final r in rows) r.id: r}, ...{for (final r in data) r.id: r}}.values.toList() : data;
        offset = (append ? offset : 0) + data.length;
        more = data.length == 50;
      });
    } catch (e) {
      if (mounted) setState(() {error = e is ChatFailure ? e.message : 'تعذر تحميل المحادثات.'; rows = []; more = false;});
    } finally {if (mounted) setState(() => busy = false);}
  }
  Future<void> logout() async {
    if (leaving) return;
    setState(() => leaving = true);
    try {await widget.service.logout();} catch (_) {widget.service.close();}
    if (mounted) Navigator.of(context).pop();
  }
  @override
  void dispose() {widget.service.close(); super.dispose();}
  @override
  Widget build(BuildContext context) {
    final visible = rows.where((r) => r.name.toLowerCase().contains(search.toLowerCase()) &&
      (filter == 'all' || (filter == 'unread' ? r.unread > 0 : r.type == filter))).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('المحادثات'), actions: [
        IconButton(onPressed: busy ? null : () => refresh(), tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: leaving ? null : logout, tooltip: 'خروج', icon: const Icon(Icons.logout))
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: leaving || busy ? null : () async {
          final created = await Navigator.of(context).push<Conversation>(MaterialPageRoute(
            builder: (_) => NewConversation(service: widget.service)));
          if (!mounted) return;
          await refresh();
          if (!mounted || created == null) return;
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ChatThread(service: widget.service, conversation: created)));
          if (mounted) refresh();
        },
        icon: const Icon(Icons.add_comment_outlined), label: const Text('محادثة جديدة')),
      body: SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: TextField(
          onChanged: (s) => setState(() => search = s),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث في المحادثات المحملة', border: OutlineInputBorder()))),
        SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final entry in const {'all':'الكل','unread':'غير مقروء','chat':'فردية','group':'مجموعات','channel':'قنوات'}.entries)
              Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(
                label: Text(entry.value), selected: filter == entry.key, onSelected: (_) => setState(() => filter = entry.key)))
          ])),
        if (busy) const LinearProgressIndicator(),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        Expanded(child: RefreshIndicator(onRefresh: () => refresh(), child: ListView(
          physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 80), children: [
            if (visible.isEmpty && !busy && error == null)
              const Padding(padding: EdgeInsets.all(24), child: Text('لا توجد محادثات مطابقة.')),
            for (final row in visible) ListTile(
              leading: CircleAvatar(child: Icon(row.type == 'chat' ? Icons.person : Icons.groups)),
              title: Text(row.name),
              subtitle: Text(row.type == 'chat' ? 'محادثة فردية' : row.type == 'group' ? 'مجموعة' : 'قناة'),
              trailing: row.unread > 0 ? Badge(label: Text(row.unread.toString())) : null,
              onTap: leaving ? null : () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatThread(service: widget.service, conversation: row)));
                if (mounted) refresh();
              }),
            if (more && rows.isNotEmpty) TextButton(onPressed: busy ? null : () => refresh(append: true), child: const Text('تحميل المزيد')),
          ]))),
        const Padding(padding: EdgeInsets.all(10), child: Text('الذكاء الاصطناعي وواتساب: الربط في مرحلة لاحقة.', textAlign: TextAlign.center)),
      ])));
  }
}

class ChatThread extends StatefulWidget {
  final DiscussService service;
  final Conversation conversation;
  const ChatThread({super.key, required this.service, required this.conversation});
  @override
  State<ChatThread> createState() => _ChatThreadState();
}
class _ChatThreadState extends State<ChatThread> with WidgetsBindingObserver {
  final composer = TextEditingController();
  List<ChatMessage> rows = [];
  bool loading = false, sending = false, more = true, active = true;
  String? error;
  Timer? timer;
  int get channel => widget.conversation.id;
  @override
  void initState() {
    super.initState(); WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (active && !sending && ModalRoute.of(context)?.isCurrent == true && rows.length <= 50) load();
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active && mounted) load();
  }
  Future<void> load({bool older = false}) async {
    if (loading || sending) return;
    setState(() {loading = true; error = null;});
    try {
      final data = await widget.service.messages(channel, before: older && rows.isNotEmpty ? rows.last.id : null);
      if (!mounted) return;
      setState(() {
        rows = older ? [...rows, ...data.where((m) => !rows.any((r) => r.id == m.id))] : data;
        more = data.length == 50;
      });
      if (!older && data.isNotEmpty && active && ModalRoute.of(context)?.isCurrent == true) {
        try {await widget.service.markRead(channel, data.first.id);} catch (_) {}
      }
    } catch (e) {
      if (mounted) setState(() {rows = []; more = false; error = e is ChatFailure ? e.message : 'تعذر تحميل الرسائل.';});
    } finally {if (mounted) setState(() => loading = false);}
  }
  Future<void> send() async {
    if (sending || loading || composer.text.trim().isEmpty) return;
    final draft = composer.text;
    setState(() {sending = true; error = null;});
    try {
      await widget.service.send(channel, draft);
      if (mounted && composer.text == draft) composer.clear();
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تأكيد الإرسال. حدّث المحادثة قبل إعادة المحاولة.');
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  @override
  void dispose() {timer?.cancel(); WidgetsBinding.instance.removeObserver(this); composer.dispose(); super.dispose();}
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.conversation.name), actions: [
      IconButton(onPressed: loading || sending ? null : () => load(), tooltip: 'تحديث', icon: const Icon(Icons.refresh))
    ]),
    body: SafeArea(child: Column(children: [
      if (loading) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.all(8), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Expanded(child: ListView.builder(reverse: true, padding: const EdgeInsets.all(12),
        itemCount: rows.length + 1, itemBuilder: (context, index) {
          if (index == rows.length) return more && rows.isNotEmpty
            ? TextButton(onPressed: loading ? null : () => load(older: true), child: const Text('رسائل أقدم'))
            : const SizedBox.shrink();
          final m = rows[index];
          return Align(alignment: m.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: Container(margin: const EdgeInsets.symmetric(vertical: 4),
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
              padding: const EdgeInsets.all(12), decoration: BoxDecoration(
                color: m.mine ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(m.author.isEmpty ? 'رسالة' : m.author, style: Theme.of(context).textTheme.labelMedium),
                SelectableText(m.body),
                if (m.attachments > 0) Text('مرفقات: ' + m.attachments.toString() + ' (العرض لاحقاً)'),
                Text(m.date, style: Theme.of(context).textTheme.labelSmall),
              ])));
        })),
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        Expanded(child: TextField(controller: composer, minLines: 1, maxLines: 4,
          maxLength: 10000, decoration: const InputDecoration(hintText: 'اكتب رسالة…', counterText: '', border: OutlineInputBorder()))),
        IconButton.filled(onPressed: sending || loading ? null : send, tooltip: 'إرسال', icon: const Icon(Icons.send)),
      ])),
    ])));
}

class NewConversation extends StatefulWidget {
  final DiscussService service;
  const NewConversation({super.key, required this.service});
  @override
  State<NewConversation> createState() => _NewConversationState();
}
class _NewConversationState extends State<NewConversation> {
  final query = TextEditingController(), name = TextEditingController();
  final selected = <int, ChatContact>{};
  List<ChatContact> contacts = [];
  bool group = false, searching = false, creating = false, uncertain = false;
  String? error;
  int generation = 0;
  Future<void> search() async {
    final token = ++generation;
    setState(() {searching = true; error = null; contacts = [];});
    try {
      final result = await widget.service.findContacts(query.text);
      if (mounted && generation == token) setState(() => contacts = result);
    } catch (e) {
      if (mounted && generation == token) setState(() => error = e is ChatFailure ? e.message : 'تعذر البحث.');
    } finally {
      if (mounted && generation == token) setState(() => searching = false);
    }
  }
  Future<void> create() async {
    if (creating || uncertain || selected.isEmpty || (group && name.text.trim().isEmpty)) return;
    setState(() {creating = true; error = null;});
    try {
      final result = await widget.service.createConversation(
        selected.values.toList(), groupName: group ? name.text : null);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) setState(() {
        error = (e is ChatFailure ? e.message : 'تعذر تأكيد الإنشاء.') + ' ارجع إلى القائمة وتحقق قبل إعادة المحاولة.';
        uncertain = true;
      });
    } finally {if (mounted) setState(() => creating = false);}
  }
  @override
  void dispose() {query.dispose(); name.dispose(); super.dispose();}
  @override
  Widget build(BuildContext context) => PopScope(canPop: !creating, child: Scaffold(
    appBar: AppBar(title: const Text('محادثة جديدة')),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: Column(children: [
        SegmentedButton<bool>(segments: const [
          ButtonSegment(value: false, label: Text('فردية'), icon: Icon(Icons.person)),
          ButtonSegment(value: true, label: Text('مجموعة'), icon: Icon(Icons.group)),
        ], selected: {group}, onSelectionChanged: creating || uncertain ? null : (values) {
          setState(() {group = values.single; selected.clear();});
        }),
        const SizedBox(height: 8),
        const Text('المرحلة الحالية: زملاء المؤسسة الداخلية فقط.'),
        if (group) TextField(controller: name, enabled: !creating && !uncertain,
          maxLength: 100, onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        Row(children: [
          Expanded(child: TextField(controller: query, enabled: !creating && !uncertain,
            maxLength: 80, decoration: const InputDecoration(labelText: 'اسم الزميل', counterText: ''),
            onSubmitted: (_) {if (!creating && !uncertain) search();})),
          IconButton(onPressed: creating || uncertain ? null : search, icon: const Icon(Icons.search), tooltip: 'بحث')
        ]),
        if (selected.isNotEmpty) Wrap(spacing: 4, children: [
          for (final c in selected.values) InputChip(label: Text(c.name),
            onDeleted: creating || uncertain ? null : () => setState(() => selected.remove(c.userId)))
        ]),
        if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ])),
      if (searching || creating) const LinearProgressIndicator(),
      Expanded(child: ListView(children: [
        for (final c in contacts) CheckboxListTile(title: Text(c.name),
          value: selected.containsKey(c.userId),
          onChanged: creating || uncertain ? null : (checked) => setState(() {
            if (checked == true) {
              if (!group) selected.clear();
              if (selected.length < 20) selected[c.userId] = c;
            } else {selected.remove(c.userId);}
          })),
      ])),
      Padding(padding: const EdgeInsets.all(12), child: FilledButton(
        onPressed: creating || uncertain || selected.isEmpty || (group && name.text.trim().isEmpty) ? null : create,
        child: Text(group ? 'إنشاء المجموعة' : 'فتح المحادثة'))),
    ]))));
}
