part of 'discuss_screens.dart';

const _inboxKinds = {
  'all': 'الكل', 'customer': 'العملاء', 'merchant': 'التجار',
  'supplier': 'الموردون', 'person': 'المستخدمون', 'family': 'الأسرة',
  'agent': 'الوكلاء', 'group': 'المجموعات', 'channel': 'القنوات', 'om_social': 'واتساب',
};
const _inboxStates = {
  'all': 'كل الحالات', 'unread': 'غير مقروء', 'online': 'متصل الآن',
  'pending': 'طلبات معلقة', 'due': 'مستحقات', 'favorite': 'المفضلة',
};

class _InboxEntry {
  const _InboxEntry(this.id, this.kind, this.name, {this.company, this.familyId, this.merchantCompany,
    this.detail = '', this.lastText = '', this.lastDate = '', this.presence = '',
    this.unread, this.native, this.workspace});
  final int id;
  final String kind, name, detail, lastText, lastDate, presence;
  final int? company, familyId, merchantCompany, unread;
  final Conversation? native;
  final _Workspace? workspace;
  String get key => '$kind:${company ?? 0}:$id';
  IconData get icon => switch(kind) {
    'customer' => Icons.person_outline, 'merchant' => Icons.storefront_outlined,
    'supplier' => Icons.local_shipping_outlined, 'family' => Icons.family_restroom,
    'agent' => Icons.smart_toy_outlined, 'group' => Icons.groups_outlined,
    'channel' || 'om_social' => Icons.forum_outlined, _ => Icons.person_outline
  };
  Color get ring => switch(kind) {
    'merchant' => const Color(0xff008577), 'supplier' => const Color(0xffc48b31),
    'family' || 'group' => const Color(0xff3273bb), 'agent' => const Color(0xff8064b4),
    _ => const Color(0xff738b87)
  };
  String get role => switch(kind) {
    'customer' => 'عميل', 'merchant' => 'تاجر', 'supplier' => 'مورد',
    'family' => 'عضوية أسرة', 'agent' => 'وكيل ذكي', 'group' => 'مجموعة',
    'channel' => 'قناة', 'om_social' => 'واتساب / التواصل', _ => 'مستخدم'
  };
  static _InboxEntry? fromMap(Map row, String kind, _Workspace? workspace) {
    if (row['id'] is! int || row['id'] <= 0 || row['name'] is! String ||
        row['kind'] != kind || row['company'] != workspace?.id) return null;
    String text(String k) => row[k] is String ? row[k] as String : '';
    return _InboxEntry(row['id'], kind, row['name'], company: workspace?.id,
      workspace: workspace, merchantCompany: row['merchant_company'] is int ? row['merchant_company'] : null, familyId: row['family_id'] is int ? row['family_id'] : null,
      detail: text('detail').isEmpty ? workspace?.name ?? '' : text('detail'),
      lastText: text('last_text'), lastDate: text('last_date'), presence: text('presence'),
      unread: row['unread'] is int && row['unread'] >= 0 ? row['unread'] : null);
  }
  factory _InboxEntry.fromNative(Conversation row) => _InboxEntry(row.id,
    row.type == 'chat' ? 'person' : row.type, row.name, native: row,
    lastText: row.lastText, lastDate: row.lastDate, presence: row.presence, unread: row.unread);
}

class _InboxSource {
  _InboxSource(this.kind, [this.workspace]);
  final String kind;
  final _Workspace? workspace;
  int? cursor;
  bool failed = false;
  List<_InboxEntry> rows = [];
}

class _UnifiedInbox extends StatefulWidget {
  const _UnifiedInbox({required this.state, required this.api});
  final _InboxState state;
  final OdooDiscuss api;
  @override State<_UnifiedInbox> createState() => _UnifiedInboxState();
}

