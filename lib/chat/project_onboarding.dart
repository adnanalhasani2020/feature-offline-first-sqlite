part of 'discuss_screens.dart';

const _projectActivities = <String, String>{
  'grocery': 'بقالة وغذاء',
  'retail': 'تجزئة',
  'wholesale': 'جملة',
  'restaurant': 'مطعم',
  'services': 'خدمات',
  'other': 'أخرى',
};
const _projectStates = <String, String>{
  'pending': 'قيد التجهيز',
  'linked': 'تم الربط',
  'cancelled': 'ملغى',
  'rejected': 'لم يعتمد',
};

class _PersonalProject {
  const _PersonalProject(this.id, this.name, this.activity, this.status, this.company, this.canManageAccounts, this.owner);
  final int id;
  final String name, activity, status, owner;
  final int? company;
  final bool canManageAccounts;

  factory _PersonalProject.parse(dynamic raw) {
    if (raw is! Map || raw['id'] is! int || raw['id'] <= 0 || raw['name'] is! String ||
        !_projectActivities.containsKey(raw['activity']) || !_projectStates.containsKey(raw['state']) ||
        (raw['company_id'] != null && (raw['company_id'] is! int || raw['company_id'] <= 0)) ||
        (raw['state'] == 'linked') != (raw['company_id'] != null)) {
      throw const FormatException('invalid project');
    }
    return _PersonalProject(raw['id'] as int, raw['name'] as String, raw['activity'] as String,
      raw['state'] as String, raw['company_id'] as int?, raw['can_manage_accounts'] == true,
      raw['owner'] is String ? raw['owner'] as String : '');
  }
}

({List<_PersonalProject> rows, int? next}) _parseProjectPage(dynamic raw) {
  if (raw is! Map || raw['rows'] is! List || (raw['rows'] as List).length > 50 ||
      (raw['next'] != null && (raw['next'] is! int || raw['next'] <= 0))) {
    throw const FormatException('invalid project page');
  }
  final rows = (raw['rows'] as List).map(_PersonalProject.parse).toList();
  final next = raw['next'] as int?;
  if (next != null && (rows.isEmpty || rows.last.id != next)) throw const FormatException('invalid project cursor');
  return (rows: rows, next: next);
}

String _projectError(Object error) => error is ChatFailure ? error.message : 'تعذّر تحميل المشاريع. تحقق من الاتصال وتحديث الخادم.';

Future<bool> _projectConfirm(BuildContext context, String title, String detail) async =>
  await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
    title: Text(title), content: Text(detail), actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
    ])) ?? false;

class _ProjectOnboarding extends StatefulWidget {
  const _ProjectOnboarding({super.key, required this.state, required this.api, required this.workspaces});
  final _InboxState state;
  final OdooDiscuss api;
  final List<_Workspace> workspaces;
  @override State<_ProjectOnboarding> createState() => _ProjectOnboardingState();
}

class _ProjectOnboardingState extends State<_ProjectOnboarding> {
  List<_PersonalProject> projects = [];
  int? next;
  bool busy = false, verified = false, canReview = false, loaded = false;
  String? error;
  @override void initState() { super.initState(); unawaited(load()); }

  Future<void> load({bool append = false}) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      final raw = await widget.api.mobile(MobileAction.projects, {if (append && next != null) 'before': next});
      final result = _parseProjectPage(raw);
      if (raw is! Map || raw['verified'] is! bool || raw['can_review'] is! bool) throw const FormatException();
      if (!mounted) return;
      setState(() {
        projects = [if (append) ...projects, ...result.rows.where((row) => !append || !projects.any((old) => old.id == row.id))];
        next = result.next;
        verified = raw['verified'] == true;
        canReview = raw['can_review'] == true;
        loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => error = _projectError(e));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _create() async {
    final created = await showDialog<bool>(context: context, barrierDismissible: false,
      builder: (_) => _CreateProjectDialog(api: widget.api));
    if (!mounted) return;
    // Also refresh after an ambiguous result; retrying a request token is idempotent on the server.
    await load();
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء مشروعك بالحساب الحالي.')));
    }
  }

