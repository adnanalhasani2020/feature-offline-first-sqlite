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
    this.unread, this.native, this.workspace, this.photo = '', this.lastSeen = '',
    this.number = '', this.expandable = false});
  final String photo, lastSeen, number;
  final bool expandable;
  String get reference => number.isNotEmpty ? number : id > 0 ? '$id' : role;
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
    'contact' => 'عميل المتجر', 'customer' => 'عميل', 'merchant' => 'تاجر', 'supplier' => 'مورد',
    'family' => 'عضوية أسرة', 'agent' => 'وكيل ذكي', 'group' => 'مجموعة',
    'channel' => 'قناة', 'om_social' => 'واتساب / التواصل', _ => 'مستخدم'
  };
  static _InboxEntry? fromMap(Map row, String kind, _Workspace? workspace) {
    if (row['id'] is! int || row['id'] <= 0 || row['name'] is! String ||
        row['kind'] != kind || row['company'] != workspace?.id) return null;
    String text(String k) => row[k] is String ? row[k] as String : '';
    return _InboxEntry(row['id'], kind, row['name'], company: workspace?.id,
      workspace: workspace, merchantCompany: row['merchant_company'] is int ? row['merchant_company'] : null, familyId: row['family_id'] is int ? row['family_id'] : null,
      photo: text('photo'), lastSeen: text('last_seen'), number: text('number'),
      expandable: row['expandable'] == true,
      detail: text('detail').isEmpty ? workspace?.name ?? '' : text('detail'),
      lastText: text('last_text'), lastDate: text('last_date'), presence: text('presence'),
      unread: row['unread'] is int && row['unread'] >= 0 ? row['unread'] : null);
  }
  factory _InboxEntry.fromNative(Conversation row) => _InboxEntry(row.id,
    row.type == 'chat' ? 'person' : row.type, row.name, native: row,
    photo: row.photo, lastSeen: row.lastSeen, lastText: row.lastText, lastDate: row.lastDate, presence: row.presence, unread: row.unread);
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
  String? expandedKey;
  bool searching = false;
  List<_Workspace> stores = [];
  void toggleSearch() {
    if (searching) {
      searchController.clear();
      search = '';
      attention = kind = 'all';
      unawaited(reload());
      unawaited(widget.state.refresh());
    }
    setState(() { searching = !searching; expandedKey = null; });
  }

  Future<void> addCustomer([_InboxEntry? parent]) async {
    final choices = parent == null ? stores : [parent.workspace!];
    if (choices.isEmpty) return;
    final message = await _fromTop<String>(context, _NewSubscriber(api: widget.api, stores: choices, parent: parent));
    if (!mounted || message == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    if (parent == null) {
      searchController.clear();
      search = '';
      attention = 'all';
      kind = 'customer';
      searching = true;
    }
    await reload();
    if (mounted && parent != null) setState(() => expandedKey = parent.key);
  }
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
    if (['all','customer','supplier'].contains(kind) && !workspaceError) {
      stores = workspaces.where((w) => w.manager).toList();
    }
    if (!quiet) expandedKey = null;
    final next = <_InboxSource>[
      if (search.isNotEmpty && remoteAttention == null && nativeKind) _InboxSource('native'),
      if (kind == 'all' || kind == 'merchant') _InboxSource('merchant'),
      if (remoteAttention == null && (kind == 'all' || kind == 'family')) _InboxSource('family'),
      for (final w in workspaces.where((w) => w.manager)) ...[
        if (kind == 'all' || kind == 'customer') _InboxSource('customer', w),
        if (remoteAttention == null && (kind == 'all' || kind == 'customer')) _InboxSource('contact', w),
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
    } else if (row.kind == 'supplier' || row.kind == 'contact') {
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
    final action = await _fromTop<String>(context, _AccountPreview(entry: row, api: widget.api));
    if (action != null && mounted) await runAction(row, action);
  }

  Future<Map> permittedActions(_InboxEntry row) async {
    if (row.kind == 'agent' || row.native != null) return {'actions': <String>[]};
    final result = await widget.api.inboxActions(row.kind, row.id, company: row.company);
    final allowed = switch(row.kind) {
      'contact' => {'new_invoice'},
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
    if (!{'contact','customer'}.contains(row.kind) || row.workspace?.invoice != true || result['invoice_partner'] is! int ||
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
      (kind == 'all' || row.kind == kind || (kind == 'customer' && row.kind == 'contact')) &&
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
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return SafeArea(top: false, bottom: false, child: Column(children: [
      if (searching) Material(color: colors.surface, child: Column(mainAxisSize: MainAxisSize.min, children: [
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
      SizedBox(height: 2, child: busy || widget.state.busy ? const LinearProgressIndicator() : null),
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
        physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.symmetric(vertical: 8, horizontal: narrow ? 2 : 16),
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
            expanded: expandedKey == row.key, api: widget.api,
            toggle: () => setState(() => expandedKey = expandedKey == row.key ? null : row.key),
            addChild: row.kind == 'contact' ? () => addCustomer(row) : null,
            openMember: (member) => open(member),
            onProfile: () => profile(row), onActions: (ctx) => showActions(row, ctx), highlighted: activeActionKey == row.key,
            actionBusy: verifyingActionKey == row.key, onFavorite: row.native == null ? null : () => favorite(row));
        },
      ))),
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        if (stores.isNotEmpty) Expanded(child: FilledButton(
          key: const ValueKey('new-subscriber'), onPressed: () => addCustomer(),
          child: const Text('حساب جديد', style: TextStyle(fontSize: 12)))),
        if (stores.isEmpty) const Spacer(),
        IconButton(tooltip: 'فتح المساعد الذكي', onPressed: () => open(agent),
          icon: const Icon(Icons.auto_awesome_rounded)),
      ])),
    ]));
  }
}

String _chatDate(BuildContext context, String value, {bool compact = false}) {
  if (value.isEmpty) return '';
  final normalized = value.replaceFirst(' ', 'T');
  final parsed = DateTime.tryParse(normalized + (RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(normalized) ? '' : 'Z'));
  if (parsed == null) return '';
  final local = parsed.toLocal(), now = DateTime.now();
  if (local.year == now.year && local.month == now.month && local.day == now.day) {
    return TimeOfDay.fromDateTime(local).format(context);
  }
  final strings = MaterialLocalizations.of(context);
  if (compact) return '${strings.formatDecimal(local.day)}/${strings.formatDecimal(local.month)}';
  return strings.formatShortDate(local);
}