class _UnifiedInboxState extends State<_UnifiedInbox> {
  String kind = 'all', attention = 'all', search = '';
  List<_InboxSource> sources = [];
  bool busy = false, workspaceError = false;
  int epoch = 0;
  Timer? timer;
  @override void initState() {
    super.initState();
    reload();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && widget.state.foreground && ModalRoute.of(context)?.isCurrent == true &&
          !busy && !widget.state.opening) {
        // Refresh automatic previews, preserving already loaded pages.
        if (sources.every((s) => s.rows.length <= 50) && attention == 'all') reload();
      }
    });
  }
  @override void dispose() { epoch++; timer?.cancel(); super.dispose(); }
  String? get remoteAttention => ['pending', 'due'].contains(attention) ? attention : null;

  Future<void> loadSource(_InboxSource source, int requestEpoch, {bool append = false}) async {
    try {
      final page = await widget.api.inboxDirectory(source.kind, company: source.workspace?.id,
        before: append ? source.cursor : null, attention: remoteAttention);
      if (!mounted || requestEpoch != epoch) return;
      final result = <_InboxEntry>[
        for (final row in page['rows'] as List)
          if (row is Map)
            ...[_InboxEntry.fromMap(row, source.kind, source.workspace)].whereType<_InboxEntry>(),
      ];
      final cursor = page['next'];
      if (cursor != null && (cursor is! int || cursor <= 0 || (append && cursor >= (source.cursor ?? 0)))) {
        throw const FormatException();
      }
      source.rows = [if (append) ...source.rows, ...result
        .where((r) => !append || !source.rows.any((old) => old.key == r.key))];
      source.cursor = cursor as int?;
      source.failed = false;
    } catch (_) {
      if (mounted && requestEpoch == epoch) { source.failed = true; }
    }
  }

  Future<void> reload() async {
    final requestEpoch = ++epoch;
    setState(() { busy = true; workspaceError = false; sources = []; });
    List<_Workspace> workspaces = [];
    try { workspaces = await widget.api.workspaces(); } catch (_) {
      if (mounted && requestEpoch == epoch) workspaceError = true;
    }
    if (!mounted || requestEpoch != epoch) return;
    final next = <_InboxSource>[
      if (kind == 'all' || kind == 'merchant') _InboxSource('merchant'),
      if (remoteAttention == null && (kind == 'all' || kind == 'family')) _InboxSource('family'),
      for (final w in workspaces.where((w) => w.manager)) ...[
        if (kind == 'all' || kind == 'customer') _InboxSource('customer', w),
        if (remoteAttention == null && (kind == 'all' || kind == 'supplier')) _InboxSource('supplier', w),
      ],
    ];
    setState(() => sources = next);
    // Bounded fan-out on a low-memory local server.
    for (var i = 0; i < next.length; i += 2) {
      if (!mounted || requestEpoch != epoch) return;
      await Future.wait(next.skip(i).take(2).map((s) => loadSource(s, requestEpoch)));
      if (mounted && requestEpoch == epoch) setState(() {});
    }
    if (mounted && requestEpoch == epoch) setState(() => busy = false);
  }

  Future<void> more() async {
    if (busy) return;
    final token = epoch;
    setState(() => busy = true);
    for (final source in sources.where((s) => s.cursor != null && !s.failed)) {
      if (!mounted || token != epoch) return;
      await loadSource(source, token, append: true);
    }
    if (widget.state.more && remoteAttention == null && ['all','person','group','channel','om_social'].contains(kind)) {
      await widget.state.refresh(append: true);
    }
    if (mounted && token == epoch) setState(() => busy = false);
  }

  Future<void> refreshAll() async {
    await Future.wait([reload(), widget.state.refresh()]);
  }

  Future<void> open(_InboxEntry row) async {
    if (row.native != null) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
        ChatThread(service: widget.api, conversation: row.native!)));
    } else if (row.kind == 'agent') {
      await widget.state.openShortcut(_personalScreens(widget.api).firstWhere((s) => s.id == 'assistant'));
    } else if (row.kind == 'supplier') {
      await profile(row);
      return;
    } else {
      // Existing thread and transport are used unchanged; the server verifies the relationship.
      final api = widget.api;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MerchantAccountThread(
        service: row.kind == 'family' ? FamilyChatAdapter(api) : api,
        account: MerchantChatAccount(row.id, row.company ?? row.familyId ?? row.merchantCompany ?? 0, row.name),
        company: row.company, familyMode: row.kind == 'family')));
    }
    if (mounted) await refreshAll();
  }

  Future<void> profile(_InboxEntry row) async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true,
      useSafeArea: true, showDragHandle: false, backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => _AccountPreview(entry: row, api: widget.api,
        onOpen: row.kind == 'supplier' ? null : () { Navigator.pop(sheetContext); open(row); },
        onSupplier: row.kind == 'supplier' && row.workspace != null ? () {
          Navigator.pop(sheetContext);
          widget.state.openShortcut(_ScreenShortcut('supplier:${row.id}', row.name,
            Icons.local_shipping_outlined, () => PurchaseDocumentsPage(widget.api, row.company!, 'purchase',
              supplier: row.id, supplierName: row.name), company: row.workspace));
        } : null));
  }

  @override Widget build(BuildContext context) {
    final native = remoteAttention != null ? <_InboxEntry>[] :
      widget.state.rows.map(_InboxEntry.fromNative).toList();
    final items = [
      ...native, ...sources.expand((s) => s.rows),
      if (remoteAttention == null) const _InboxEntry(0, 'agent', 'مساعد متجري', detail: 'الذكاء الاصطناعي'),
    ].where((row) =>
      (kind == 'all' || row.kind == kind) &&
      (search.isEmpty || '${row.name} ${row.detail}'.toLowerCase().contains(search.toLowerCase())) &&
      (attention != 'unread' || (row.unread ?? 0) > 0) &&
      (attention != 'online' || row.presence == 'online') &&
      (attention != 'favorite' || row.native?.favorite == true)).toList();
    items.sort((a,b) {
      if ((a.native?.favorite ?? false) != (b.native?.favorite ?? false)) return a.native?.favorite == true ? -1 : 1;
      final date = b.lastDate.compareTo(a.lastDate);
      return date != 0 ? date : a.name.compareTo(b.name);
    });
    Widget filters(Map<String,String> values, String selected, ValueChanged<String> change) =>
      SingleChildScrollView(scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        for (final entry in values.entries) Padding(padding: const EdgeInsetsDirectional.only(end: 6),
          child: ChoiceChip(label: Text(entry.value), selected: selected == entry.key,
            onSelected: (_) => change(entry.key))),
      ]));
    final errors = sources.where((s) => s.failed).toList();
    return SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 4), child: TextField(
        onChanged: (value) => setState(() => search = value.trim()),
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'البحث بالاسم أو جهة العمل',
          isDense: true))),
      filters(_inboxKinds, kind, (value) {
        if (value == kind) return;
        setState(() => kind = value); reload();
      }),
      filters(_inboxStates, attention, (value) {
        if (value == attention) return;
        final remote = remoteAttention;
        setState(() => attention = value);
        if (remote != remoteAttention) reload();
      }),
      if (busy || widget.state.busy) const LinearProgressIndicator(minHeight: 2),
      if (workspaceError || errors.isNotEmpty || widget.state.error != null)
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Row(children: [
          const Expanded(child: Text('بعض قوائم الحسابات غير متاحة. حدّث الاتصال والإضافات.')),
          TextButton(onPressed: busy ? null : refreshAll, child: const Text('إعادة المحاولة')),
        ])),
      Expanded(child: RefreshIndicator(onRefresh: refreshAll, child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 84),
        itemCount: items.length + 1,
        itemBuilder: (ctx,index) {
          if (index == items.length) {
            if (sources.any((s) => s.cursor != null) || (widget.state.more && remoteAttention == null &&
                ['all','person','group','channel','om_social'].contains(kind))) {
              return TextButton(onPressed: busy ? null : more, child: const Text('تحميل المزيد'));
            }
            if (items.isEmpty && !busy) return const Padding(padding: EdgeInsets.all(24),
              child: Text('لا توجد نتائج مطابقة ضمن الحسابات المتاحة.'));
            return const SizedBox.shrink();
          }
          final row = items[index];
          return _InboxRow(key: ValueKey(row.key), row: row, onOpen: () => open(row),
            onProfile: () => profile(row), onFavorite: row.native == null ? null : () => widget.state.favorite(row.native!));
        },
      ))),
    ]));
  }
}

