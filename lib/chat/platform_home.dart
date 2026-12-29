part of 'discuss_screens.dart';

typedef _Workspace = ({int id, String name, bool manager, bool invoice});

const _platformTabs = <NavigationDestination>[
  NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'أنا'),
  NavigationDestination(icon: Icon(Icons.business_center_outlined), selectedIcon: Icon(Icons.business_center), label: 'مشاريعي'),
  NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'السوق'),
  NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum), label: 'المحادثات'),
  NavigationDestination(icon: Icon(Icons.star_outline), selectedIcon: Icon(Icons.star), label: 'المفضلة'),
];

/// Only stable screen IDs are stored. Company capabilities are checked on every open.
class _PlatformFavorites extends ValueNotifier<Set<String>> {
  _PlatformFavorites(this.key) : super(<String>{});
  final String? key;
  static const storage = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));
  bool ready = false, disposed = false, saving = false;
  Future<void> load() async {
    try {
      final raw = key == null ? null : await storage.read(key: key!);
      final decoded = raw == null ? [] : jsonDecode(raw);
      if (decoded is! List) throw const FormatException();
      if (!disposed) {
        ready = true;
        value = decoded.whereType<String>().where((s) => s.length <= 100).take(300).toSet();
      }
    } catch (_) {
      // Do not overwrite possibly existing favorites if secure storage cannot be read.
      return;
    } finally {
      if (!disposed) notifyListeners();
    }
  }
  Future<bool> toggle(String id) async {
    if (!ready || disposed || saving) return false;
    final next = {...value};
    if (!next.remove(id)) {
      if (next.length >= 300) return false;
      next.add(id);
    }
    saving = true;
    try {
      if (key != null) await storage.write(key: key!, value: jsonEncode(next.toList()));
      if (!disposed) value = next;
      return true;
    } catch (_) {
      return false;
    } finally { saving = false; }
  }
  Future<bool> reorder(List<String> ids) async {
    if (!ready || disposed || saving || ids.toSet().length != ids.length ||
        !ids.every(value.contains)) return false;
    final next = {...ids, ...value};
    saving = true;
    try {
      if (key != null) await storage.write(key: key!, value: jsonEncode(next.toList()));
      if (!disposed) value = next;
      return true;
    } catch (_) {
      return false;
    } finally { saving = false; }
  }
  @override void dispose() { disposed = true; super.dispose(); }
}

class _ScreenShortcut {
  const _ScreenShortcut(this.id, this.title, this.icon, this.page,
      {this.company, this.detail, this.requiresInvoice = false});
  final String id, title;
  final IconData icon;
  final Widget Function() page;
  final _Workspace? company;
  final String? detail;
  final bool requiresInvoice;
}

List<_ScreenShortcut> _personalScreens(OdooDiscuss api) => [
  _ScreenShortcut('identity', 'حسابي وهويتي', Icons.verified_user_outlined, () => IdentityPage.forApi(api),
    detail: 'رقم المنصة، الهاتف، كلمة المرور'),
  _ScreenShortcut('family', 'أسري', Icons.family_restroom, () => familyPage(api)),
  _ScreenShortcut('address', 'العنوان والتوصيل', Icons.location_on_outlined, () => PersonalAddressPage(api)),
  _ScreenShortcut('credit', 'ائتماني لدى المتاجر', Icons.credit_card_outlined, () => creditAccounts(api)),
  _ScreenShortcut('services', 'خدماتي وحساباتي', Icons.apps_outlined, () => CustomerServicesPage(api)),
  _ScreenShortcut('invitations', 'دعواتي ومهامي', Icons.assignment_ind_outlined, () => TeamPage(api, null, null)),
  _ScreenShortcut('store-directory', 'استكشاف المتاجر', Icons.travel_explore, () => storeDirectory(api)),
  _ScreenShortcut('account-requests', 'طلبات فتح حساباتي', Icons.person_add_alt_outlined, () => accountRequests(api)),
  _ScreenShortcut('shopping', 'التسوق من متاجري', Icons.shopping_basket_outlined,
    () => CustomerStorePicker(api, CustomerServiceKind.shopping)),
  _ScreenShortcut('orders', 'طلباتي وعروض الأسعار', Icons.local_shipping_outlined,
    () => CustomerStorePicker(api, CustomerServiceKind.orders)),
  _ScreenShortcut('finance', 'مستنداتي المالية', Icons.receipt_long_outlined,
    () => CustomerStorePicker(api, CustomerServiceKind.finance)),
  _ScreenShortcut('assistant', 'الذكاء الاصطناعي', Icons.auto_awesome_outlined, () => AssistantChatPage(service: api)),
  _ScreenShortcut('merchant-chat', 'محادثات التجار', Icons.storefront_outlined,
    () => MerchantChatDirectory(service: api)),
  _ScreenShortcut('family-chat', 'محادثات الأسرة', Icons.groups_outlined,
    () => MerchantChatDirectory(service: FamilyChatAdapter(api), familyMode: true)),
];

