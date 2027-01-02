part of 'discuss_screens.dart';

// Dimensions, colors and timings follow NewProject36, Go1Activity / aaa2.
bool _night(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

class _SubscriberRoute<T> extends RawDialogRoute<T> {
  _SubscriberRoute(Widget child, this.reduced) : super(
    barrierDismissible: true, barrierLabel: 'إغلاق', barrierColor: Colors.black38,
    transitionDuration: Duration(milliseconds: reduced ? 0 : 500),
    transitionBuilder: (ctx, animation, secondary, page) => page,
    pageBuilder: (ctx, animation, secondary) {
      final curve = animation.drive(CurveTween(curve: Curves.decelerate));
      return SafeArea(child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Align(alignment: Alignment.topCenter, child: FadeTransition(opacity: curve,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -1), end: Offset.zero).animate(curve),
            child: Directionality(textDirection: TextDirection.rtl, child: child))))));
    },
  );
  final bool reduced;
  @override Duration get reverseTransitionDuration => Duration(milliseconds: reduced ? 0 : 350);
}

Future<T?> _fromTop<T>(BuildContext context, Widget child) =>
  Navigator.of(context, rootNavigator: true).push(_SubscriberRoute<T>(child, MediaQuery.disableAnimationsOf(context)));

Uint8List? _decodePhoto(String photo) {
  if (photo.isEmpty || photo.length > 65536) return null;
  try { return base64Decode(photo); } on FormatException { return null; }
}

