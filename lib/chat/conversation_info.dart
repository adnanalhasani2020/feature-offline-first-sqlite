import 'package:flutter/material.dart';
import 'odoo_discuss.dart';

String presenceLabel(String value) {
  switch (value) {
    case 'online': return 'متصل';
    case 'away': return 'بعيد';
    case 'offline': return 'غير متصل';
    case 'busy': case 'dnd': return 'مشغول';
    default: return 'الحضور غير متاح';
  }
}

class ConversationInfo extends StatefulWidget {
  final DiscussService service;
  final Conversation conversation;
  const ConversationInfo({super.key, required this.service, required this.conversation});
  @override
  State<ConversationInfo> createState() => _ConversationInfoState();
}
class _ConversationInfoState extends State<ConversationInfo> {
  List<GroupMember> members = [];
  bool busy = false, more = true;
  String? error, changedName;
  int get channel => widget.conversation.id;
  String get name => changedName ?? widget.conversation.name;
  GroupMember? get self {
    for (final m in members) {
      if (m.partnerId > 0 && m.partnerId == widget.service.currentPartner) return m;
    }
    return null;
  }
  bool get owner => self?.role == 'owner' && widget.conversation.type == 'group';
  bool get manager => owner || (self?.role == 'admin' && widget.conversation.type == 'group');
  @override
  void initState() {super.initState(); load();}
  Future<void> load({bool append = false}) async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      final result = await widget.service.groupMembers(channel, known: append ? members.map((m) => m.id).toList() : []);
      if (mounted) setState(() {
        members = append ? [...members, ...result.where((m) => !members.any((old) => old.id == m.id))] : result;
        more = result.length == 100;
      });
    } catch (e) {
      if (mounted) setState(() {members = []; more = false; error = e is ChatFailure ? e.message : 'تعذر قراءة الأعضاء.';});
    } finally {if (mounted) setState(() => busy = false);}
  }
  Future<void> perform(Future<void> Function() operation) async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {await operation();}
    catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'لم يتأكد تنفيذ العملية. حدّث البيانات.');
      return;
    } finally {if (mounted) setState(() => busy = false);}
    if (mounted) await load();
  }
  Future<bool> confirm(String text) async => await showDialog<bool>(context: context,
    builder: (context) => AlertDialog(title: Text(text), actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد'))
    ])) == true;
  Future<void> rename() async {
    final controller = TextEditingController(text: name);
    final value = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('اسم المجموعة'),
      content: TextField(controller: controller, maxLength: 100),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('حفظ')),
      ]));
    // Dispose after the dialog route has finished using the field.
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (!mounted || value == null || value.isEmpty) return;
    await perform(() async {
      await widget.service.renameGroup(channel, value);
      if (mounted) setState(() => changedName = value);
    });
  }
  Future<void> add() async {
    final contact = await Navigator.of(context).push<ChatContact>(MaterialPageRoute(
      builder: (_) => GroupContactPicker(service: widget.service,
        excluded: members.map((m) => m.partnerId).toSet())));
    if (!mounted || contact == null) return;
    if (await confirm('إضافة ' + contact.name + ' إلى المجموعة؟') && mounted) {
      await perform(() => widget.service.addGroupMember(channel, contact));
    }
  }
  Future<void> action(GroupMember member, String action) async {
    if (action == 'remove') {
      if (await confirm('إزالة ' + member.name + ' من المجموعة؟') && mounted) {
        await perform(() => widget.service.removeGroupMember(channel, member.id));
      }
    } else if (action == 'role') {
      final admin = member.role != 'admin';
      if (await confirm(admin ? 'تعيين ' + member.name + ' مشرفاً؟' : 'إلغاء إشراف ' + member.name + '؟') && mounted) {
        await perform(() => widget.service.changeGroupRole(channel, member.id, admin));
      }
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('معلومات المحادثة'), actions: [
      IconButton(onPressed: busy ? null : () => load(), tooltip: 'تحديث الأعضاء', icon: const Icon(Icons.refresh)),
    ]),
    body: SafeArea(child: Column(children: [
      const SizedBox(height: 12),
      const CircleAvatar(radius: 28, child: Icon(Icons.groups)),
      ListTile(title: Text(name), subtitle: Text('الأعضاء المعروضون: ' + members.length.toString()),
        trailing: manager ? IconButton(onPressed: busy ? null : rename,
          tooltip: 'تغيير اسم المجموعة', icon: const Icon(Icons.edit)) : null),
      if (manager) FilledButton.icon(onPressed: busy ? null : add,
        icon: const Icon(Icons.person_add), label: const Text('إضافة عضو')),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.all(8), child: Text(error!,
        style: TextStyle(color: Theme.of(context).colorScheme.error))),
      const Padding(padding: EdgeInsets.all(8), child: Text('حالة الحضور من آخر تحديث في أودو.')),
      Expanded(child: ListView(children: [
        for (final m in members) ListTile(
          leading: Icon(Icons.person_outline, color: m.presence == 'online' ? Colors.green : null),
          title: Text(m.name + (m.partnerId == widget.service.currentPartner ? ' (أنت)' : '')),
          subtitle: Text((m.role == 'owner' ? 'مالك' : m.role == 'admin' ? 'مشرف' : 'عضو') + ' · ' + presenceLabel(m.presence)),
          trailing: manager && m.partnerId > 0 && m.id != self?.id && m.role != 'owner' &&
            (owner || m.role != 'admin') ? PopupMenuButton<String>(
              enabled: !busy, tooltip: 'إدارة العضو', onSelected: (value) => action(m, value),
              itemBuilder: (_) => [
                if (owner) PopupMenuItem(value: 'role', child: Text(m.role == 'admin' ? 'إلغاء الإشراف' : 'تعيين مشرف')),
                const PopupMenuItem(value: 'remove', child: Text('إزالة العضو'))
              ]) : null),
        if (more && members.isNotEmpty) TextButton(onPressed: busy ? null : () => load(append: true), child: const Text('تحميل أعضاء آخرين')),
      ])),
    ])));
}

class GroupContactPicker extends StatefulWidget {
  final DiscussService service;
  final Set<int> excluded;
  const GroupContactPicker({super.key, required this.service, required this.excluded});
  @override
  State<GroupContactPicker> createState() => _GroupContactPickerState();
}
class _GroupContactPickerState extends State<GroupContactPicker> {
  final query = TextEditingController();
  List<ChatContact> rows = [];
  bool busy = false;
  String? error;
  Future<void> search() async {
    if (busy) return;
    setState(() {busy = true; error = null; rows = [];});
    try {
      final found = await widget.service.findContacts(query.text);
      if (mounted) setState(() => rows = found.where((m) => !widget.excluded.contains(m.partnerId)).toList());
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر البحث.');
    } finally {if (mounted) setState(() => busy = false);}
  }
  @override
  void dispose() {query.dispose(); super.dispose();}
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('اختيار عضو')),
    body: SafeArea(child: Column(children: [
      Row(children: [
        Expanded(child: TextField(controller: query, enabled: !busy,
          decoration: const InputDecoration(labelText: 'اسم الزميل'),
          onSubmitted: (_) => search())),
        IconButton(onPressed: busy ? null : search, icon: const Icon(Icons.search), tooltip: 'بحث')
      ]),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      Expanded(child: ListView(children: [
        for (final contact in rows) ListTile(title: Text(contact.name),
          onTap: () => Navigator.of(context).pop(contact)),
      ])),
    ])));
}