List<_ScreenShortcut> _companyScreens(OdooDiscuss api, _Workspace w) {
  _ScreenShortcut item(String id, String title, IconData icon, Widget Function() page,
      {bool invoice = false}) => _ScreenShortcut('company:${w.id}:$id', title, icon, page,
        company: w, detail: w.name, requiresInvoice: invoice);
  return [
    if (w.manager) ...[
      item('dashboard', 'لوحة إدارة المتجر', Icons.dashboard_outlined,
        () => MerchantChatDirectory(service: api, showDashboard: true)),
      item('operations', 'إدارة العمليات', Icons.account_tree_outlined, () => merchantOperations(api, w.id)),
      item('setup', 'إعدادات المتجر', Icons.settings_outlined, () => storeSetupPage(api, w.id)),
      item('catalog', 'الأصناف والأسعار', Icons.category_outlined, () => CatalogAdminPanel(service: api, company: w.id)),
      item('stock', 'المخزون والاستلام', Icons.inventory_2_outlined, () => StockAdminPanel(service: api, company: w.id)),
      item('customers', 'محادثات العملاء', Icons.forum_outlined,
        () => MerchantChatDirectory(service: api, initialMerchant: true)),
      item('requests', 'طلبات العملاء', Icons.person_add_alt_outlined, () => accountRequests(api, company: w.id)),
      item('vouchers', 'سندات المنشآت', Icons.request_quote_outlined, () => businessVouchers(api, w.id)),
      item('team', 'الفريق والدعوات', Icons.groups_outlined, () => TeamPage(api, w.id, w.name)),
    ],
    if (w.invoice) ...[
      item('invoice', 'فاتورة بيع', Icons.add_shopping_cart, () => MobileInvoice(api), invoice: true),
      item('sales', 'سجل فواتير البيع', Icons.receipt_long_outlined, () => SaleHistoryPage(api, w.id), invoice: true),
    ],
    item('tasks', 'مهام المشاريع', Icons.assignment_outlined, () => WorkPage(api, w.id, w.name)),
  ];
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile(this.state, this.item, {this.grid = false, this.drawer = false, this.plain = false});
  final _InboxState state;
  final _ScreenShortcut item;
  final bool grid, drawer, plain;
  @override Widget build(BuildContext context) => ValueListenableBuilder<Set<String>>(
    valueListenable: state.shortcuts,
    builder: (context, favorites, _) {
      final pinned = favorites.contains(item.id);
      void open() {
        if (drawer) Navigator.pop(context);
        state.openShortcut(item);
      }
      final icon = IconButton(
        tooltip: pinned ? 'إزالة الشاشة من المفضلة' : 'إضافة الشاشة للمفضلة',
        icon: Icon(pinned ? Icons.star : Icons.star_border,
          color: pinned ? Theme.of(context).colorScheme.primary : null),
        onPressed: !state.shortcuts.ready ? null : () async {
          final ok = await state.shortcuts.toggle(item.id);
          if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر حفظ المفضلة. حاول مجددًا.')));
        },
      );
      final content = grid ? InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: open,
        child: Padding(padding: const EdgeInsets.all(8), child: Column(children: [
          Align(alignment: AlignmentDirectional.centerEnd, child: icon),
          CircleAvatar(child: Icon(item.icon)),
          const SizedBox(height: 8),
          Text(item.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (item.detail != null) Text(item.detail!, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
        ])),
      ) : ListTile(
        leading: CircleAvatar(child: Icon(item.icon)),
        title: Text(item.title), subtitle: item.detail == null ? null : Text(item.detail!),
        onTap: open, trailing: icon,
      );
      return plain ? content : Card(child: content);
    });

}

class _WorkspaceList extends StatelessWidget {
  const _WorkspaceList(this.state, this.builder, {this.showPersonalOnError = false});
  final _InboxState state;
  final Widget Function(List<_Workspace> rows) builder;
  final bool showPersonalOnError;
  @override Widget build(BuildContext context) => FutureBuilder<List<_Workspace>>(
    future: state.workspaces,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
        return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) return Column(children: [
        if (showPersonalOnError) builder([]),
        const Text('تعذر تحميل جهات العمل.'),
        TextButton.icon(onPressed: state.reloadWorkspaces, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
      ]);
      return builder(snapshot.data ?? []);
    });
}