class _SmartAvatar extends StatelessWidget {
  const _SmartAvatar({required this.row, this.size = 58, this.onTap,
    this.showUnread = true, this.photo, this.border = const Color(0xff2196f3), this.stroke = 2});
  final _InboxEntry row;
  final double size, stroke;
  final VoidCallback? onTap;
  final bool showUnread;
  final String? photo;
  final Color border;
  @override Widget build(BuildContext context) {
    final bytes = _decodePhoto(photo ?? row.photo);
    final colors = Theme.of(context).colorScheme;
    final fallback = ColoredBox(color: _night(context) ? colors.surfaceContainerHighest : const Color(0xffeef3f8),
      child: Center(child: Icon(row.icon, size: size * .52, color: row.accent(context))));
    return Semantics(button: onTap != null, label: 'معلومات ${row.name}',
      key: onTap != null ? ValueKey('inbox-profile-${row.key}') : null,
      child: InkWell(onTap: onTap, customBorder: const CircleBorder(),
        child: SizedBox.square(dimension: size, child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            shape: BoxShape.circle, border: Border.all(color: border, width: stroke)),
            child: Padding(padding: EdgeInsets.all(stroke), child: ClipOval(child: bytes == null ? fallback :
              Image.memory(bytes, fit: BoxFit.cover, cacheWidth: 160, errorBuilder: (_, __, ___) => fallback))))),
          if (showUnread && row.presence == 'online') Positioned(right: 1, bottom: 1,
            child: Container(width: 14, height: 14, decoration: BoxDecoration(color: const Color(0xff23b86c),
              shape: BoxShape.circle, border: Border.all(color: colors.surface, width: 2)))),
          if (showUnread && (row.unread ?? 0) > 0) Positioned(left: -2, top: -2,
            child: Badge(backgroundColor: colors.primary, textColor: colors.onPrimary,
              label: Text(row.unread! > 99 ? '99+' : '${row.unread}', textDirection: TextDirection.ltr))),
        ]))));
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({super.key, required this.row, required this.api, required this.onOpen,
    required this.onProfile, required this.onActions, required this.toggle, required this.expanded,
    required this.openMember, this.addChild, this.highlighted = false, this.actionBusy = false, this.onFavorite});
  final _InboxEntry row;
  final OdooDiscuss api;
  final VoidCallback onOpen, onProfile, toggle;
  final ValueChanged<BuildContext> onActions;
  final ValueChanged<_InboxEntry> openMember;
  final bool highlighted, actionBusy, expanded;
  final VoidCallback? onFavorite, addChild;
  @override Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = _night(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final date = _chatDate(context, row.lastDate);
    final seen = _chatDate(context, row.lastSeen);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final status = row.presence == 'online' ? 'متصل الآن' : seen.isNotEmpty ? 'آخر ظهور $seen' : '';
    final subtitle = row.kind == 'agent' ? row.role : [
      row.reference, if (status.isNotEmpty) status,
      if (row.detail.isNotEmpty && row.detail != row.name) row.detail,
    ].join(' · ');
    final card = Material(elevation: 3, borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias, color: highlighted ? colors.primaryContainer : dark ? colors.surfaceContainer : Colors.white,
      shadowColor: Colors.black26, surfaceTintColor: Colors.transparent,
      child: Padding(padding: const EdgeInsets.fromLTRB(7, 7, 7, 5), child: Column(children: [
        Row(textDirection: TextDirection.rtl, children: [
          Builder(builder: (anchor) => Tooltip(
            message: row.expandable ? 'الحسابات الفرعية، اضغط مطولاً للإجراءات' : 'إجراءات ${row.name}',
            child: Material(color: dark ? colors.surfaceContainerHighest : const Color(0xffeef3f8),
              shape: const CircleBorder(), child: InkWell(
                key: ValueKey('inbox-actions-${row.key}'), customBorder: const CircleBorder(),
                onTap: actionBusy ? null : row.expandable ? toggle : () => onActions(anchor),
                onLongPress: actionBusy ? null : () => onActions(anchor),
                child: SizedBox.square(dimension: 58, child: Center(child: actionBusy
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : AnimatedRotation(turns: expanded ? .5 : 0,
                      duration: Duration(milliseconds: reduced ? 0 : 250),
                      child: Icon(Icons.keyboard_double_arrow_down_rounded, size: 50,
                        color: dark ? colors.onSurface : const Color(0xff555555))))))))),
          Expanded(child: InkWell(onTap: onOpen, onLongPress: onFavorite,
            child: Padding(padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12, vertical: 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(row.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
                      color: dark ? colors.onSurface : const Color(0xff222222)))),
                  if (row.native?.favorite == true) const Icon(Icons.star_rounded, color: Color(0xffd69d2f), size: 15),
                ]),
                const SizedBox(height: 3),
                Text(subtitle, maxLines: status.isNotEmpty && row.detail.isNotEmpty ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13,
                  color: dark ? colors.onSurfaceVariant : const Color(0xff686868))),
                if (row.lastText.isNotEmpty || date.isNotEmpty)
                  LayoutBuilder(builder: (ctx, bounds) => Row(children: [
                    if (row.lastText.isNotEmpty) Expanded(child: Text(row.lastText,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant,
                        fontWeight: (row.unread ?? 0) > 0 ? FontWeight.bold : FontWeight.normal))),
                    if (date.isNotEmpty) ...[
                      if (row.lastText.isNotEmpty) const SizedBox(width: 6),
                      ConstrainedBox(constraints: BoxConstraints(
                        maxWidth: bounds.maxWidth * (row.lastText.isEmpty ? 1.0 : .42)),
                        child: Tooltip(message: date, child: FittedBox(fit: BoxFit.scaleDown,
                          child: Text(_chatDate(ctx, row.lastDate, compact: true), maxLines: 1,
                            style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant))))),
                    ],
                  ])),
              ])))),
          _SmartAvatar(row: row, onTap: onProfile),
        ]),
        const SizedBox(height: 2),
        Divider(height: 1, thickness: 1, color: dark ? colors.outlineVariant : const Color(0xffeeeeee)),
      ])));
    return Directionality(textDirection: TextDirection.rtl, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Column(children: [
        // Continue the inset panel behind the rounded lower corners.
        Stack(children: [
          if (expanded) Positioned(left: 10, right: 10, bottom: 0, height: 24,
            child: ColoredBox(color: dark ? colors.surfaceContainerLow : const Color(0xfff8f9fa))),
          card,
        ]),
        AnimatedSwitcher(duration: Duration(milliseconds: reduced ? 0 : 200),
          transitionBuilder: (child, a) => SizeTransition(sizeFactor: a, axisAlignment: -1,
            child: FadeTransition(opacity: a, child: child)),
          child: !expanded ? const SizedBox.shrink() : _SubAccounts(
            row: row, api: api, openMember: openMember, addChild: addChild, actions: onActions)),
      ])));
  }
}

class _SubAccounts extends StatefulWidget {
  const _SubAccounts({required this.row, required this.api, required this.actions,
    required this.openMember, this.addChild});
  final _InboxEntry row;
  final OdooDiscuss api;
  final VoidCallback? addChild;
  final ValueChanged<BuildContext> actions;
  final ValueChanged<_InboxEntry> openMember;
  @override State<_SubAccounts> createState() => _SubAccountsState();
}