class _SmartAvatar extends StatelessWidget {
  const _SmartAvatar({required this.row, this.size = 54, this.onTap, this.showUnread = true});
  final _InboxEntry row;
  final double size;
  final VoidCallback? onTap;
  final bool showUnread;
  @override Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(button: onTap != null, label: 'معلومات ${row.name}', child: InkWell(
      onTap: onTap, borderRadius: BorderRadius.circular(size),
      child: SizedBox(width: size + 8, height: size + 8, child: Stack(clipBehavior: Clip.none, children: [
        Center(child: Container(width: size, height: size, padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: row.ring, width: 2)),
          child: CircleAvatar(backgroundColor: row.ring.withValues(alpha: .13),
            child: Icon(row.icon, color: row.ring, size: size*.43)))),
        if (row.presence == 'online') PositionedDirectional(end: 2, bottom: 2, child: Container(
          width: 14, height: 14, decoration: BoxDecoration(color: const Color(0xff23b86c),
            shape: BoxShape.circle, border: Border.all(color: colors.surface, width: 2)))),
        if (showUnread && (row.unread ?? 0) > 0) PositionedDirectional(start: 0, top: 0,
          child: Badge(backgroundColor: colors.primary, label: Text(row.unread! > 99 ? '99+' : '${row.unread}'))),
      ]))));
  }
}