class _PlatformPanel extends StatelessWidget {
  const _PlatformPanel({super.key, required this.destination, required this.state, required this.api});
  final int destination;
  final _InboxState state;
  final OdooDiscuss api;

  Future<void> _arrange(BuildContext context, List<_ScreenShortcut> pinned) async {
    final items = [...pinned];
    final result = await showModalBottomSheet<List<String>>(context: context, isScrollControlled: true,
      showDragHandle: true, builder: (sheet) => StatefulBuilder(builder: (context, update) => SafeArea(
        child: SizedBox(height: MediaQuery.sizeOf(context).height * .68, child: Column(children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: [
            const Expanded(child: Text('ترتيب المفضلة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
            FilledButton(onPressed: () => Navigator.pop(sheet, items.map((s) => s.id).toList()), child: const Text('حفظ')),
          ])),
          const SizedBox(height: 8),
          Expanded(child: ReorderableListView.builder(
            buildDefaultDragHandles: false, itemCount: items.length,
            onReorder: (from, to) => update(() { if (to > from) to--; items.insert(to, items.removeAt(from)); }),
            itemBuilder: (context, index) => ListTile(key: ValueKey(items[index].id),
              leading: Icon(items[index].icon), title: Text(items[index].title), subtitle: items[index].detail == null ? null : Text(items[index].detail!),
              trailing: ReorderableDragStartListener(index: index,
                child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_handle))),
            ),
          )),
        ])),
      )));
    if (result != null) {
      final ok = await state.shortcuts.reorder(result);
      if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حفظ الترتيب. حاول مجددًا.')));
    }
  }

  @override Widget build(BuildContext context) {
    final personal = _personalScreens(api);
    final theme = Theme.of(context), colors = theme.colorScheme;
    _ScreenShortcut get(String id) => personal.firstWhere((s) => s.id == id);
    Widget items(List<String> ids) => Card(child: Column(children: [
      for (var i = 0; i < ids.length; i++) ...[
        if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
        _ShortcutTile(state, get(ids[i]), plain: true),
      ],
    ]));
    Widget section(String title) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
      child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)));
    return SafeArea(child: ListView(primary: false, key: PageStorageKey('platform-tab-$destination'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20), children: [
      if (destination == 0) ...[
        Card(color: colors.primaryContainer, child: Padding(padding: const EdgeInsets.all(18),
          child: Row(children: [
            CircleAvatar(radius: 30, backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary, child: const Icon(Icons.person_outline, size: 30)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(api.accountName ?? 'حسابي الشخصي', style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold, color: colors.onPrimaryContainer)),
              const SizedBox(height: 4),
              Text('حساب متجري الموحد', style: TextStyle(color: colors.onPrimaryContainer)),
            ])),
            IconButton(tooltip: 'إدارة هويتي', onPressed: () => state.openShortcut(get('identity')),
              icon: Icon(Icons.chevron_left, color: colors.onPrimaryContainer)),
          ]))),
        section('حسابي والأسرة'),
        items(['identity', 'family', 'address']),
        section('الحسابات والخدمات'),
        items(['credit', 'services', 'invitations', 'account-requests']),
        section('إعدادات التطبيق'),
        const AppearanceSetting(),
        Card(child: ExpansionTile(
          leading: const Icon(Icons.settings_outlined), title: const Text('الاتصال المتقدم'),
          children: [ListTile(leading: const Icon(Icons.dns_outlined), title: const Text('عنوان الخادم'),
            subtitle: SelectableText(api.origin.origin, textDirection: TextDirection.ltr))],
        )),
        Card(child: ListTile(leading: Icon(Icons.logout, color: colors.error),
          title: Text('تسجيل الخروج', style: TextStyle(color: colors.error)),
          onTap: state.leaving ? null : () async {
            final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
              title: const Text('تسجيل الخروج؟'),
              content: const Text('ستحتاج إلى تسجيل الدخول مجددًا لاستخدام حسابك.'),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('خروج'))],
            ));
            if (confirmed == true && context.mounted) await state.logout();
          })),
      ],
      if (destination == 1) _WorkspaceList(state, (rows) {
        final managed = rows.where((w) => w.manager).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ProjectOnboarding(key: state.projectsKey, state: state, api: api, workspaces: rows),
          if (managed.isNotEmpty) section('المشاريع المتاحة للإدارة'),
          for (final w in managed) _ProjectCard(key: ValueKey(w.id), state: state, workspace: w, api: api),
        ]);
      }, showPersonalOnError: true),
      if (destination == 4) ValueListenableBuilder<Set<String>>(
        valueListenable: state.shortcuts,
        builder: (context, saved, _) => _WorkspaceList(state, (rows) {
          final available = {for (final s in [...personal, for (final w in rows) ..._companyScreens(api, w)]) s.id: s};
          final pinned = [for (final id in saved) if (available[id] != null) available[id]!];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (pinned.isEmpty) const _PlatformEmpty(icon: Icons.star_border,
              title: 'مفضلتك تبدأ هنا', detail: 'اضغط النجمة بجانب أي شاشة لإضافتها إلى اختصاراتك.'),
            if (pinned.isNotEmpty) ...[
              Row(children: [
                Expanded(child: Text('${pinned.length} اختصار', style: theme.textTheme.titleMedium)),
                TextButton.icon(onPressed: pinned.length < 2 ? null : () => _arrange(context, pinned),
                  icon: const Icon(Icons.swap_vert), label: const Text('ترتيب')),
              ]),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 600 ? 4 : constraints.maxWidth >= 340 ? 3 : 2;
                final width = (constraints.maxWidth - (columns-1)*8)/columns;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final item in pinned) SizedBox(width: width, child: _ShortcutTile(state, item, grid: true)),
                ]);
              }),
            ],
            if (!state.shortcuts.ready) const Padding(padding: EdgeInsets.all(12), child: Text('تعذر تحميل المفضلة المحفوظة أو لا تزال قيد التحميل.')),
            if (saved.any((id) => !available.containsKey(id)))
              const Text('بعض الشاشات غير متاحة بحسب صلاحياتك الحالية.'),
          ]);
        }, showPersonalOnError: true),
      ),
    ]));
  }
}