class _SubAccountsState extends State<_SubAccounts> {
  late Future<Map> details = load();
  Future<Map> load() => widget.api.inboxProfile(widget.row.kind, widget.row.id, company: widget.row.company);
  @override Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = _night(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final edge = BorderSide(color: dark ? colors.outlineVariant : const Color(0xffe0e0e0));
    return AnimatedSize(alignment: Alignment.topCenter, curve: Curves.easeOut,
      duration: Duration(milliseconds: reduced ? 0 : 250),
      child: Container(width: double.infinity, margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.fromLTRB(5, 5, 5, 6),
      decoration: BoxDecoration(color: dark ? colors.surfaceContainerLow : const Color(0xfff8f9fa),
        border: Border(left: edge, bottom: edge, right: edge),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14))),
      child: Column(children: [
        FutureBuilder<Map>(future: details, builder: (ctx, snap) {
          if (snap.hasError) return TextButton(onPressed: () => setState(() { details = load(); }),
            child: const Text('تعذر التحميل، إعادة المحاولة'));
          if (!snap.hasData) return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator());
          final list = snap.data!['children'];
          if (list is! List) return const Text('غير متاح لهذا الحساب');
          if (list.isEmpty) return const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد حسابات فرعية مرتبطة'));
          return ClipRect(child: Column(children: [
            for (final (i, item) in list.whereType<Map>().indexed)
              if (item['name'] is String) _child(item, i, reduced, dark, colors),
          ]));
        }),
        Wrap(alignment: WrapAlignment.center, children: [
          Builder(builder: (ctx) => TextButton.icon(onPressed: () => widget.actions(ctx),
            icon: const Icon(Icons.more_horiz), label: const Text('الإجراءات'))),
          if (widget.addChild != null) TextButton.icon(onPressed: widget.addChild,
            icon: const Icon(Icons.person_add_alt), label: const Text('حساب فرعي')),
        ]),
      ])));
  }

  Widget _child(Map item, int i, bool reduced, bool dark, ColorScheme colors) {
    final member = item['membership'];
    final mayChat = widget.row.kind == 'family' && widget.row.familyId != null && member is int && member > 0;
    final entry = _InboxEntry(mayChat ? member : 0, mayChat ? 'family' : 'contact', item['name'] as String,
      familyId: widget.row.familyId, number: item['number']?.toString() ?? '',
      photo: item['photo'] is String ? item['photo'] as String : '');
    final delay = i.clamp(0, 6) * 82;
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: reduced ? 0 : 550 + delay.toInt()), tween: Tween(begin: 0, end: 1),
      builder: (_, t, child) {
        final p = ((t * (550 + delay) - delay) / 550).clamp(0.0, 1.0).toDouble();
        final left = 1 - p;
        return Opacity(opacity: p, child: FractionalTranslation(
          translation: Offset(0, -3 * left * left * (1.8 * left - .8)), child: child));
      },
      child: Padding(padding: const EdgeInsets.fromLTRB(1, 4, 1, 5), child: Material(
        elevation: 2, shadowColor: Colors.black26, clipBehavior: Clip.antiAlias, color: dark ? colors.surfaceContainerHigh : Colors.white, borderRadius: BorderRadius.circular(9),
        child: InkWell(onTap: mayChat ? () => widget.openMember(entry) : null,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9), child: Row(children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: _SmartAvatar(row: entry,
              size: 45, stroke: 1.5, border: const Color(0xff008dcd), showUnread: false)),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(entry.name, style: TextStyle(fontSize: 14, color: dark ? colors.onSurface : const Color(0xff424242))),
              if (entry.number.isNotEmpty) Text(entry.number, style: TextStyle(fontSize: 12, color: dark ? colors.onSurfaceVariant : const Color(0xff757575))),
            ])),
          ]))))));
  }
}

class _AccountPreview extends StatefulWidget {
  const _AccountPreview({required this.entry, required this.api});
  final _InboxEntry entry;
  final OdooDiscuss api;
  @override State<_AccountPreview> createState() => _AccountPreviewState();
}

class _AccountPreviewState extends State<_AccountPreview> {
  late Future<Map> result = load();
  bool expanded = false;
  Future<Map> load() async {
    final row = widget.entry;
    if (row.kind == 'agent') return {};
    return widget.api.inboxProfile(row.native == null ? row.kind : 'native', row.id, company: row.company);
  }