  Future<void> _cancel(_PersonalProject project) async {
    if (!await _projectConfirm(context, 'إلغاء المشروع؟', 'لن يؤثر هذا على حسابك أو مشاريعك الأخرى.') || !mounted || busy) return;
    setState(() { busy = true; error = null; });
    String? failure;
    try {
      final raw = await widget.api.mobile(MobileAction.projectCancel, {'project': project.id});
      final result = _PersonalProject.parse(raw);
      if (result.id != project.id || result.status != 'cancelled') throw const FormatException();
    } catch (e) { failure = _projectError(e); }
    if (!mounted) return;
    setState(() => busy = false);
    await load();
    if (failure != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure)));
  }

  @override Widget build(BuildContext context) {
    final theme = Theme.of(context), cs = theme.colorScheme;
    final managed = widget.workspaces.where((w) => w.manager).map((w) => w.id).toSet();
    final rows = projects.where((p) => !(p.status == 'linked' && managed.contains(p.company))).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
        key: const ValueKey('new-personal-project'),
        onPressed: !busy && loaded && verified ? _create : null,
        icon: const Icon(Icons.add_business_outlined), label: const Text('إنشاء مشروع')),
      if (busy) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator()),
      if (error != null) Card(child: ListTile(
        title: Text(error!), leading: Icon(Icons.cloud_off_outlined, color: cs.error),
        trailing: IconButton(tooltip: 'إعادة تحميل المشاريع', onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh)))),
      if (loaded && !verified) Card(child: ListTile(
        leading: const Icon(Icons.verified_user_outlined),
        title: const Text('وثّق حسابك الحالي مرة واحدة'),
        subtitle: const Text('لا تحتاج إلى تسجيل حساب جديد لإنشاء مشروع.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () async {
          await widget.state.openShortcut(_personalScreens(widget.api).firstWhere((s) => s.id == 'identity'));
          if (mounted) await load();
        },
      )),
      if (canReview) OutlinedButton.icon(onPressed: busy ? null : () async {
        await widget.state.openShortcut(_ScreenShortcut('project-review', 'مراجعة المشاريع',
          Icons.fact_check_outlined, () => _ProjectReviewPage(api: widget.api)));
        if (mounted) { widget.state.reloadWorkspaces(); await load(); }
      }, icon: const Icon(Icons.fact_check_outlined), label: const Text('مراجعة طلبات المشاريع')),
      if (rows.isNotEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text('مشاريعي المسجلة', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
      for (final row in rows) Card(key: ValueKey('personal-project-${row.id}'), child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(backgroundColor: cs.primaryContainer, foregroundColor: cs.onPrimaryContainer,
              child: const Icon(Icons.storefront_outlined)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              Text(_projectActivities[row.activity]!, style: theme.textTheme.bodySmall),
            ])),
          ]),
          const SizedBox(height: 10),
          Align(alignment: AlignmentDirectional.centerStart, child: DecoratedBox(
            decoration: BoxDecoration(color: row.status == 'linked' ? cs.primaryContainer : cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(_projectStates[row.status]!)))),
          if (row.status == 'pending') ...[
            const Padding(padding: EdgeInsets.only(top: 8),
              child: Text('المشروع محفوظ بحسابك. تفعيل العمليات التجارية بعد تجهيز وربط المنشأة في أودو.')),
            Align(alignment: AlignmentDirectional.centerEnd, child: TextButton(onPressed: busy || !verified ? null : () => _cancel(row),
              child: const Text('إلغاء الطلب'))),
          ],
          if (row.status == 'linked') ...[
            if (row.canManageAccounts)
              OutlinedButton.icon(onPressed: () => widget.state.openShortcut(_ScreenShortcut('project-accounts-${row.id}',
                'طلبات العملاء', Icons.people_outline, () => accountRequests(widget.api, company: row.company!))),
                icon: const Icon(Icons.people_outline), label: const Text('إدارة حسابات العملاء'))
            else const Text('صلاحيات إدارة الحسابات غير متاحة حاليًا. راجع مسؤول المشروع.'),
            for (final workspace in widget.workspaces.where((w) => w.id == row.company))
              for (final item in _companyScreens(widget.api, workspace))
                _ShortcutTile(widget.state, item, plain: true),
          ],
        ]),
      )),
      if (next != null) TextButton(onPressed: busy ? null : () => load(append: true), child: const Text('تحميل مشاريع أخرى')),
    ]);
  }
}

class _CreateProjectDialog extends StatefulWidget {
  const _CreateProjectDialog({required this.api});
  final OdooDiscuss api;
  @override State<_CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<_CreateProjectDialog> {
  final name = TextEditingController();
  final keyValue = List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  String activity = 'grocery';
  bool busy = false, attempted = false;
  String? error;
  @override void dispose() { name.dispose(); super.dispose(); }

  Future<void> submit() async {
    if (name.text.trim().isEmpty || busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { busy = true; attempted = true; error = null; });
    try {
      final data = await widget.api.mobile(MobileAction.projectCreate, {
        'name': name.text.trim(), 'activity': activity, 'request_key': keyValue,
      });
      final record = _PersonalProject.parse(data);
      if (record.name != name.text.trim() || record.activity != activity) throw const FormatException();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() { error = 'لم يتأكد إنشاء المشروع. يمكنك إعادة المحاولة بنفس الطلب أو العودة وتحديث القائمة.'; busy = false; });
    }
  }

  @override Widget build(BuildContext context) => PopScope(canPop: !busy, child: AlertDialog(
    scrollable: true, title: const Text('مشروع جديد'),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('سيُسجل باسم صاحب الحساب الحالي، دون تسجيل دخول جديد.'),
      const SizedBox(height: 14),
      TextField(controller: name, enabled: !attempted, autofocus: true, maxLength: 100,
        textInputAction: TextInputAction.done, decoration: const InputDecoration(labelText: 'اسم المشروع'),
        onChanged: (_) => setState(() {}), onSubmitted: (_) { if (!attempted) unawaited(submit()); }),
      DropdownButtonFormField<String>(initialValue: activity, isExpanded: true,
        decoration: const InputDecoration(labelText: 'نوع النشاط'),
        items: _projectActivities.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
        onChanged: attempted ? null : (value) => setState(() => activity = value ?? activity)),
      const SizedBox(height: 12),
      const Text('يحتاج تشغيل الفواتير والمخزون إلى ربط المنشأة وصلاحياتها.'),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ]),
    actions: [
      TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('رجوع')),
      FilledButton(onPressed: busy || name.text.trim().isEmpty ? null : submit,
        child: Text(error == null ? 'إنشاء المشروع' : 'إعادة المحاولة')),
    ],
  ));
}