class _PlatformEmpty extends StatelessWidget {
  const _PlatformEmpty({required this.icon, required this.title, required this.detail});
  final IconData icon;
  final String title, detail;
  @override Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24), child: Column(children: [
      Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 10),
      Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Text(detail, textAlign: TextAlign.center),
    ]),
  );
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({super.key, required this.state, required this.workspace, required this.api});
  final _InboxState state;
  final _Workspace workspace;
  final OdooDiscuss api;
  @override Widget build(BuildContext context) {
    final screens = _companyScreens(api, workspace);
    final colors = Theme.of(context).colorScheme;
    final byId = {for (final s in screens) s.id.split(':').last: s};
    final quick = [for (final id in ['invoice', 'dashboard', 'stock', 'customers']) if (byId[id] != null) byId[id]!];
    return Card(clipBehavior: Clip.antiAlias, margin: const EdgeInsets.only(bottom: 12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Material(color: colors.primaryContainer, child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(backgroundColor: colors.primary, foregroundColor: colors.onPrimary,
          child: const Icon(Icons.storefront_outlined)),
        title: Text(workspace.name, style: TextStyle(color: colors.onPrimaryContainer, fontWeight: FontWeight.bold)),
        subtitle: Text('إدارة المشروع', style: TextStyle(color: colors.onPrimaryContainer)),
        trailing: Icon(Icons.chevron_left, color: colors.onPrimaryContainer),
        onTap: () => state.openShortcut(byId['dashboard']!),
      )),
      Padding(padding: const EdgeInsets.all(10), child: LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 350 ? 4 : 2;
        final width = (c.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final item in quick) SizedBox(width: width, child: _ActionTile(
            icon: item.icon, title: item.title, onTap: () => state.openShortcut(item))),
        ]);
      })),
      const Divider(height: 1),
      ExpansionTile(key: PageStorageKey('project-tools-${workspace.id}'), title: const Text('كل أدوات المشروع'),
        leading: const Icon(Icons.apps), children: [
          for (final item in screens) _ShortcutTile(state, item, plain: true),
        ]),
    ]));
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(color: colors.surfaceContainerHighest.withValues(alpha: .45), borderRadius: BorderRadius.circular(16),
      child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4), child: Column(children: [
          Icon(icon, color: colors.primary, size: 26), const SizedBox(height: 6),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelMedium),
        ]))));
  }
}

