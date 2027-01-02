part of 'discuss_screens.dart';

class _InboxAction {
  const _InboxAction(this.id, this.title, this.icon, this.color);
  final String id, title;
  final IconData icon;
  final Color color;
}

const _quickActions = [
  _InboxAction('new_invoice', 'إنشاء فاتورة بيع', Icons.receipt_long_outlined, Color(0xff07816d)),
  _InboxAction('shopping', 'التسوق من المتجر', Icons.shopping_basket_outlined, Color(0xff07816d)),
  _InboxAction('voucher', 'السندات وطلبات القبض والصرف', Icons.request_quote_outlined, Color(0xff23805d)),
  _InboxAction('statement', 'كشف الحساب', Icons.account_balance_wallet_outlined, Color(0xff397bb6)),
  _InboxAction('orders', 'الطلبات وعروض الأسعار', Icons.local_shipping_outlined, Color(0xffad792e)),
  _InboxAction('invoices', 'الفواتير', Icons.description_outlined, Color(0xff397bb6)),
  _InboxAction('payments', 'المدفوعات المسجلة', Icons.payments_outlined, Color(0xff23805d)),
  _InboxAction('credit', 'سقف الائتمان', Icons.credit_card_outlined, Color(0xff8064b4)),
  _InboxAction('purchase', 'أوامر شراء المورد', Icons.local_shipping_outlined, Color(0xffad792e)),
  _InboxAction('bills', 'فواتير المورد', Icons.receipt_long_outlined, Color(0xff397bb6)),
  _InboxAction('family_grants', 'صلاحيات الشراء والحدود', Icons.admin_panel_settings_outlined, Color(0xff397bb6)),
];

const _accountInfoAction = _InboxAction('profile', 'معلومات الحساب', Icons.person_outline, Color(0xff738b87));
const _openChatAction = _InboxAction('chat', 'فتح المحادثة', Icons.forum_outlined, Color(0xff07816d));

/// The menu knows only the anchor and the safe viewport. It never assumes the
/// tapped row is at a particular height, and uses actual laid-out menu height.
class _AccountActionPosition extends SingleChildLayoutDelegate {
  const _AccountActionPosition(this.anchor);
  final Rect anchor;
  @override BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(maxWidth: (constraints.maxWidth - 16).clamp(0.0, 350.0).toDouble(),
      maxHeight: (constraints.maxHeight - 16).clamp(0.0, double.infinity).toDouble());
  }
  @override Offset getPositionForChild(Size size, Size childSize) {
    const gap = 6.0, inset = 8.0;
    final maxX = (size.width - childSize.width - inset).clamp(inset, double.infinity).toDouble();
    final maxY = (size.height - childSize.height - inset).clamp(inset, double.infinity).toDouble();
    final below = anchor.bottom + gap;
    final above = anchor.top - gap - childSize.height;
    final y = below <= maxY ? below : above >= inset ? above :
      anchor.center.dy - childSize.height / 2;
    // The button is the trailing anchor; position inward even in RTL.
    final x = anchor.center.dx < size.width / 2 ? anchor.left : anchor.right - childSize.width;
    return Offset(x.clamp(inset, maxX).toDouble(), y.clamp(inset, maxY).toDouble());
  }
  @override bool shouldRelayout(covariant _AccountActionPosition oldDelegate) => oldDelegate.anchor != anchor;
}

class _AccountActionMenu extends StatefulWidget {
  const _AccountActionMenu({required this.row, required this.load, required this.animation});
  final _InboxEntry row;
  final Future<Set<String>> Function() load;
  final Animation<double> animation;
  @override State<_AccountActionMenu> createState() => _AccountActionMenuState();
}