String _chatDate(BuildContext context, String value) {
  if (value.isEmpty) return '';
  final parsed = DateTime.tryParse(value.replaceFirst(' ', 'T') + (value.endsWith('Z') ? '' : 'Z'));
  if (parsed == null) return '';
  final local = parsed.toLocal(), now = DateTime.now();
  if (local.year == now.year && local.month == now.month && local.day == now.day) {
    return TimeOfDay.fromDateTime(local).format(context);
  }
  return MaterialLocalizations.of(context).formatShortDate(local);
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({super.key, required this.row, required this.onOpen, required this.onProfile, this.onFavorite});
  final _InboxEntry row;
  final VoidCallback onOpen, onProfile;
  final VoidCallback? onFavorite;
  @override Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final last = row.lastText.isNotEmpty ? row.lastText : row.kind == 'supplier' ? 'بيانات المورد · لا توجد قناة دردشة مباشرة' :
      row.kind == 'agent' ? 'افتح مساعد متجري' : 'لا توجد رسالة معروضة';
    return Material(color: Theme.of(context).colorScheme.surface, child: Column(children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Row(children: [
        _SmartAvatar(row: row, onTap: onProfile),
        const SizedBox(width: 9),
        Expanded(child: InkWell(onTap: onOpen, onLongPress: onFavorite,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                if (row.native?.favorite == true) const Icon(Icons.star, size: 15),
                Text(_chatDate(context,row.lastDate), style: text.bodySmall),
              ]),
              Text([row.role, if (row.detail.isNotEmpty) row.detail,
                if (row.presence == 'online') 'متصل الآن'].join(' · '), maxLines: 1,
                overflow: TextOverflow.ellipsis, style: text.labelSmall?.copyWith(color: row.ring)),
              Text(last, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyMedium),
            ],
          )))),
      ])),
      const Divider(height: 1, indent: 80, thickness: .45),
    ]));
  }
}

class _AccountPreview extends StatefulWidget {
  const _AccountPreview({required this.entry, required this.api, this.onOpen, this.onSupplier});
  final _InboxEntry entry;
  final OdooDiscuss api;
  final VoidCallback? onOpen, onSupplier;
  @override State<_AccountPreview> createState() => _AccountPreviewState();
}