class _MarketPanel extends StatefulWidget {
  const _MarketPanel({super.key, required this.state, required this.api});
  final _InboxState state;
  final OdooDiscuss api;
  @override State<_MarketPanel> createState() => _MarketPanelState();
}
class _MarketPanelState extends State<_MarketPanel> {
  List<MerchantChatAccount> accounts = [];
  int? next;
  bool busy = false, discover = false, openedDirectory = false;
  String? error;
  String query = '';
  final search = TextEditingController();
  final directoryKey = GlobalKey<ToolState>();
  @override void initState() { super.initState(); load(); }
  @override void dispose() { search.dispose(); super.dispose(); }
  Future<void> refresh() async {
    if (discover) { await directoryKey.currentState?.refreshPage(); }
    else { await load(); }
  }
  Future<void> load({bool append = false}) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      final page = await widget.api.merchantAccounts(before: append ? next : null);
      if (!mounted) return;
      setState(() {
        accounts = [if (append) ...accounts, ...page.rows.where((a) => !append || !accounts.any((old) => old.id == a.id))];
        next = page.next;
      });
    } catch (e) {
      // Keep previously loaded rows and cursor if the network drops.
      if (mounted) setState(() { error = e is ChatFailure ? e.message : 'تعذر تحميل حسابات المتاجر.'; });
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override Widget build(BuildContext context) {
    final state = widget.state, api = widget.api;
    final tools = _personalScreens(api);
    final visible = accounts.where((a) => a.name.toLowerCase().contains(query.toLowerCase())).toList();
    final requests = tools.firstWhere((s) => s.id == 'account-requests');
    return SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 4), child: Wrap(
        spacing: 8, runSpacing: 4, children: [
          ChoiceChip(label: const Text('متاجري'), selected: !discover,
            onSelected: (_) { FocusManager.instance.primaryFocus?.unfocus(); setState(() => discover = false); }),
          ChoiceChip(label: const Text('استكشاف المتاجر'), selected: discover,
            onSelected: (_) { FocusManager.instance.primaryFocus?.unfocus(); setState(() { discover = true; openedDirectory = true; }); }),
          IconButton(tooltip: requests.title, onPressed: () => state.openShortcut(requests), icon: Icon(requests.icon)),
        ],
      )),
      Expanded(child: IndexedStack(index: discover ? 1 : 0, children: [
        RefreshIndicator(onRefresh: () => load(), child: ListView(
          primary: false, key: const PageStorageKey('market-accounts'),
          physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12), children: [
            TextField(controller: search, onChanged: (s) => setState(() => query = s.trim()),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'بحث في حساباتي المحملة',
                suffixIcon: query.isEmpty ? null : IconButton(tooltip: 'مسح البحث', onPressed: () {
                  search.clear(); setState(() => query = '');
                }, icon: const Icon(Icons.close)))),
            const SizedBox(height: 12),
            Text('المتاجر التي لدي حساب فيها', style: Theme.of(context).textTheme.titleMedium),
            if (busy) const LinearProgressIndicator(),
            if (error != null) Card(child: ListTile(
              leading: Icon(Icons.cloud_off, color: Theme.of(context).colorScheme.error),
              title: Text(error!), subtitle: accounts.isNotEmpty ? const Text('نعرض آخر نتائج تم تحميلها.') : null,
              trailing: IconButton(tooltip: 'إعادة المحاولة', onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh)))),
            if (!busy && error == null && visible.isEmpty) _PlatformEmpty(
              icon: query.isEmpty ? Icons.storefront_outlined : Icons.search_off,
              title: query.isEmpty ? 'لا توجد حسابات تجارية نشطة' : 'لا توجد نتائج مطابقة',
              detail: query.isEmpty ? 'استكشف المتاجر واطلب فتح حساب باستخدام حسابك الحالي.' : 'جرّب البحث باسم آخر أو تحميل المزيد.'),
            for (final account in visible) Card(child: ExpansionTile(
              key: PageStorageKey('market:${account.id}'), leading: const CircleAvatar(child: Icon(Icons.store_outlined)),
              title: Text(account.name), subtitle: const Text('حساب نشط'),
              children: [
                for (final kind in CustomerServiceKind.values) ListTile(
                  leading: Icon(switch (kind) {
                    CustomerServiceKind.shopping => Icons.shopping_basket_outlined,
                    CustomerServiceKind.orders => Icons.local_shipping_outlined,
                    CustomerServiceKind.finance => Icons.receipt_long_outlined,
                  }),
                  title: Text(customerServiceTitle(kind)), trailing: const Icon(Icons.chevron_left),
                  onTap: () => state.openShortcut(_ScreenShortcut('market', account.name, Icons.store_outlined,
                    () => CustomerStoreServices(api, account, kind))),
                ),
              ],
            )),
            if (next != null) TextButton(onPressed: busy ? null : () => load(append: true), child: const Text('تحميل المزيد')),
          ],
        )),
        if (openedDirectory) storeDirectory(api, embedded: true, toolKey: directoryKey) else const SizedBox.shrink(),
      ])),
    ]));
  }
}