  @override Widget build(BuildContext context) {
    final row = widget.entry;
    final colors = Theme.of(context).colorScheme;
    final dark = _night(context);
    final commercial = row.kind == 'customer' || row.kind == 'merchant';
    final labelColor = dark ? colors.onSurfaceVariant : const Color(0xff334155);
    return Padding(padding: const EdgeInsets.symmetric(vertical: 16),
      child: FractionallySizedBox(widthFactor: .92, child: Material(
        key: const ValueKey('subscriber-profile'), elevation: 24, shadowColor: Colors.black26,
        surfaceTintColor: Colors.transparent, color: dark ? colors.surfaceContainer : Colors.white,
        clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: dark ? colors.outlineVariant : const Color(0xffe2e8f0))),
        child: FutureBuilder<Map>(future: result, builder: (ctx, snap) {
          final data = snap.data ?? const {};
          String value(String key) => data[key] == null || data[key].toString().isEmpty ? 'غير متاح' : data[key].toString();
          String amount(String key) {
            final n = data[key];
            return n is num && n.isFinite
              ? '${n.toStringAsFixed(n == n.roundToDouble() ? 0 : 2)} ${data['currency'] ?? ''}'.trim()
              : 'غير متاح';
          }
          final net = data['net_receivable'];
          final children = data['children'];
          final status = data['presence'] ?? row.presence;
          final lastSeen = _chatDate(context, data['last_seen']?.toString() ?? row.lastSeen);
          final compact = MediaQuery.sizeOf(ctx).width < 350;
          final currency = data['currency']?.toString().trim() ?? '';
          final splitCurrency = currency.isNotEmpty && (compact ||
            MediaQuery.textScalerOf(ctx).scale(15) > 16 ||
            ['gross_receivable', 'net_receivable', 'unapplied_credit'].any((k) => amount(k).length > 9));
          Widget field(String title, String text, {bool numeric = false}) {
            final ltr = numeric && text != 'غير متاح';
            final valueText = Text(text, textAlign: TextAlign.left,
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold,
                color: dark ? colors.onSurface : const Color(0xff0f172a)));
            final heading = Text('$title:', style: TextStyle(fontSize: 14, color: labelColor));
            return Padding(padding: const EdgeInsets.symmetric(vertical: 8),
              child: ltr && text.length > 11 && (compact || MediaQuery.textScalerOf(ctx).scale(14) > 16)
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [heading, valueText])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: heading), const SizedBox(width: 8),
                    Expanded(child: valueText),
                  ]));
          }
          Widget balance(String title, String fieldName, Color color, {bool featured = false}) {
            final formatted = amount(fieldName);
            final separate = splitCurrency && data[fieldName] is num && formatted.endsWith(' $currency');
            final digits = separate ? formatted.substring(0, formatted.length - currency.length - 1) : formatted;
            final tint = dark ? Color.lerp(color, Colors.white, .42)! : color;
            return Expanded(child: Container(
              decoration: featured ? BoxDecoration(border: Border.all(color: tint, width: 1.5),
                color: dark ? colors.surface : const Color(0xfff8fafc), borderRadius: BorderRadius.circular(16)) : null,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: labelColor)),
                const SizedBox(height: 6),
                FittedBox(fit: BoxFit.scaleDown, child: Text(digits, maxLines: 1,
                  textDirection: data[fieldName] is num ? TextDirection.ltr : TextDirection.rtl,
                  style: TextStyle(color: tint, fontSize: featured ? 19 : 15, fontWeight: FontWeight.bold))),
                if (separate) Text(currency, textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: tint, fontWeight: FontWeight.w600)),
              ])));
          }
          return SingleChildScrollView(key: const ValueKey('subscriber-scroll'),
            padding: EdgeInsets.fromLTRB(compact ? 12 : 20, 24, compact ? 12 : 20, 16),
            child: AnimatedSize(alignment: Alignment.topCenter, curve: Curves.easeOut,
              duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(ctx) ? 0 : 220),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                _SmartAvatar(row: row, size: compact ? 64 : 86,
                  border: const Color(0xffcbd5e1), stroke: 2.5, showUnread: false, photo: data['photo'] as String?),
                SizedBox(width: compact ? 8 : 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(data['name']?.toString() ?? row.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold,
                    color: dark ? colors.onSurface : const Color(0xff020617))),
                  const SizedBox(height: 4),
                  Text(row.id == 0 ? row.role : 'حساب رقم: ${data['number'] ?? row.reference}',
                    style: TextStyle(fontSize: 14, color: labelColor)),
                ])),
                IconButton(tooltip: 'إغلاق المعلومات', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
              ]),
              if (snap.connectionState == ConnectionState.waiting) const LinearProgressIndicator(),
              if (snap.hasError) TextButton(onPressed: () => setState(() => result = load()),
                child: const Text('تعذر تحميل المعلومات، إعادة المحاولة')),
              if (snap.hasData) ...[
                if (commercial) Padding(padding: const EdgeInsets.only(top: 24, bottom: 20), child: Row(children: [
                  balance(row.kind == 'customer' ? 'مدين (عليه)' : 'المستحق عليّ', 'gross_receivable', const Color(0xffdc2626)),
                  balance('الفارق', 'net_receivable', net is num && net < 0 ? const Color(0xffbe123c) : const Color(0xff0369a1), featured: true),
                  balance(row.kind == 'customer' ? 'دائن (له)' : 'رصيدي الدائن', 'unapplied_credit', const Color(0xff059669)),
                ])),
                if (!commercial) const SizedBox(height: 16),
                Divider(indent: 16, endIndent: 16, height: 17, thickness: 1.5,
                  color: dark ? colors.outlineVariant : const Color(0xffcbd5e1)),
                if (children is List) field(row.kind == 'family' ? 'أفراد الأسرة' : 'الحسابات الفرعية', '${children.length}'),
                if (commercial) field('سقف الحساب', amount('credit_limit'), numeric: true),
                if (data['joined'] != null) field('تاريخ الانضمام', value('joined'), numeric: true),
                if (row.kind != 'agent') field('رقم الجوال', value('phone'), numeric: true),
                if (commercial || row.kind == 'contact') field('العنوان', value('address')),
                if (row.kind == 'supplier') field('المدينة', value('city')),
                if (row.kind == 'family') ...[
                  field('الأسرة', value('family')),
                  field('دور الحساب', data['role'] == 'owner' ? 'رب أسرة' : data['role'] == 'member' ? 'فرد من الأسرة' : 'غير متاح'),
                ],
              ],
              if (expanded) ...[
                field('نوع العلاقة', row.role),
                if (row.detail.isNotEmpty) field('الجهة', row.detail),
                if (row.kind != 'agent') field('آخر ظهور', status == 'online' ? 'الآن' : lastSeen.isEmpty ? 'غير متاح' : lastSeen),
                if (row.lastDate.isNotEmpty) field('آخر رسالة', _chatDate(ctx, row.lastDate)),
                if (commercial && snap.hasData) ...[
                  field('آخر طلب', data['last_order'] is Map
                    ? "${data['last_order']['number']} · ${data['last_order']['total']} ${data['last_order']['currency'] ?? ''}" : 'غير متاح'),
                  field('آخر دفعة', data['last_payment'] is Map
                    ? "${data['last_payment']['amount']} ${data['last_payment']['currency'] ?? ''} · ${data['last_payment']['date'] ?? ''}" : 'غير متاح'),
                  if (net is num && data['credit_limit'] is num && data['credit_limit'] > 0)
                    LinearProgressIndicator(value: (net / (data['credit_limit'] as num)).clamp(0, 1).toDouble()),
                ],
                if (row.kind != 'contact' && row.kind != 'supplier') FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'chat'), child: const Text('فتح المحادثة')),
                if (row.kind == 'supplier') FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'purchase'), child: const Text('مستندات المورد')),
              ],
              TextButton.icon(key: const ValueKey('inbox-expand-profile'), onPressed: () => setState(() => expanded = !expanded),
                icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                label: Text(expanded ? 'طي المعلومات' : 'توسيع المعلومات')),
              Center(child: Container(width: 40, height: 4.5, decoration: BoxDecoration(
                color: const Color(0xff94a3b8), borderRadius: BorderRadius.circular(3)))),
            ])));
        }))));
  }
}

