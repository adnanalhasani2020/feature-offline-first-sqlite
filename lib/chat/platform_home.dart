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
  const _ShortcutTile(this.state, this.item, {this.grid = false, this.drawer = false});
  final _InboxState state;
  final _ScreenShortcut item;
  final bool grid, drawer;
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
      return Card(child: grid ? InkWell(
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
      ));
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
      if (snapshot.connectionState != ConnectionState.done) {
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
  const _PlatformPanel({super.key, required this.state, required this.api});
  final _InboxState state;
  final OdooDiscuss api;
  @override Widget build(BuildContext context) {
    final personal = _personalScreens(api);
    _ScreenShortcut get(String id) => personal.firstWhere((s) => s.id == id);
    Widget items(List<String> ids) => Column(children: [
      for (final id in ids) _ShortcutTile(state, get(id)),
    ]);
    Widget section(String title) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)));
    if (state.destination == 2) return _MarketPanel(state: state, api: api);
    return SafeArea(child: ListView(padding: const EdgeInsets.all(12), children: [
      if (state.destination == 0) ...[
        Card(color: Theme.of(context).colorScheme.primaryContainer, child: const ListTile(
          leading: CircleAvatar(radius: 25, child: Icon(Icons.person_outline)),
          title: Text('حسابي الشخصي', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('إدارة هويتي وأمان حسابي في متجري'),
        )),
        section('الحساب والأسرة'),
        items(['identity', 'family', 'address']),
        section('الإعدادات والخدمات الشخصية'),
        items(['credit', 'services', 'invitations', 'account-requests']),
        Card(child: ListTile(leading: const Icon(Icons.dns_outlined), title: const Text('اتصال الخادم'),
          subtitle: Text(api.origin.origin, textDirection: TextDirection.ltr))),
        Card(child: ListTile(leading: const Icon(Icons.logout), title: const Text('تسجيل الخروج'),
          onTap: state.leaving ? null : state.logout)),
      ],
      if (state.destination == 1) _WorkspaceList(state, (rows) {
        final managed = rows.where((w) => w.manager).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (managed.isEmpty) const Padding(padding: EdgeInsets.all(24),
            child: Text('لا توجد مشاريع لديك صلاحية إدارتها. جهات العمل الأخرى في القائمة الجانبية.')),
          for (final w in managed) Card(child: ExpansionTile(
            key: ValueKey(w.id), leading: const CircleAvatar(child: Icon(Icons.storefront_outlined)),
            title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('إدارة المشروع'),
            children: [for (final item in _companyScreens(api, w)) _ShortcutTile(state, item)],
          )),
        ]);
      }),
      if (state.destination == 4) ValueListenableBuilder<Set<String>>(
        valueListenable: state.shortcuts,
        builder: (context, saved, _) => _WorkspaceList(state, (rows) {
          final available = [...personal, for (final w in rows) ..._companyScreens(api, w)];
          final pinned = available.where((s) => saved.contains(s.id)).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (pinned.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text(
              'أضف الشاشات بالضغط على النجمة بجانب اسمها لتظهر هنا.')),
            if (pinned.isNotEmpty) LayoutBuilder(builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 4 : constraints.maxWidth >= 340 ? 3 : 2;
              final width = (constraints.maxWidth - (columns-1)*8)/columns;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final item in pinned) SizedBox(width: width, child: _ShortcutTile(state, item, grid: true)),
              ]);
            }),
            if (saved.any((id) => !available.any((s) => s.id == id)))
              const Text('بعض الشاشات غير متاحة بحسب صلاحياتك الحالية.'),
          ]);
        }, showPersonalOnError: true),
      ),
    ]));
  }
}

class _MarketPanel extends StatefulWidget {
  const _MarketPanel({required this.state, required this.api});
  final _InboxState state;
  final OdooDiscuss api;
  @override State<_MarketPanel> createState() => _MarketPanelState();
}
class _MarketPanelState extends State<_MarketPanel> {
  List<MerchantChatAccount> accounts = [];
  int? next;
  bool busy = false;
  String? error;
  @override void initState() { super.initState(); load(); }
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
      if (mounted) setState(() { accounts = []; next = null; error = e is ChatFailure ? e.message : 'تعذر تحميل حسابات المتاجر.'; });
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override Widget build(BuildContext context) {
    final state = widget.state, api = widget.api;
    final tools = _personalScreens(api);
    return SafeArea(child: RefreshIndicator(onRefresh: () => load(), child: ListView(
      physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12), children: [
        for (final item in tools.where((s) => ['store-directory', 'account-requests'].contains(s.id)))
          _ShortcutTile(state, item),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('المتاجر التي لدي حساب فيها', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
        if (busy) const LinearProgressIndicator(),
        if (error != null) Text(error!),
        if (!busy && error == null && accounts.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('لا توجد حسابات تجارية نشطة. يمكنك استكشاف المتاجر وطلب فتح حساب.')),
        for (final account in accounts) Card(child: ExpansionTile(
          key: ValueKey(account.id), leading: const CircleAvatar(child: Icon(Icons.store_outlined)),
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
    )));
  }
}

class _ChatShortcuts extends StatelessWidget {
  const _ChatShortcuts({required this.state, required this.api});
  final _InboxState state;
  final OdooDiscuss api;
  @override Widget build(BuildContext context) {
    final items = _personalScreens(api).where((s) => ['assistant','merchant-chat','family-chat'].contains(s.id)).toList();
    return SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(children: [
        for (final item in items) Padding(padding: const EdgeInsetsDirectional.only(end: 6),
          child: ActionChip(avatar: Icon(item.icon, size: 18), label: Text(item.title), onPressed: () => state.openShortcut(item))),
        ActionChip(avatar: const Icon(Icons.support_agent, size: 18), label: const Text('العملاء'),
          onPressed: () async {
            try {
              final rows = (await api.workspaces()).where((w) => w.manager).toList();
              if (!context.mounted) return;
              final chosen = await showModalBottomSheet<_Workspace>(context: context, builder: (ctx) =>
                SafeArea(child: ListView(shrinkWrap: true, children: [
                  const ListTile(title: Text('اختر متجرًا لعرض عملائه')),
                  if (rows.isEmpty) const ListTile(title: Text('لا توجد متاجر تديرها')),
                  for (final row in rows) ListTile(leading: const Icon(Icons.storefront_outlined),
                    title: Text(row.name), onTap: () => Navigator.pop(ctx, row)),
                ])));
              if (chosen != null && context.mounted) {
                await state.openShortcut(_companyScreens(api, chosen).firstWhere((s) => s.id.endsWith(':customers')));
              }
            } catch (_) {
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحميل المتاجر.')));
            }
          }),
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