class _PlatformDrawer extends StatelessWidget {
  const _PlatformDrawer({required this.state, required this.api});
  final _InboxState state;
  final OdooDiscuss api;
  @override Widget build(BuildContext context) => Drawer(child: SafeArea(child: ListView(
    padding: const EdgeInsets.all(12), children: [
      const ListTile(leading: CircleAvatar(child: Icon(Icons.apps)), title: Text('متجري', style: TextStyle(fontWeight: FontWeight.bold))),
      for (var i = 0; i < _platformTabs.length; i++) ListTile(
        leading: _platformTabs[i].icon, title: Text(_platformTabs[i].label),
        selected: state.destination == i, onTap: () { Navigator.pop(context); state.navigate(i); }),
      const Divider(),
      const ListTile(title: Text('الشاشات والخدمات')),
      for (final item in _personalScreens(api)) _ShortcutTile(state, item, drawer: true),
      const Divider(),
      const ListTile(title: Text('جهات العمل الأخرى')),
      _WorkspaceList(state, (rows) => Column(children: [
        for (final w in rows.where((w) => !w.manager)) ExpansionTile(
          leading: const Icon(Icons.business_center_outlined), title: Text(w.name), subtitle: const Text('موظف'),
          children: [for (final item in _companyScreens(api, w)) _ShortcutTile(state, item, drawer: true)],
        ),
      ])),
    ],
  )));
}