class _ProjectReviewPage extends StatefulWidget {
  const _ProjectReviewPage({required this.api});
  final OdooDiscuss api;
  @override State<_ProjectReviewPage> createState() => _ProjectReviewPageState();
}

class _ProjectReviewPageState extends State<_ProjectReviewPage> {
  List<_PersonalProject> rows = [];
  bool busy = false;
  int? next;
  String? error;
  @override void initState() { super.initState(); unawaited(load()); }

  Future<void> load({bool append = false}) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      final result = _parseProjectPage(await widget.api.mobile(MobileAction.projectReview,
        {if (append && next != null) 'before': next}));
      if (!mounted) return;
      setState(() {
        rows = [if (append) ...rows, ...result.rows.where((p) => !append || !rows.any((old) => old.id == p.id))];
        next = result.next;
      });
    } catch (e) { if (mounted) setState(() => error = _projectError(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> decide(_PersonalProject project, {int? company, required String decision}) async {
    if (busy || !mounted) return;
    setState(() { busy = true; error = null; });
    String? failure;
    try {
      final record = _PersonalProject.parse(await widget.api.mobile(MobileAction.projectDecision, {
        'project': project.id, 'decision': decision, if (company != null) 'company': company,
      }));
      if (record.id != project.id || record.status != (decision == 'link' ? 'linked' : 'rejected')) throw const FormatException();
    } catch (e) { failure = _projectError(e); }
    if (!mounted) return;
    setState(() => busy = false);
    await load();
    if (failure != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure)));
  }

  Future<void> link(_PersonalProject project) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    List<({int id, String name})> candidates;
    try {
      final raw = await widget.api.mobile(MobileAction.projectCandidates, {'project': project.id});
      if (raw is! Map || raw['rows'] is! List) throw const FormatException();
      candidates = (raw['rows'] as List).map((row) {
        if (row is! Map || row['id'] is! int || row['id'] <= 0 || row['name'] is! String) throw const FormatException();
        return (id: row['id'] as int, name: row['name'] as String);
      }).toList();
    } catch (e) {
      if (mounted) setState(() { busy = false; error = _projectError(e); });
      return;
    }
    if (!mounted) return;
    setState(() => busy = false);
    final company = await showDialog<({int id, String name})>(context: context, builder: (ctx) => SimpleDialog(
      title: const Text('ربط منشأة مجهزة'),
      children: [
        if (candidates.isEmpty) const Padding(padding: EdgeInsets.all(20),
          child: Text('لا توجد منشآت مؤهلة. أنشئ أو جهّز المنشأة في أودو، وامنح صاحب الحساب صلاحياتها المحددة أولاً. لا حاجة إلى مستخدم جديد أو دور مدير عام.')),
        for (final candidate in candidates) SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, candidate), child: ListTile(leading: const Icon(Icons.business_outlined), title: Text(candidate.name))),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
      ]));
    if (company != null && mounted && await _projectConfirm(context, 'تأكيد الربط',
      'ربط مشروع «${project.name}» بمنشأة «${company.name}»؟ لن يمنح هذا الإجراء أي صلاحية جديدة.') && mounted) {
      await decide(project, decision: 'link', company: company.id);
    }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مراجعة المشاريع'), actions: [
      IconButton(tooltip: 'تحديث الطلبات', onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh)),
    ]),
    body: SafeArea(child: RefreshIndicator(onRefresh: () => load(), child: ListView(
      physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (!busy && rows.isEmpty && error == null) const _PlatformEmpty(icon: Icons.fact_check_outlined,
          title: 'لا توجد طلبات معلقة', detail: 'ستظهر هنا المشاريع التي تنتظر ربط منشأة مجهزة.'),
        for (final project in rows) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(project.name, style: Theme.of(context).textTheme.titleMedium),
            Text('${project.owner} · ${_projectActivities[project.activity]}'),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(onPressed: busy ? null : () => link(project),
              icon: const Icon(Icons.link), label: const Text('ربط المنشأة')),
            TextButton(onPressed: busy ? null : () async {
              if (await _projectConfirm(context, 'عدم اعتماد المشروع؟', 'سيظهر القرار لصاحب الحساب.') && mounted) {
                await decide(project, decision: 'reject');
              }
            }, child: const Text('عدم الاعتماد')),
          ],
        ))),
        if (next != null) TextButton(onPressed: busy ? null : () => load(append: true), child: const Text('تحميل المزيد')),
      ],
    ))));
}
