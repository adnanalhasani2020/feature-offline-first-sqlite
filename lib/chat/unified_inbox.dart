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
  Color accent(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? Color.lerp(ring, Colors.white, .37)! : ring;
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
  int pages = 0;
  List<_InboxEntry> rows = [];
}

class _UnifiedInbox extends StatefulWidget {
  const _UnifiedInbox({super.key, required this.state, required this.api});
  final _InboxState state;
  final OdooDiscuss api;
  @override State<_UnifiedInbox> createState() => _UnifiedInboxState();
}

class _UnifiedInboxState extends State<_UnifiedInbox> {
  String kind = 'all', attention = 'all', search = '';
  String? activeActionKey, verifyingActionKey;
  List<_InboxSource> sources = [];
  bool busy = false, workspaceError = false;
  int epoch = 0;
  Timer? timer, searchDebounce;
  final searchController = TextEditingController();
  final categoryScroll = ScrollController();
  @override void initState() {
    super.initState();
    reload();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && widget.state.showingChats && widget.state.foreground && ModalRoute.of(context)?.isCurrent == true &&
          !busy && !widget.state.opening) {
        // Refresh automatic previews, preserving already loaded pages.
        if (search.isEmpty && sources.every((s) => s.pages <= 1) && attention == 'all') reload(quiet: true);
      }
    });
  }
  @override void dispose() { epoch++; timer?.cancel(); searchDebounce?.cancel(); searchController.dispose(); categoryScroll.dispose(); super.dispose(); }
  String? get remoteAttention => ['pending', 'due'].contains(attention) ? attention : null;

  bool get nativeKind => ['all','person','group','channel','om_social'].contains(kind);

  void changeSearch(String value) {
    final term = value.trim();
    if (term == search) return;
    searchDebounce?.cancel();
    epoch++; // Ignore any previous request immediately, not after the delay.
    setState(() { search = term; busy = true; sources = []; workspaceError = false; });
    if (term.isEmpty) {
      unawaited(reload());
      unawaited(widget.state.refresh());
    } else {
      searchDebounce = Timer(const Duration(milliseconds: 350), () {
        if (mounted) unawaited(reload());
      });
    }
  }

  Future<void> loadSource(_InboxSource source, int requestEpoch, {bool append = false}) async {
    try {
      List<_InboxEntry> result;
      int? next;
      if (source.kind == 'native') {
        final page = await widget.api.searchInboxNative(search,
          type: kind == 'all' ? null : kind == 'person' ? 'chat' : kind,
          before: append ? source.cursor : null);
        result = page.rows.map(_InboxEntry.fromNative).toList();
        next = page.next;
      } else {
        // A matching workspace name means all of that workspace's authorized
        // accounts are relevant, not only contacts whose names match it.
        final term = source.workspace?.name.toLowerCase().contains(search.toLowerCase()) == true ? '' : search;
        final page = await widget.api.inboxDirectory(source.kind, company: source.workspace?.id,
          before: append ? source.cursor : null, attention: remoteAttention, query: term);
        result = <_InboxEntry>[
          for (final row in page['rows'] as List)
            if (row is Map)
              ...[_InboxEntry.fromMap(row, source.kind, source.workspace)].whereType<_InboxEntry>(),
        ];
        final cursor = page['next'];
        if (cursor != null && cursor is! int) throw const FormatException();
        next = cursor as int?;
      }
      if (!mounted || requestEpoch != epoch) return;
      if (next != null && (next <= 0 || (append && next >= (source.cursor ?? 0)))) {
        throw const FormatException();
      }
      source.rows = [...<String,_InboxEntry>{if (append) for (final old in source.rows) old.key: old,
        for (final row in result) row.key: row}.values];
      source.cursor = next;
      source.pages = append ? source.pages + 1 : 1;
      source.failed = false;
    } catch (_) {
      if (mounted && requestEpoch == epoch) { source.failed = true; }
    }
  }

  Future<void> reload({bool quiet = false}) async {
    searchDebounce?.cancel();
    final requestEpoch = ++epoch;
    setState(() { busy = true; workspaceError = false; if (!quiet) sources = []; });
    List<_Workspace> workspaces = [];
    try { if (['all','customer','supplier'].contains(kind)) workspaces = await widget.api.workspaces(); } catch (_) {
      if (mounted && requestEpoch == epoch) workspaceError = true;
    }
    if (!mounted || requestEpoch != epoch) return;
    final next = <_InboxSource>[
      if (search.isNotEmpty && remoteAttention == null && nativeKind) _InboxSource('native'),
      if (kind == 'all' || kind == 'merchant') _InboxSource('merchant'),
      if (remoteAttention == null && (kind == 'all' || kind == 'family')) _InboxSource('family'),
      for (final w in workspaces.where((w) => w.manager)) ...[
        if (kind == 'all' || kind == 'customer') _InboxSource('customer', w),
        if (remoteAttention == null && (kind == 'all' || kind == 'supplier')) _InboxSource('supplier', w),
      ],
    ];
    if (!quiet) setState(() => sources = next);
    // Bounded fan-out on a low-memory local server.
    for (var i = 0; i < next.length; i += 2) {
      if (!mounted || requestEpoch != epoch) return;
      await Future.wait(next.skip(i).take(2).map((s) => loadSource(s, requestEpoch)));
      if (!quiet && mounted && requestEpoch == epoch) setState(() {});
    }
    if (mounted && requestEpoch == epoch) setState(() { if (quiet) sources = next; busy = false; });
  }

  Future<void> more() async {
    if (busy) return;
    final token = epoch;
    setState(() => busy = true);
    for (final source in sources.where((s) => s.cursor != null && !s.failed)) {
      if (!mounted || token != epoch) return;
      await loadSource(source, token, append: true);
    }
    if (search.isEmpty && widget.state.more && remoteAttention == null && nativeKind) {
      await widget.state.refresh(append: true);
    }
    if (mounted && token == epoch) setState(() => busy = false);
  }

  Future<void> refreshAll() async {
    if (search.isNotEmpty) { await reload(); return; }
    await Future.wait([reload(), widget.state.refresh()]);
  }

  Future<void> favorite(_InboxEntry row) async {
    if (row.native == null) return;
    await widget.state.favorite(row.native!);
    if (mounted && search.isNotEmpty) await reload();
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
      useSafeArea: true, showDragHandle: false, constraints: const BoxConstraints(maxWidth: 600),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => _AccountPreview(entry: row, api: widget.api,
        onOpen: row.kind == 'supplier' ? null : () { Navigator.pop(sheetContext); open(row); },
        onSupplier: row.kind == 'supplier' && row.workspace != null ? () {
          Navigator.pop(sheetContext);
          widget.state.openShortcut(_ScreenShortcut('supplier:${row.id}', row.name,
            Icons.local_shipping_outlined, () => PurchaseDocumentsPage(widget.api, row.company!, 'purchase',
              supplier: row.id, supplierName: row.name), company: row.workspace));
        } : null));
  }

  Future<Map> permittedActions(_InboxEntry row) async {
    if (row.kind == 'agent' || row.native != null) return {'actions': <String>[]};
    final result = await widget.api.inboxActions(row.kind, row.id, company: row.company);
    final allowed = switch(row.kind) {
      'customer' => {'new_invoice','orders','statement','invoices','payments','credit','voucher_candidate'},
      'merchant' => {'shopping','orders','statement','invoices','payments','credit','voucher_candidate'},
      'supplier' => {'purchase','bills'},
      'family' => {'family_grants'},
      _ => <String>{},
    };
    final actions = (result['actions'] as List).whereType<String>().toSet().intersection(allowed);
    if (actions.remove('voucher_candidate')) {
      try {
        await widget.api.voucherCounts(row.id, row.company);
        actions.add('voucher');
      } catch (_) { /* Never advertise an unverified voucher capability. */ }
    }
    if (row.kind != 'customer' || row.workspace?.invoice != true || result['invoice_partner'] is! int ||
        result['invoice_partner'] <= 0) actions.remove('new_invoice');
    if (result['family_id'] != row.familyId || result['family_owner'] is! bool) actions.remove('family_grants');
    return {...result, 'actions': actions.toList()};
  }

  Future<void> showActions(_InboxEntry row, BuildContext buttonContext) async {
    if (activeActionKey != null || verifyingActionKey != null || widget.state.opening) return;
    final overlay = Navigator.of(context, rootNavigator: true).overlay?.context.findRenderObject();
    final button = buttonContext.findRenderObject();
    if (overlay is! RenderBox || button is! RenderBox || !button.hasSize) return;
    final point = button.localToGlobal(Offset.zero, ancestor: overlay);
    final media = MediaQuery.of(context);
    final anchor = (point - Offset(media.padding.left, media.padding.top)) & button.size;
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(HapticFeedback.selectionClick());
    setState(() => activeActionKey = row.key);
    String? action;
    try {
      action = await showGeneralDialog<String>(context: context, barrierDismissible: true,
        barrierLabel: 'إغلاق قائمة الإجراءات', barrierColor: Colors.black.withValues(alpha: .30),
        transitionDuration: media.disableAnimations ? Duration.zero : const Duration(milliseconds: 220),
        transitionBuilder: (_, animation, secondary, child) => child,
        pageBuilder: (ctx, animation, _) => SafeArea(child: CustomSingleChildLayout(
          delegate: _AccountActionPosition(anchor), child: _AccountActionMenu(row: row,
            animation: animation, load: () async => ((await permittedActions(row))['actions'] as List).whereType<String>().toSet()))));
    } finally { if (mounted) setState(() => activeActionKey = null); }
    if (mounted && action != null) await runAction(row, action);
  }

  Future<void> runAction(_InboxEntry row, String action) async {
    if (action == 'profile') { await profile(row); return; }
    if (action == 'chat') { await open(row); return; }
    if (action == 'favorite' && row.native != null) { await favorite(row); return; }
    if (verifyingActionKey != null) return;
    setState(() => verifyingActionKey = row.key);
    try {
      // Verify the capability again after the menu closes. Every actual read
      // and write is also checked by its original backend route.
      final verified = await permittedActions(row);
      if (!mounted || !(verified['actions'] as List).contains(action)) throw const ChatFailure('لم يعد الإجراء متاحًا لهذا الحساب.');
      final api = widget.api;
      Widget page(String title, Widget Function(BuildContext) child) => Scaffold(
        appBar: AppBar(title: Text(title)), body: SafeArea(child: Builder(builder: child)));
      final finance = api.inboxFinance(row.id, row.company);
      final Widget Function()? target = switch(action) {
        'new_invoice' => () => MobileInvoice(api, initialCustomerId: verified['invoice_partner'] as int),
        'shopping' => () => page('التسوق · ${row.name}', (ctx) => RemoteCatalogPanel(
          service: api, account: row.id, autoLoad: true, standalone: true, keepUnconfirmedOpen: true, close: () => Navigator.pop(ctx))),
        'orders' => () => page('طلبات ${row.name}', (ctx) => QuotePanel(service: api, account: row.id, company: row.company,
          standalone: true, close: () => Navigator.pop(ctx), draft: (text) async {
            final agreed = await showDialog<bool>(context: ctx, builder: (d) => AlertDialog(
              title: const Text('طلب تعديل الكمية'), content: const Text('انسخ نص الطلب وافتح المحادثة لإرساله بنفسك.'),
              actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
                FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('نسخ وفتح المحادثة'))]));
            if (agreed != true || !ctx.mounted) return;
            await Clipboard.setData(ClipboardData(text: text));
            if (!ctx.mounted) return;
            await Navigator.push(ctx, MaterialPageRoute(builder: (_) => MerchantAccountThread(service: api,
              account: MerchantChatAccount(row.id, row.merchantCompany ?? row.company ?? 0, row.name), company: row.company)));
          })),
        'voucher' => () => page('سندات ${row.name}', (ctx) => VoucherPanel(service: api, account: row.id,
          company: row.company, standalone: true, close: () => Navigator.pop(ctx))),
        'statement' => () => page('كشف حساب ${row.name}', (ctx) => StatementPanel(service: finance, account: row.id,
          standalone: true, close: () => Navigator.pop(ctx))),
        'invoices' || 'payments' => () => page(action == 'payments' ? 'مدفوعات ${row.name}' : 'فواتير ${row.name}',
          (ctx) => FinancialDocumentsPanel(service: finance, account: row.id, autoLoad: true, initialPayments: action == 'payments',
            standalone: true, close: () => Navigator.pop(ctx))),
        'credit' => () => _InboxCreditPage(api, row),
        'purchase' || 'bills' when row.company != null => () => PurchaseDocumentsPage(api, row.company!,
          action == 'purchase' ? 'purchase' : 'bill', supplier: row.id, supplierName: row.name),
        'family_grants' when verified['family_id'] is int && verified['family_id'] == row.familyId &&
          verified['family_owner'] is bool => () => grantList(api, row.familyId!, {'id': row.id, 'name': row.name}, verified['family_owner']),
        _ => null,
      };
      if (target == null) throw const ChatFailure('الإجراء غير متاح.');
      final label = _quickActions.firstWhere((a) => a.id == action);
      await widget.state.openShortcut(_ScreenShortcut('inbox:${row.key}:$action', label.title, label.icon, target,
        company: row.workspace, requiresInvoice: action == 'new_invoice'));
      if (mounted) await refreshAll();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        e is ChatFailure ? e.message : 'تعذر التحقق من الإجراء. حاول مجددًا.')));
    } finally { if (mounted) setState(() => verifyingActionKey = null); }
  }

  @override Widget build(BuildContext context) {
    bool localMatch(_InboxEntry row) => search.isEmpty ||
      '${row.name} ${row.detail}'.toLowerCase().contains(search.toLowerCase());
    final searchedNative = search.isNotEmpty && sources.any((s) => s.kind == 'native' && s.pages > 0 && !s.failed);
    final native = remoteAttention != null || searchedNative ? <_InboxEntry>[] :
      widget.state.rows.map(_InboxEntry.fromNative).where(localMatch).toList();
    final agent = const _InboxEntry(0, 'agent', 'مساعد متجري', detail: 'الذكاء الاصطناعي');
    // Full-search results are already filtered in their authorized server
    // scope. Keep immediate local native matches until that search returns.
    final candidates = <String,_InboxEntry>{
      for (final row in native) row.key: row,
      for (final source in sources) for (final row in source.rows) row.key: row,
      if (remoteAttention == null && localMatch(agent)) agent.key: agent,
    };
    final items = candidates.values.where((row) =>
      (kind == 'all' || row.kind == kind) &&
      (attention != 'unread' || (row.unread ?? 0) > 0) &&
      (attention != 'online' || row.presence == 'online') &&
      (attention != 'favorite' || row.native?.favorite == true)).toList();
    items.sort((a,b) {
      if ((a.native?.favorite ?? false) != (b.native?.favorite ?? false)) return a.native?.favorite == true ? -1 : 1;
      final date = b.lastDate.compareTo(a.lastDate);
      return date != 0 ? date : a.name.compareTo(b.name);
    });
    final colors = Theme.of(context).colorScheme;
    final errors = sources.where((s) => s.failed).toList();
    void selectAttention(String value) {
      if (value == attention) return;
      final remote = remoteAttention;
      setState(() => attention = value);
      if (remote != remoteAttention) reload();
    }
    return SafeArea(top: false, bottom: false, child: Column(children: [
      Material(color: colors.surface, child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 6, 12, 4), child: Row(children: [
          Expanded(child: TextField(controller: searchController,
            onChanged: changeSearch, maxLength: 100,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: search.isEmpty ? null : IconButton(tooltip: 'مسح البحث',
                icon: const Icon(Icons.close_rounded), onPressed: () {
                  searchController.clear(); changeSearch('');
                }),
              hintText: 'بحث في المحادثات والحسابات', counterText: '', isDense: true,
              filled: true, fillColor: colors.surfaceContainerHighest.withValues(alpha: .55),
              contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)))),
          const SizedBox(width: 6),
          PopupMenuButton<String>(tooltip: 'تصفية الحالة: ${_inboxStates[attention]}',
            icon: Badge(isLabelVisible: attention != 'all', child: Icon(Icons.tune_rounded,
              color: attention == 'all' ? colors.onSurfaceVariant : colors.primary)),
            onSelected: selectAttention,
            itemBuilder: (_) => [for (final item in _inboxStates.entries)
              CheckedPopupMenuItem(value: item.key, checked: attention == item.key, child: Text(item.value))]),
        ])),
        SingleChildScrollView(controller: categoryScroll, scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: [
            for (final entry in _inboxKinds.entries)
              Padding(padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(label: Text(entry.value), selected: kind == entry.key,
                  showCheckmark: false, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  side: BorderSide(color: kind == entry.key ? Colors.transparent : colors.outlineVariant),
                  selectedColor: colors.primaryContainer, backgroundColor: colors.surface,
                  labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: kind == entry.key ? FontWeight.w700 : FontWeight.w500,
                    color: kind == entry.key ? colors.onPrimaryContainer : colors.onSurfaceVariant),
                  onSelected: (_) { if (entry.key != kind) { setState(() => kind = entry.key); reload(); } })),
          ])),
        if (attention != 'all') Align(alignment: AlignmentDirectional.centerStart, child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 16, bottom: 4),
          child: InputChip(label: Text(_inboxStates[attention]!), avatar: const Icon(Icons.filter_alt_outlined, size: 17),
            onDeleted: () => selectAttention('all'), deleteButtonTooltipMessage: 'إلغاء تصفية الحالة'))),
      ])),
      if (busy || widget.state.busy) const LinearProgressIndicator(minHeight: 2),
      if (workspaceError || errors.isNotEmpty || widget.state.error != null)
        Padding(padding: const EdgeInsets.fromLTRB(12, 5, 12, 7), child: Material(
          color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(14),
          child: Padding(padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 8, 4),
            child: Row(children: [
              Icon(Icons.cloud_off_outlined, color: colors.onSurfaceVariant, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text('تعذر تحميل بعض الحسابات', style: Theme.of(context).textTheme.bodySmall)),
              IconButton(tooltip: 'إعادة المحاولة', onPressed: busy ? null : refreshAll,
                icon: const Icon(Icons.refresh_rounded)),
            ])))),

      Expanded(child: RefreshIndicator(onRefresh: refreshAll, child: ListView.builder(primary: false,
        physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 84),
        itemCount: items.length + 1,
        itemBuilder: (ctx,index) {
          if (index == items.length) {
            if (sources.any((s) => s.cursor != null && !s.failed) || (search.isEmpty && widget.state.more && remoteAttention == null && nativeKind)) {
              return TextButton(onPressed: busy ? null : more, child: Text(search.isEmpty ? 'تحميل المزيد' : 'تحميل المزيد من النتائج'));
            }
            if (items.isEmpty && !busy) return Padding(padding: const EdgeInsets.all(32),
              child: Column(children: [
                Icon(Icons.forum_outlined, size: 42, color: colors.outline),
                const SizedBox(height: 12),
                const Text('لا توجد نتائج مطابقة', textAlign: TextAlign.center),
                if (search.isNotEmpty || attention != 'all') TextButton(
                  onPressed: () {
                    searchController.clear(); searchDebounce?.cancel();
                    setState(() { search = ''; attention = 'all'; });
                    reload(); widget.state.refresh();
                  },
                  child: const Text('مسح عوامل التصفية')),
              ]));
            return const SizedBox.shrink();
          }
          final row = items[index];
          return _InboxRow(key: ValueKey(row.key), row: row, onOpen: () => open(row),
            onProfile: () => profile(row), onActions: (ctx) => showActions(row, ctx), highlighted: activeActionKey == row.key,
            actionBusy: verifyingActionKey == row.key, onFavorite: row.native == null ? null : () => favorite(row));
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
    final accent = row.accent(context);
    return Semantics(key: onTap != null ? ValueKey('inbox-profile-${row.key}') : null,
      button: onTap != null, label: 'معلومات ${row.name}', child: InkWell(
      onTap: onTap, borderRadius: BorderRadius.circular(size),
      child: SizedBox(width: size + 8, height: size + 8, child: Stack(clipBehavior: Clip.none, children: [
        Center(child: Container(width: size, height: size, padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: accent.withValues(alpha: .85), width: 1.6)),
          child: CircleAvatar(backgroundColor: accent.withValues(alpha: .12),
            child: Icon(row.icon, color: accent, size: size*.46)))),
        if (row.presence == 'online') PositionedDirectional(end: 2, bottom: 2, child: Container(
          width: 14, height: 14, decoration: BoxDecoration(color: const Color(0xff23b86c),
            shape: BoxShape.circle, border: Border.all(color: colors.surface, width: 2)))),
        if (showUnread && (row.unread ?? 0) > 0) PositionedDirectional(start: 0, top: 0,
          child: Badge(backgroundColor: colors.primary, textColor: colors.onPrimary, label: Text(row.unread! > 99 ? '99+' : '${row.unread}'))),
      ]))));
  }
}