class _AccountActionMenuState extends State<_AccountActionMenu> {
  late Future<Set<String>> available;
  final scroll = ScrollController();
  @override void initState() { super.initState(); available = widget.load(); }
  @override void dispose() { scroll.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final row = widget.row, colors = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return FadeTransition(opacity: widget.animation, child: ScaleTransition(
      scale: Tween<double>(begin: reduced ? 1 : .92, end: 1).animate(widget.animation),
      alignment: AlignmentDirectional.topEnd.resolve(Directionality.of(context)),
      child: Material(key: const ValueKey('inbox-action-menu'), color: colors.surface,
        elevation: 12, shadowColor: colors.shadow.withValues(alpha: .30),
        borderRadius: BorderRadius.circular(22), clipBehavior: Clip.antiAlias,
        child: FutureBuilder<Set<String>>(future: available, builder: (context, snapshot) {
          final permitted = snapshot.connectionState == ConnectionState.done && !snapshot.hasError
            ? snapshot.data ?? const <String>{} : const <String>{};
          final actions = <_InboxAction>[
            if (row.kind == 'agent') const _InboxAction('chat', 'فتح المساعد الذكي', Icons.smart_toy_outlined, Color(0xff8064b4)),
            for (final action in _quickActions) if (permitted.contains(action.id)) action,
            if (row.kind != 'agent' && row.kind != 'supplier' && row.kind != 'contact') _openChatAction,
            if (row.native != null) _InboxAction('favorite', row.native!.favorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
              row.native!.favorite ? Icons.star_rounded : Icons.star_outline_rounded, const Color(0xffad792e)),
            if (row.kind != 'agent') _accountInfoAction,
          ];
          final header = Container(color: colors.surfaceContainerLow, padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(children: [
                _SmartAvatar(row: row, size: 42, showUnread: false),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(row.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Text(row.detail.isEmpty ? row.role : '${row.role} · ${row.detail}',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ])),
                IconButton(tooltip: 'إغلاق الإجراءات', onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded)),
              ]));
          Widget actionTile(_InboxAction item, int i) => TweenAnimationBuilder<double>(key: ValueKey(item.id),
                duration: Duration(milliseconds: reduced ? 0 : 130 + i * 22),
                tween: Tween(begin: 0, end: 1), builder: (context, value, child) =>
                  Opacity(opacity: value, child: Transform.translate(offset: Offset(0, (1-value)*5), child: child)),
                child: ListTile(key: ValueKey('inbox-action-${item.id}'),
                  contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 1, 12, 1),
                  minVerticalPadding: 8,
                  leading: Container(width: 38, height: 38, decoration: BoxDecoration(
                    color: item.color.withValues(alpha: .13), borderRadius: BorderRadius.circular(11)),
                    child: Icon(item.icon, size: 21,
                      color: Theme.of(context).brightness == Brightness.dark ?
                        Color.lerp(item.color, Colors.white, .35) : item.color)),
                  title: Text(item.title, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  trailing: Icon(Icons.chevron_right_rounded, textDirection: Directionality.of(context),
                    color: colors.outline, size: 19),
                  onTap: () => Navigator.pop(context, item.id)));
          final operations = actions.where((a) => ['new_invoice','shopping','orders','purchase','bills','family_grants'].contains(a.id)).toList();
          final finance = actions.where((a) => ['voucher','statement','invoices','payments','credit'].contains(a.id)).toList();
          final account = actions.where((a) => !operations.contains(a) && !finance.contains(a)).toList();
          final groups = [
            if (operations.isNotEmpty) ('العمليات', operations),
            if (finance.isNotEmpty) ('الحساب والمال', finance),
            if (account.isNotEmpty) ('التواصل والحساب', account),
          ];
          final grouped = actions.length > 4 && groups.length > 1;
          final contents = Column(mainAxisSize: MainAxisSize.min, children: [
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator(minHeight: 2),
            if (snapshot.hasError) Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Row(children: [
                Expanded(child: Text('تعذر التحقق من بقية الإجراءات', style: Theme.of(context).textTheme.bodySmall)),
                IconButton(tooltip: 'إعادة تحميل الإجراءات', onPressed: () => setState(() { available = widget.load(); }),
                  icon: const Icon(Icons.refresh_rounded)),
              ])),
            if (grouped) ...[
              for (final group in groups) ...[
                if (group != groups.first) Divider(height: 9, color: colors.outlineVariant),
                Align(alignment: AlignmentDirectional.centerStart, child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 12, 3),
                  child: Text(group.$1, style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700, color: colors.onSurfaceVariant)))),
                for (final action in group.$2) actionTile(action, actions.indexOf(action)),
              ],
            ] else ...[for (var i = 0; i < actions.length; i++) actionTile(actions[i], i)],
            const SizedBox(height: 5),
          ]);
          // Keep close/name visible while actions scroll. At very low heights
          // or large accessibility text sizes, scroll the whole menu instead.
          return LayoutBuilder(builder: (context, bounds) {
            final compact = bounds.maxHeight < 240 || MediaQuery.textScalerOf(context).scale(14) > 25;
            if (compact) return SingleChildScrollView(controller: scroll, child: Column(
              mainAxisSize: MainAxisSize.min, children: [header, contents]));
            return Column(mainAxisSize: MainAxisSize.min, children: [
              header,
              Flexible(child: Scrollbar(controller: scroll, child: SingleChildScrollView(
                controller: scroll, child: contents))),
            ]);
          });
        }),
      ),
    ));
  }
}