class _NewSubscriber extends StatefulWidget {
  const _NewSubscriber({required this.api, required this.stores, this.parent});
  final OdooDiscuss api;
  final List<_Workspace> stores;
  final _InboxEntry? parent;
  @override State<_NewSubscriber> createState() => _NewSubscriberState();
}

class _NewSubscriberState extends State<_NewSubscriber> {
  late _Workspace store = widget.stores.first;
  final name = TextEditingController(), number = TextEditingController(), phone = TextEditingController(),
    address = TextEditingController(), identifier = TextEditingController();
  bool invite = false, busy = false;
  Uint8List? photo;
  String? error;
  @override void dispose() {
    for (final field in [name, number, phone, address, identifier]) { field.dispose(); }
    super.dispose();
  }

  Future<void> choosePhoto() async {
    try {
      final bytes = await pickBoundedImage();
      if (!mounted || bytes == null) return;
      if (bytes.length > 2 * 1024 * 1024) throw const FormatException();
      setState(() { photo = bytes; error = null; });
    } catch (_) {
      if (mounted) setState(() => error = 'اختر صورة JPG أو PNG حتى ٢ ميجابايت');
    }
  }

  Future<void> save() async {
    if (busy) return;
    if (invite ? identifier.text.trim().isEmpty : name.text.trim().isEmpty) {
      setState(() => error = invite ? 'أدخل رقم المنصة أو الجوال الموثق' : 'أدخل اسم العميل');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      String message;
      if (invite) {
        message = await widget.api.inviteInboxCustomer(store.id, identifier.text.trim());
      } else {
        await widget.api.createInboxCustomer(store.id, name: name.text.trim(), phone: phone.text.trim(),
          number: number.text.trim(), address: address.text.trim(), parent: widget.parent?.id,
          photo: photo == null ? null : base64Encode(photo!));
        message = widget.parent == null ? 'حُفظ العميل في ${store.name}' : 'حُفظ الحساب الفرعي';
      }
      if (mounted) Navigator.pop(context, message);
    } catch (e) {
      if (mounted) setState(() {
        busy = false;
        error = e is ChatFailure ? e.message : 'تعذر تأكيد العملية. راجع حسابات المتجر.';
      });
    }
  }