String _chatDate(BuildContext context, String value) {
  if (value.isEmpty) return '';
  final normalized = value.replaceFirst(' ', 'T');
  final parsed = DateTime.tryParse(normalized + (RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(normalized) ? '' : 'Z'));
  if (parsed == null) return '';
  final local = parsed.toLocal(), now = DateTime.now();
  if (local.year == now.year && local.month == now.month && local.day == now.day) {
    return TimeOfDay.fromDateTime(local).format(context);
  }
  return MaterialLocalizations.of(context).formatShortDate(local);
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({super.key, required this.row, required this.onOpen, required this.onProfile, required this.onActions, this.highlighted = false, this.actionBusy = false, this.onFavorite});
  final _InboxEntry row;
  final VoidCallback onOpen, onProfile;
  final ValueChanged<BuildContext> onActions;
  final bool highlighted, actionBusy;
  final VoidCallback? onFavorite;
  @override Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    final accent = row.accent(context), unread = (row.unread ?? 0) > 0;
    final date = _chatDate(context, row.lastDate);
    final last = row.lastText.isNotEmpty ? row.lastText : row.kind == 'supplier' ? 'عرض معلومات المورد' :
      row.kind == 'agent' ? 'ابدأ محادثة مع المساعد' : 'لا توجد رسالة معروضة';
    final presence = switch(row.presence) {
      'online' => 'متصل الآن', 'away' => 'بعيد', 'offline' => 'غير متصل', _ => ''
    };
    return AnimatedContainer(duration: const Duration(milliseconds: 170), color: highlighted ? colors.primaryContainer : colors.surface, child: Material(color: Colors.transparent, child: Column(children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2), child: Row(children: [
        _SmartAvatar(row: row, size: 50, onTap: onProfile),
        const SizedBox(width: 10),
        Expanded(child: InkWell(onTap: onOpen, onLongPress: onFavorite,
          borderRadius: BorderRadius.circular(12),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(fontWeight: unread ? FontWeight.w800 : FontWeight.w600))),
                if (row.native?.favorite == true) Padding(padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Icon(Icons.star_rounded, color: colors.tertiary, size: 15)),
                if (date.isNotEmpty) Flexible(child: Padding(padding: const EdgeInsetsDirectional.only(start: 6),
                  child: Text(date, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(color: unread ? colors.primary : colors.onSurfaceVariant)))),
              ]),
              const SizedBox(height: 3),
              Row(children: [
                Container(width: 6, height: 6, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Expanded(child: Text([row.role, if (presence.isNotEmpty) presence,
                  if (row.detail.isNotEmpty) row.detail].join(' · '), maxLines: 1,
                  overflow: TextOverflow.ellipsis, style: text.labelSmall?.copyWith(color: colors.onSurfaceVariant))),
              ]),
              const SizedBox(height: 4),
              Text(last, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(color: unread ? colors.onSurface : colors.onSurfaceVariant,
                  fontWeight: unread ? FontWeight.w600 : FontWeight.normal)),
            ],
          )))),
        const SizedBox(width: 7),
        Builder(builder: (buttonContext) => SizedBox.square(dimension: 48, child: IconButton(
          key: ValueKey('inbox-actions-${row.key}'), tooltip: 'إجراءات ${row.name}',
          onPressed: actionBusy ? null : () => onActions(buttonContext),
          style: IconButton.styleFrom(backgroundColor: highlighted ? colors.primary : colors.surfaceContainerHighest,
            foregroundColor: highlighted ? colors.onPrimary : colors.primary,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          icon: actionBusy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.more_horiz_rounded, size: 26)))),
      ])),
      Padding(padding: const EdgeInsetsDirectional.only(start: 84, end: 16),
        child: Divider(height: 1, thickness: .6, color: colors.outlineVariant.withValues(alpha: .6))),
    ])));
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
  bool explicitDetails = false;
  static const compactSize = .68;
  static const fullSize = .96;
  @override void initState() { super.initState(); load(); controller.addListener(sizeChanged); }
  void sizeChanged() {
    if (mounted && !explicitDetails && controller.isAttached && expanded != (controller.size > .82)) {
      setState(() => expanded = controller.size > .82);
    }
  }
  void toggleDetails() {
    final next = !expanded;
    // Content responds immediately even if the sheet cannot resize (for example
    // when its scroll position or keyboard is controlling the available height).
    explicitDetails = true;
    setState(() => expanded = next);
    if (controller.isAttached) {
      unawaited(controller.animateTo(next ? fullSize : compactSize,
        duration: const Duration(milliseconds: 260), curve: Curves.easeInOut));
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
  Widget field(String name, String value) => LayoutBuilder(builder: (context, box) {
    final colors = Theme.of(context).colorScheme;
    final label = Text(name, style: TextStyle(color: colors.onSurfaceVariant));
    final detail = Text(value, style: const TextStyle(fontWeight: FontWeight.w600));
    return Padding(padding: const EdgeInsets.symmetric(vertical: 9), child:
      box.maxWidth < 270 || MediaQuery.textScalerOf(context).scale(14) > 20
      ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, const SizedBox(height: 4), detail])
      : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: label), const SizedBox(width: 12),
        Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: detail)),
      ]));
  });
  @override Widget build(BuildContext context) {
    final row = widget.entry, colors = Theme.of(context).colorScheme;
    final commercial = ['customer', 'merchant'].contains(row.kind);
    final status = data['presence'] ?? row.presence;
    return DraggableScrollableSheet(controller: controller, initialChildSize: compactSize,
      minChildSize: .40, maxChildSize: fullSize, expand: false, snap: true, snapSizes: const [compactSize],
      builder: (context, scroll) => NotificationListener<ScrollStartNotification>(
        onNotification: (event) {
          if (event.dragDetails != null) explicitDetails = false;
          return false;
        },
        child: SingleChildScrollView(controller: scroll, padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(
          color: colors.outlineVariant, borderRadius: BorderRadius.circular(20)))),
        const SizedBox(height: 13),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _SmartAvatar(row: row, size: 65, showUnread: false),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(data['name'] is String ? data['name'] : row.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text([row.role, if (row.detail.isNotEmpty) row.detail].join(' · '),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: row.accent(context))),
            const SizedBox(height: 4),
            if (row.kind != 'agent') Text(switch(status) {
              'online' => '● متصل الآن', 'away' => 'بعيد عن الجهاز', 'offline' => 'غير متصل',
              _ => 'حالة الاتصال غير متاحة',
            }, style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: status == 'online' ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xff70e4a2) : const Color(0xff137a47)) : colors.onSurfaceVariant)),
            if (data['phone'] is String && (data['phone'] as String).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 4), child: SelectableText(data['phone'],
                textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.bodyMedium)),
          ])),
          IconButton(tooltip: 'إغلاق المعلومات', onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded), style: IconButton.styleFrom(
              backgroundColor: colors.surfaceContainerHighest, foregroundColor: colors.onSurfaceVariant)),
        ]),
        const SizedBox(height: 12),
        if (busy) const LinearProgressIndicator(),
        if (error != null) Row(children: [Expanded(child: Text(error!)),
          TextButton(onPressed: load, child: const Text('إعادة المحاولة'))]),
        if (commercial) ...[
          const SizedBox(height: 14),
          Text('ملخص الحساب', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, bounds) {
            final debt = _balanceCard(context, row.kind == 'customer' ? 'المستحق على العميل' : 'المستحق عليّ',
                money('gross_receivable'), Icons.account_balance_wallet_outlined, colors.errorContainer, colors.onErrorContainer);
            final credit = _balanceCard(context, row.kind == 'customer' ? 'الرصيد لصالح العميل' : 'رصيدي الدائن',
                money('unapplied_credit'), Icons.savings_outlined, colors.primaryContainer, colors.onPrimaryContainer);
            return bounds.maxWidth < 290 || MediaQuery.textScalerOf(context).scale(14) > 20
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [debt, const SizedBox(height: 8), credit])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: debt), const SizedBox(width: 8), Expanded(child: credit),
              ]);
          }),
          if (data['credit_limit'] is num) Padding(padding: const EdgeInsets.only(top: 8), child: Card(margin: EdgeInsets.zero, elevation: 0, color: colors.surfaceContainerLow, child: Padding(padding: const EdgeInsets.all(12), child: Column(
            children: [
              field('سقف الائتمان', money('credit_limit')),
              if (data['net_receivable'] is num && (data['credit_limit'] as num) > 0)
                LinearProgressIndicator(value: ((data['net_receivable'] as num)/(data['credit_limit'] as num)).clamp(0,1).toDouble()),
              const Text('مؤشر الرصيد الحالي؛ ليس تأكيدًا للأهلية الشرائية.', style: TextStyle(fontSize: 11)),
            ])))),
        ],
        const SizedBox(height: 10),
        if (widget.onOpen != null) FilledButton.icon(onPressed: widget.onOpen,
          icon: const Icon(Icons.forum_outlined), label: const Text('فتح المحادثة')),
        if (widget.onSupplier != null) FilledButton.icon(onPressed: widget.onSupplier,
          icon: const Icon(Icons.receipt_long_outlined), label: const Text('مستندات المورد')),
        OutlinedButton.icon(key: const ValueKey('inbox-expand-profile'), onPressed: toggleDetails, icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
          label: Text(expanded ? 'طي المعلومات' : 'توسيع المعلومات')),
        if (expanded) ...[
          const SizedBox(height: 6),
          Divider(color: colors.outlineVariant),
          Text('تفاصيل الحساب', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          field('نوع العلاقة', row.role),
          if (data['phone'] == null || data['phone'].toString().isEmpty) field('رقم الجوال', 'غير متاح'),
          if (row.kind == 'family') ...[
            field('الأسرة', display('family')),
            field('دور الحساب في الأسرة', data['role'] == 'owner' ? 'رب أسرة' : data['role'] == 'member' ? 'فرد من الأسرة' : 'غير متاح'),
            field('الأعضاء النشطون في هذه الأسرة', display('members')),
          ],
          if (commercial || row.kind == 'family') field('تاريخ فتح العلاقة', display('joined')),
          if (commercial) ...[
            if (data['credit_limit'] is! num) field('سقف الحساب', 'غير متاح'),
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
      ]))));
  }
  Widget _balanceCard(BuildContext context, String label, String value, IconData icon, Color bg, Color fg) =>
    Card(margin: EdgeInsets.zero, elevation: 0, color: bg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)), child: Padding(padding: const EdgeInsets.all(13), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 19, color: fg), const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 12, color: fg)),
        const SizedBox(height: 5),
        Text(value, textDirection: value == 'غير متاح' ? TextDirection.rtl : TextDirection.ltr,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg)),
      ])));
}