class _AccountPreviewState extends State<_AccountPreview> {
  final controller = DraggableScrollableController();
  Map data = {};
  bool busy = true;
  String? error;
  bool expanded = false;
  @override void initState() { super.initState(); load(); controller.addListener(sizeChanged); }
  void sizeChanged() {
    if (mounted && controller.isAttached && expanded != (controller.size > .7)) {
      setState(() => expanded = controller.size > .7);
    }
  }
  Future<void> load() async {
    final row = widget.entry;
    if (row.kind == 'agent') { setState(() => busy = false); return; }
    setState(() { busy = true; error = null; data = {}; });
    try {
      final result = await widget.api.inboxProfile(row.native != null ? 'native' : row.kind, row.id, company: row.company);
      if (mounted) setState(() => data = result);
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تحميل المعلومات.');
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override void dispose() { controller.dispose(); super.dispose(); }
  String display(String key) => data[key] == null || data[key].toString().isEmpty ? 'غير متاح' : data[key].toString();
  String money(String key) {
    final n = data[key];
    if (n is! num || !n.isFinite) return 'غير متاح';
    return '${n.toStringAsFixed(n == n.roundToDouble() ? 0 : 2)} ${data['currency'] ?? ''}';
  }
  Widget field(String name, String value) => Padding(padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(children: [Expanded(child: Text(name)), const SizedBox(width: 12),
      Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600)))]));
  @override Widget build(BuildContext context) {
    final row = widget.entry, colors = Theme.of(context).colorScheme;
    final commercial = ['customer', 'merchant'].contains(row.kind);
    final status = data['presence'] ?? row.presence;
    return DraggableScrollableSheet(controller: controller, initialChildSize: .60,
      minChildSize: .36, maxChildSize: .94, expand: false, snap: true, snapSizes: const [.60, .94],
      builder: (context, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(18, 10, 18, 24), children: [
        Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(
          color: colors.outlineVariant, borderRadius: BorderRadius.circular(20)))),
        const SizedBox(height: 16),
        Center(child: _SmartAvatar(row: row, size: 82, showUnread: false)),
        const SizedBox(height: 10),
        Text(data['name'] is String ? data['name'] : row.name, textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        Text([row.role, if (row.detail.isNotEmpty) row.detail].join(' · '), textAlign: TextAlign.center,
          style: TextStyle(color: row.ring)),
        if (status == 'online') const Center(child: Text('● متصل الآن', style: TextStyle(color: Color(0xff23a56a))))
        else if (status == 'away') const Center(child: Text('بعيد عن الجهاز'))
        else if (status == 'offline') const Center(child: Text('غير متصل'))
        else if (row.kind != 'agent') const Center(child: Text('حالة الاتصال غير متاحة')),
        if (data['phone'] is String && (data['phone'] as String).isNotEmpty)
          SelectableText(data['phone'], textAlign: TextAlign.center, textDirection: TextDirection.ltr),
        if (busy) const LinearProgressIndicator(),
        if (error != null) Row(children: [Expanded(child: Text(error!)),
          TextButton(onPressed: load, child: const Text('إعادة المحاولة'))]),
        if (commercial) ...[
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _balanceCard(context, row.kind == 'customer' ? 'المستحق على العميل' : 'المستحق عليّ',
              money('gross_receivable'), Icons.account_balance_wallet_outlined, colors.errorContainer, colors.onErrorContainer)),
            const SizedBox(width: 8),
            Expanded(child: _balanceCard(context, row.kind == 'customer' ? 'الرصيد لصالح العميل' : 'رصيدي الدائن',
              money('unapplied_credit'), Icons.savings_outlined, colors.primaryContainer, colors.onPrimaryContainer)),
          ]),
          if (data['credit_limit'] is num) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
            children: [
              field('سقف الائتمان', money('credit_limit')),
              if (data['net_receivable'] is num && (data['credit_limit'] as num) > 0)
                LinearProgressIndicator(value: ((data['net_receivable'] as num)/(data['credit_limit'] as num)).clamp(0,1).toDouble()),
              const Text('مؤشر الرصيد الحالي؛ ليس تأكيدًا للأهلية الشرائية.', style: TextStyle(fontSize: 11)),
            ]))),
        ],
        if (widget.onOpen != null) FilledButton.icon(onPressed: widget.onOpen,
          icon: const Icon(Icons.forum_outlined), label: const Text('فتح المحادثة')),
        if (widget.onSupplier != null) FilledButton.icon(onPressed: widget.onSupplier,
          icon: const Icon(Icons.receipt_long_outlined), label: const Text('مستندات المورد')),
        OutlinedButton.icon(onPressed: () {
          if (controller.isAttached) controller.animateTo(expanded ? .60 : .94,
            duration: const Duration(milliseconds: 260), curve: Curves.easeInOut);
        }, icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
          label: Text(expanded ? 'طي المعلومات' : 'توسيع المعلومات')),
        if (expanded) ...[
          const Divider(),
          Text('تفاصيل الحساب', style: Theme.of(context).textTheme.titleMedium),
          field('نوع العلاقة', row.role),
          field('رقم الجوال', display('phone')),
          if (row.kind == 'family') ...[
            field('الأسرة', display('family')),
            field('دور الحساب في الأسرة', data['role'] == 'owner' ? 'رب أسرة' : data['role'] == 'member' ? 'فرد من الأسرة' : 'غير متاح'),
            field('الأعضاء النشطون في هذه الأسرة', display('members')),
          ],
          if (commercial || row.kind == 'family') field('تاريخ فتح العلاقة', display('joined')),
          if (commercial) ...[
            field('سقف الحساب', money('credit_limit')),
            field('صافي الرصيد المستحق', money('net_receivable')),
            if (data['last_order'] is Map)
              field('آخر طلب', '${data['last_order']['number'] ?? ''} · ${data['last_order']['total'] ?? ''} ${data['last_order']['currency'] ?? ''}')
            else field('آخر طلب', 'غير متاح'),
            if (data['last_payment'] is Map)
              field('آخر دفعة', '${data['last_payment']['amount'] ?? ''} ${data['last_payment']['currency'] ?? ''} · ${data['last_payment']['date'] ?? ''}')
            else field('آخر دفعة', 'غير متاح'),
          ],
          if (row.kind == 'supplier') field('المدينة', display('city')),
          field('آخر ظهور', status == 'online' ? 'الآن' : 'غير متاح'),
          if (row.lastDate.isNotEmpty) field('آخر رسالة', _chatDate(context,row.lastDate)),
          if (row.kind != 'agent') const Text('تظهر المعلومات التي تسمح بها صلاحيات هذه العلاقة فقط.',
            style: TextStyle(fontSize: 12)),
        ],
      ]));
  }
  Widget _balanceCard(BuildContext context, String label, String value, IconData icon, Color bg, Color fg) =>
    Card(color: bg, child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 19, color: fg), const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 12, color: fg)),
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: fg)),
      ])));
}