  @override Widget build(BuildContext context) {
    final dark = _night(context);
    final compact = MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(16) > 18;
    Widget input(String title, TextEditingController controller, int limit, {bool tel = false}) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(
        controller: controller, maxLength: limit, textInputAction: TextInputAction.next,
        textDirection: tel ? TextDirection.ltr : TextDirection.rtl,
        textAlign: TextAlign.right, keyboardType: tel ? TextInputType.phone : TextInputType.text,
        decoration: InputDecoration(labelText: title, counterText: '', border: const OutlineInputBorder())));
    return PopScope(canPop: !busy, child: Material(
      color: dark ? Theme.of(context).colorScheme.surfaceContainer : Colors.white,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)), clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: AbsorbPointer(absorbing: busy, child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.parent == null ? 'إضافة مشترك جديد' : 'حساب فرعي · ${widget.parent!.name}',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold,
              color: dark ? Colors.white : const Color(0xff1e293b))),
          if (widget.stores.length > 1) DropdownButton<_Workspace>(value: store, isExpanded: true,
            items: [for (final w in widget.stores) DropdownMenuItem(value: w,
              child: Text('التاجر: ${w.name}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) { if (v != null) setState(() => store = v); })
          else Text('التاجر: ${store.name}', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (invite) input('رقم الجوال الموثق أو رقم المنصة', identifier, 40)
          else ...[
            Row(children: [
              IconButton(tooltip: 'اختر صورة العميل', onPressed: choosePhoto,
                icon: CircleAvatar(radius: 40, backgroundImage: photo == null ? null : ResizeImage(MemoryImage(photo!), width: 180),
                  child: photo == null ? const Icon(Icons.add_a_photo_outlined) : null)),
              const SizedBox(width: 10),
              Expanded(child: Column(children: [input('الاسم الكامل', name, 150),
                if (!compact) input('رقم الحساب (اختياري)', number, 40)])),
            ]),
            if (compact) input('رقم الحساب (اختياري)', number, 40),
            LayoutBuilder(builder: (ctx, bounds) => compact || bounds.maxWidth < 320
              ? Column(children: [input('العنوان', address, 200), input('رقم الجوال', phone, 40, tel: true)])
              : Row(children: [Expanded(child: input('العنوان', address, 200)), const SizedBox(width: 8),
                Expanded(child: input('رقم الجوال', phone, 40, tel: true))])),
          ],
          if (widget.parent == null) CheckboxListTile(contentPadding: EdgeInsets.zero, value: invite,
            title: const Text('دعوة حساب موجود في المنصة'), onChanged: (v) => setState(() {
              invite = v ?? false; error = null;
            })),
          if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xff3b82f6),
            foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)), onPressed: save,
            child: Text(busy ? 'جارٍ الحفظ…' : invite ? 'إرسال الدعوة' : 'حفظ البيانات')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ])))));
  }
}
