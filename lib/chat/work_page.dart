import 'package:flutter/material.dart';
import 'odoo_discuss.dart';

class WorkPage extends StatefulWidget {
  final OdooDiscuss api;
  final int company;
  final String name;
  const WorkPage(this.api, this.company, this.name, {super.key});
  @override
  State<WorkPage> createState() => _WorkPageState();
}

class _WorkPageState extends State<WorkPage> {
  Map data = {};
  List<Map> rows = [];
  bool team = false, busy = false, manager = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false, Map<String,dynamic> change = const {}}) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      final result = await widget.api.projectWork({
        'company': widget.company, 'team': team,
        if (more) 'before': rows.last['id'], ...change,
      });
      if (!mounted) return;
      final page = (result['rows'] as List? ?? []).cast<Map>();
      setState(() {
        data = result;
        manager = result['manager'] == true;
        rows = [if (more) ...rows, ...page];
      });
      if (change.isNotEmpty && result['unavailable'] == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:
          Text(team ? 'أُسندت المهمة في أودو' : 'اكتملت المهمة في أودو')));
      }
    } catch (e) {
      if (mounted) setState(() {
        rows = [];
        data = {};
        error = e is ChatFailure ? e.message : 'تعذر تأكيد النتيجة، حدّث المهام';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> assign() async {
    int? employee, project;
    String title = '';
    final form = GlobalKey<FormState>();
    Widget picker(String label, List items, ValueChanged<int?> select) =>
      DropdownButtonFormField<int>(
        isExpanded: true, decoration: InputDecoration(labelText: label),
        items: [for (final item in items) DropdownMenuItem<int>(
          value: item['id'], child: Text(item['name'], overflow: TextOverflow.ellipsis))],
        validator: (value) => value == null ? 'مطلوب' : null, onChanged: select,
      );
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      scrollable: true, title: Text(widget.name),
      content: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        picker('المشروع', data['projects'], (v) => project = v),
        picker('الموظف', data['employees'], (v) => employee = v),
        TextFormField(maxLength: 160, decoration: const InputDecoration(labelText: 'عنوان المهمة'),
          onChanged: (v) => title = v.trim(), validator: (_) => title.isEmpty ? 'اكتب المهمة' : null),
        const Text('تُحفظ المهمة في المشروع وتخضع لصلاحياته.'),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('رجوع')),
        FilledButton(onPressed: () {
          if (form.currentState!.validate()) Navigator.pop(ctx, true);
        }, child: const Text('إسناد')),
      ],
    ));
    if (mounted && ok == true) await load(change: {
      'action':'assign', 'employee':employee, 'project':project, 'title':title,
    });
  }

  Future<void> finish(Map row) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد إنجاز المهمة؟'), content: Text(row['title']),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('رجوع')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إتمام')),
      ],
    ));
    if (mounted && ok == true) await load(change: {'action':'finish','task':row['id']});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.name), actions: [
      IconButton(onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh)),
    ]),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      if (manager || team) SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('مهامي')),
          ButtonSegment(value: true, label: Text('مهام الفريق')),
        ], selected: {team}, onSelectionChanged: busy ? null : (selection) {
          setState(() { team = selection.single; data = {}; rows = []; });
          load();
        },
      ),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      if (data['unavailable'] != null) Text(data['unavailable']),
      if (data['notice'] != null) Text(data['notice']),
      if (team && data['employees'] != null)
        if (data['employees'].isEmpty || data['projects'].isEmpty)
          const Text('لإسناد مهمة، يلزم مشروع وموظف مرتبط بحساب في هذا المتجر.')
        else
          FilledButton.icon(onPressed: busy ? null : assign,
            icon: const Icon(Icons.add_task), label: const Text('إسناد مهمة')),
      if (!busy && rows.isEmpty && data['rows'] != null) const Text('لا توجد مهام مفتوحة'),
      for (final row in rows) Card(child: ListTile(
        title: Text(row['title']), subtitle: Text('${row["project"]}\n${row["people"]}'),
        trailing: row['finish'] == true ? IconButton(tooltip: 'إتمام المهمة',
          onPressed: busy ? null : () => finish(row), icon: const Icon(Icons.check_circle_outline)) : null,
      )),
      if (data['more'] == true) TextButton(onPressed: busy ? null : () => load(more: true),
        child: const Text('عرض المزيد')),
    ]),
  );
}
