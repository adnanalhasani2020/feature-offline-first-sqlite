import 'work_components.dart';
import 'package:flutter/material.dart';
import 'odoo_discuss.dart';

class TeamPage extends StatefulWidget {
  final OdooDiscuss api;
  final int? company;
  final String? name;
  const TeamPage(this.api, this.company, this.name, {super.key});
  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  String filter = 'all';
  bool busy = false;
  List<Map> rows = [];
  bool get manager => widget.company != null;
  String? error;
  static const labels = {
    'pending':'بانتظار القبول', 'active':'سارية', 'done':'مكتملة',
    'declined':'مرفوضة', 'left':'انسحب الموظف', 'revoked':'مسحوبة', 'expired':'منتهية',
  };

  @override
  void initState() {
    super.initState();
    run();
  }

  Future<void> run([String action='list', Map<String,dynamic> data=const {}]) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      final result = await widget.api.team({
        if (manager) 'company': widget.company, 'action': action, ...data,
      });
      if (!mounted) return;
      setState(() => rows = result);
      if (action == 'invite') {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أُرسلت الدعوة داخل متجري')));
      }
    } catch (e) {
      if (mounted) setState(() {
        rows = [];
        error = e is ChatFailure ? e.message : 'تعذر تأكيد العملية، حدّث القائمة';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> invite() async {
    final data = await showDialog<Map<String,dynamic>>(context: context,
      builder: (_) => const _InviteDialog());
    if (data != null && mounted) await run('invite', data);
  }

  Widget action(Map row, String key, String label) => TextButton(
    onPressed: busy ? null : () async {
      final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: Text(label), content: Text('${row["name"]}\n${row["task"]}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('تأكيد')),
        ],
      ));
      if (mounted && ok == true) await run(key, {'assignment':row['id']});
    }, child: Text(label));

  Widget card(Map row) {
    final status = row['state'];
    final end = DateTime.parse('${row["deadline"]}Z').toLocal();
    final local = MaterialLocalizations.of(context);
    final pending = status == 'pending';
    final active = status == 'active';
    return Card(key: ValueKey(row['id']), margin: const EdgeInsets.only(bottom: 10),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        WorkBadge(labels[status] ?? 'غير متاحة',
          ink: pending ? const Color(0xff804604) : workInk,
          background: pending ? const Color(0xffffedcc) :
            active ? workMint : const Color(0xffedf1f2)),
        const SizedBox(height: 10),
        Text(row['name'], style: const TextStyle(fontWeight: FontWeight.bold, color: workInk, fontSize: 17)),
        const SizedBox(height: 6),
        Text(row['task']),
        WorkLine(Icons.lock_outline, row['can_finish'] == true ? 'عرض وتأكيد الإنجاز' : 'عرض فقط'),
        WorkLine(Icons.schedule, 'المهلة حتى ${local.formatMediumDate(end)} • ${local.formatTimeOfDay(TimeOfDay.fromDateTime(end))}'),
        if (pending || active) const Divider(height: 24),
        Wrap(spacing: 10, children: [
          if (manager && (active || pending)) action(row,'revoke','سحب التكليف'),
          if (!manager && pending) ...[
            action(row,'accept','قبول'), action(row,'decline','رفض'),
          ],
          if (!manager && active) ...[
            if (row['can_finish'] == true) action(row,'finish','تم الإنجاز'),
            action(row,'leave','انسحاب'),
          ],
        ]),
      ],
    )));
  }

  @override
  Widget build(BuildContext context) {
    final current = rows.where((r) => r['state'] == 'active' || r['state'] == 'pending').length;
    final shown = rows.where((r) => filter == 'all' || r['state'] == filter ||
      (filter == 'history' && !const ['pending','active'].contains(r['state']))).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.name ?? 'دعواتي ومهامي'), actions: [
        IconButton(onPressed: busy ? null : () => run(), tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
      ]),
      body: RefreshIndicator(onRefresh: () => run(), child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14), children: [
        if (error == null && (!busy || rows.isNotEmpty))
          WorkSummary(manager ? 'التكليفات الخارجية المفتوحة' : 'دعوات ومهام مفتوحة',
            '$current', Icons.groups_outlined),
        if (manager) FilledButton.icon(onPressed: busy ? null : invite,
          icon: const Icon(Icons.person_add_alt), label: const Text('دعوة شخص من خارج الفريق')),
        if (busy) const LinearProgressIndicator(),
        if (error != null) WorkNotice(error!, retry: () => run()),
        if (rows.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 10),
          child: Wrap(spacing: 6, children: [
            for (final entry in const {'all':'الكل','pending':'معلّقة','active':'سارية','history':'السجل'}.entries)
              ChoiceChip(label: Text(entry.value), selected: filter == entry.key,
                selectedColor: workMint, showCheckmark: false,
                onSelected: (_) => setState(() => filter = entry.key)),
          ])),
        if (!busy && error == null && shown.isEmpty)
          WorkNotice(rows.isEmpty ? 'لا توجد تكليفات' : 'لا توجد تكليفات في هذا القسم'),
        ...shown.map(card),
      ])),
    );
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();
  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final form = GlobalKey<FormState>();
  String number = '', task = '';
  int hours = 24;
  bool finish = false;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تكليف مؤقت'),
    scrollable: true,
    content: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextFormField(initialValue: '+967', textDirection: TextDirection.ltr,
        keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم المدعو الموثّق'),
        onChanged: (s) => number = s.trim(),
        validator: (s) => RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(number) ? null : 'أدخل الرقم الدولي'),
      TextFormField(maxLength: 160, decoration: const InputDecoration(labelText: 'المهمة'),
        onChanged: (s) => task = s.trim(), validator: (_) => task.isEmpty ? 'اكتب المهمة' : null),
      DropdownButton<int>(value: hours, isExpanded: true, items: const [
        DropdownMenuItem(value: 1, child: Text('ساعة')),
        DropdownMenuItem(value: 24, child: Text('يوم')),
        DropdownMenuItem(value: 168, child: Text('أسبوع')),
        DropdownMenuItem(value: 720, child: Text('٣٠ يومًا')),
      ], onChanged: (v) => setState(() => hours = v!)),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('السماح بتأكيد الإنجاز'),
        value: finish, onChanged: (v) => setState(() => finish = v)),
      const Text('تبدأ المهلة عند الإرسال. تظهر المهمة للمستلم قبل القبول. لا تمنح الدعوة صلاحيات مالية.'),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: () {
        if (form.currentState!.validate()) Navigator.pop(context, <String,dynamic>{
          'number':number, 'task':task, 'hours':hours, 'can_finish':finish,
        });
      }, child: const Text('إرسال')),
    ],
  );
}