class _InboxCreditPage extends StatefulWidget {
  const _InboxCreditPage(this.api, this.row);
  final OdooDiscuss api;
  final _InboxEntry row;
  @override State<_InboxCreditPage> createState() => _InboxCreditPageState();
}
class _InboxCreditPageState extends State<_InboxCreditPage> {
  Map? data;
  bool busy = false;
  String? notice;
  @override void initState() { super.initState(); load(); }
  Future<void> load() async {
    setState(() { busy = true; data = null; notice = null; });
    try {
      final result = await widget.api.inboxCredit(widget.row.id, widget.row.company);
      if (mounted) setState(() => data = result);
    } catch (_) {
      if (mounted) setState(() => notice = 'تعذر قراءة سياسة الائتمان.');
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> edit() async {
    final current = data, company = widget.row.company;
    if (busy || company == null || current == null || current['configured'] != true ||
        current['credit_limit'] is! num || current['payment_term'] is! Map ||
        current['payment_term']['id'] is! int || current['revision'] is! int) return;
    String input = current['credit_limit'].toString();
    final limit = await showDialog<num>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
      final value = num.tryParse(input.trim());
      final valid = value != null && value.isFinite && value > 0 && value <= 1e12;
      return AlertDialog(scrollable: true, title: Text('تعديل سقف ${widget.row.name}'),
        content: TextFormField(initialValue: input, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'السقف الجديد · ${current['currency']}'),
          onChanged: (text) => update(() => input = text)),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: valid ? () => Navigator.pop(ctx, value) : null, child: const Text('مراجعة'))]);
    }));
    if (!mounted || limit == null) return;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد تغيير سقف الائتمان'),
      content: Text('${widget.row.name}\nمن ${current['credit_limit']} إلى $limit ${current['currency']}\nتبقى شروط الدفع الحالية كما هي.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ التغيير'))]));
    if (!mounted || confirmed != true) return;
    setState(() => busy = true);
    try {
      await widget.api.inboxCreditUpdate(widget.row.id, company, current['revision'], limit, current['payment_term']['id']);
      if (mounted) await load();
    } catch (_) {
      if (mounted) setState(() { busy = false; data = null; notice = 'لم يتأكد التعديل. حدّث الحساب قبل المحاولة من جديد.'; });
    }
  }
  @override Widget build(BuildContext context) {
    final current = data;
    final configured = current?['configured'] == true;
    return Scaffold(appBar: AppBar(title: const Text('سقف الائتمان'), actions: [
      IconButton(onPressed: busy ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))]),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(widget.row.name, style: Theme.of(context).textTheme.titleLarge),
        if (busy) const LinearProgressIndicator(),
        if (notice != null) Text(notice!),
        if (current != null) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('سقف الحساب الحالي'),
            Text(configured ? '${current['credit_limit']} ${current['currency']}' : 'غير مهيأ',
              style: Theme.of(context).textTheme.headlineSmall),
            if (configured && current['payment_term'] is Map) Text('شروط الدفع: ${current['payment_term']['name']}'),
            if (widget.row.company != null && configured) FilledButton.icon(onPressed: busy ? null : edit,
              icon: const Icon(Icons.edit_outlined), label: const Text('تعديل السقف')),
            if (!configured && widget.row.company != null) const Text('هيّئ شروط الدفع والائتمان أولًا من أودو.'),
          ]))),
      ])));
  }
}
