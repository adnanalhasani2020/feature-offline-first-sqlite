import '../ui/appearance.dart';
import 'work_page.dart';
import 'mobile_tools.dart' show ToolState;
import 'team_page.dart';
import 'mobile_invoice.dart';
import 'dart:async';
import 'dart:math' show Random;
import 'dart:io';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'data_editors.dart' show PersonalAddressPage;
import 'catalog_admin_panel.dart';
import 'stock_admin_panel.dart';
import '../setup/store_setup_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'statement_panel.dart';
import 'financial_documents_panel.dart';
import 'remote_catalog_panel.dart';
import 'quote_panel.dart';
import 'voucher_panel.dart';
import 'odoo_discuss.dart';
import 'odoo_bus.dart';
import 'chat_media.dart';
import 'bounded_image_picker.dart' show pickBoundedImage;
import 'conversation_info.dart';
import 'merchant_chat.dart';
import 'assistant_chat.dart';
import 'account_tools.dart';
import 'family_tools.dart';
import 'customer_services_page.dart';
import 'sale_history_page.dart';
import 'merchant_operations_page.dart';
import '../auth/identity_page.dart';
export '../auth/login_page.dart' show DiscussLogin;

part 'platform_home.dart';
part 'project_onboarding.dart';
part 'unified_inbox.dart';
part 'inbox_actions.dart';
part 'inbox_accounts.dart';

class Inbox extends StatefulWidget {
  final DiscussService service;
  final VoidCallback? onSignedOut;
  const Inbox({super.key, required this.service, this.onSignedOut});
  @override
  State<Inbox> createState() => _InboxState();
}
class _InboxState extends State<Inbox> with WidgetsBindingObserver {
  List<Conversation> rows = [];
  String search = '', filter = 'all';
  String? error;
  bool busy = false, more = true, leaving = false;
  int offset = 0;
  int destination = 0;
  final visitedTabs = <int>{0};
  final marketKey = GlobalKey<_MarketPanelState>();
  final projectsKey = GlobalKey<_ProjectOnboardingState>();
  bool get platform => widget.service is OdooDiscuss;
  bool get showingChats => !platform || destination == 3;
  late final _PlatformFavorites shortcuts;
  Future<List<_Workspace>>? workspaces;
  bool opening = false;
  final inboxKey = GlobalKey<_UnifiedInboxState>();
  bool foreground = true, live = false;
  Timer? fallback, debounce;
  StreamSubscription<BusEvent>? events;
  StreamSubscription<bool>? status;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final api = widget.service;
    shortcuts = _PlatformFavorites(api is OdooDiscuss ? api.navigationPreferenceKey : null);
    if (api is OdooDiscuss) {
      api.workspace = null;
      shortcuts.load();
      workspaces = fetchWorkspaces(api);
    }
    live = widget.service.busConnected;
    events = widget.service.busEvents.listen((event) {
      if (event.refresh) scheduleRefresh();
    });
    status = widget.service.busStatus.listen((connected) {
      if (mounted) setState(() => live = connected);
      if (connected) scheduleRefresh();
    });
    widget.service.resumeBus();
    fallback = Timer.periodic(const Duration(seconds: 30), (_) => scheduleRefresh());
    if(showingChats)refresh();
  }
  void scheduleRefresh() {
    if (!mounted || !showingChats || !foreground || leaving) return;
    debounce ??= Timer(const Duration(milliseconds: 700), () {
      debounce = null;
      if (!mounted || !showingChats || !foreground || ModalRoute.of(context)?.isCurrent != true) return;
      if (busy) {scheduleRefresh(); return;}
      // Do not silently discard pages the user explicitly loaded. Manual
      // refresh still refreshes the selected inbox when requested.
      if (platform && (offset > 50 || inboxKey.currentState?.search.isNotEmpty == true)) return;
      unawaited(refresh());
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) {widget.service.resumeBus(); scheduleRefresh();}
    else {debounce?.cancel(); debounce = null; widget.service.pauseBus();}
  }
  Future<void> refresh({bool append = false}) async {
    if (busy || leaving) return;
    setState(() {busy = true; error = null;});
    try {
      final data = await widget.service.conversations(offset: append ? offset : 0);
      if (!mounted) return;
      setState(() {
        rows = append ? {...{for (final r in rows) r.id: r}, ...{for (final r in data) r.id: r}}.values.toList() : data;
        offset = (append ? offset : 0) + data.length;
        more = data.length == 50;
      });
    } catch (e) {
      if (mounted) setState(() {error = e is ChatFailure ? e.message : 'تعذر تحميل المحادثات.';});
    } finally {if (mounted) setState(() => busy = false);}
  }
  Future<void> favorite(Conversation row) async {
    if (busy || leaving) return;
    setState(() {busy = true; error = null;});
    try {
      await widget.service.setFavorite(row.id, !row.favorite);
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تحديث المفضلة.');
      return;
    } finally {if (mounted) setState(() => busy = false);}
    if (mounted) await refresh();
  }
  Future<void> navigate(int index) async {
    if (!platform || leaving || opening || index == destination) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final firstVisit = !visitedTabs.contains(index);
    setState(() { destination = index; visitedTabs.add(index); });
    if (index == 1 || index == 4) reloadWorkspaces();
    if (index == 3 && firstVisit) await refresh();
  }
  Future<List<_Workspace>> fetchWorkspaces(OdooDiscuss api) {
    final result = api.workspaces();
    // The user may remain on a personal tab without a FutureBuilder attached.
    unawaited(result.then<void>((_) {}, onError: (Object _, StackTrace __) {}));
    return result;
  }
  void reloadWorkspaces() {
    if (!mounted || leaving || widget.service is! OdooDiscuss) return;
    final next = fetchWorkspaces(widget.service as OdooDiscuss);
    setState(() { workspaces = next; });
  }
  Future<void> openShortcut(_ScreenShortcut shortcut) async {
    final api = widget.service;
    if (api is! OdooDiscuss || leaving || opening) return;
    opening = true;
    try {
      if (shortcut.company != null) {
        final allowed = await api.workspaces();
        final match = allowed.where((w) => w.id == shortcut.company!.id).firstOrNull;
        if (match == null || (shortcut.company!.manager && !match.manager) ||
            (shortcut.requiresInvoice && !match.invoice)) {
          throw const ChatFailure('لم تعد هذه الشاشة متاحة لصلاحيات حسابك.');
        }
        api.workspace = match;
      } else {
        api.workspace = null;
      }
      if (!mounted || leaving) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => shortcut.page()));
    } catch (e) {
      if (mounted && !leaving) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e is ChatFailure ? e.message : 'تعذر فتح الشاشة. تحقق من الاتصال والصلاحيات.')));
    } finally {
      api.workspace = null;
      opening = false;
      if (mounted && !leaving) {
        if (showingChats) unawaited(refresh());
        if (shortcut.company != null || shortcut.id == 'invitations') reloadWorkspaces();
      }
    }
  }
  Future<void> logout() async {
    if (leaving) return;
    setState(() => leaving = true);
    try {await widget.service.logout();} catch (_) {widget.service.close();}
    if (!mounted) return;
    if (widget.onSignedOut != null) {
      widget.onSignedOut!();
    } else {
      Navigator.of(context).pop();
    }
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    fallback?.cancel(); debounce?.cancel();
    unawaited(events?.cancel()); unawaited(status?.cancel());
    shortcuts.dispose();
    widget.service.close(); super.dispose();
  }
  Future<void> newConversation() async {
    final created = await Navigator.of(context).push<Conversation>(MaterialPageRoute(
      builder: (_) => NewConversation(service: widget.service)));
    if (!mounted) return;
    await refresh();
    if (!mounted || created == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatThread(service: widget.service, conversation: created)));
    if (mounted) refresh();
  }
  @override
  Widget build(BuildContext context) {
    final visible = rows.where((r) => r.name.toLowerCase().contains(search.toLowerCase()) &&
      (filter == 'all' || (filter == 'unread' ? r.unread > 0 : filter == 'favorite' ? r.favorite : r.type == filter))).toList();
    final ordered = [...visible.where((r) => r.favorite), ...visible.where((r) => !r.favorite)];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: showingChats ? 6 : null,
        title: showingChats
          ? const FittedBox(fit: BoxFit.scaleDown, child: Text('المحادثات', maxLines: 1))
          : Text(_platformTabs[destination].label),
        actions: [
        if (showingChats) ...[
        if (platform) ...[
          IconButton(tooltip: 'بحث وتصفية', onPressed: () => inboxKey.currentState?.toggleSearch(),
            icon: const Icon(Icons.search)),
          IconButton(tooltip: 'محادثة جديدة', onPressed: leaving || busy ? null : newConversation,
            icon: const Icon(Icons.add_comment_outlined)),
        ],
        if (!platform) Tooltip(message: live ? 'الاتصال الفوري متاح' : 'التحديث الدوري', child: Icon(live ? Icons.sync : Icons.sync_disabled)),
        IconButton(onPressed: busy ? null : () {
          if (platform) { inboxKey.currentState?.refreshAll(); } else { refresh(); }
        }, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        ],
        if (!platform) IconButton(onPressed: leaving ? null : logout, tooltip: 'خروج', icon: const Icon(Icons.logout)),
        if (platform && !showingChats && destination != 0) IconButton(
          onPressed: leaving ? null : () {
            if (destination == 2) { marketKey.currentState?.refresh(); }
            else {
              reloadWorkspaces();
              if (destination == 1) projectsKey.currentState?.load();
            }
          }, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
      ]),
      drawer: platform ? _PlatformDrawer(state: this, api: widget.service as OdooDiscuss) : null,
      bottomNavigationBar: platform ? NavigationBar(
        selectedIndex: destination, onDestinationSelected: navigate,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: _platformTabs,
      ) : null,
      floatingActionButton: !showingChats || platform ? null
        : FloatingActionButton.extended(onPressed: leaving || busy ? null : newConversation,
            icon: const Icon(Icons.add_comment_outlined), label: const Text('محادثة جديدة')),
      body: platform ? IndexedStack(index: destination, children: [
        for (var i = 0; i < _platformTabs.length; i++)
          if (!visitedTabs.contains(i)) const SizedBox.shrink()
          else TickerMode(enabled: i == destination, child:
            i == 3 ? _UnifiedInbox(key: inboxKey, state: this, api: widget.service as OdooDiscuss)
            : i == 2 ? _MarketPanel(key: marketKey, state: this, api: widget.service as OdooDiscuss)
            : _PlatformPanel(key: ValueKey(i), destination: i, state: this, api: widget.service as OdooDiscuss)),
      ]) :
        SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: TextField(
          onChanged: (s) => setState(() => search = s),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث في المحادثات المحملة', border: OutlineInputBorder()))),
        SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final entry in const {'all':'الكل','favorite':'المفضلة','unread':'غير مقروء','chat':'فردية','group':'مجموعات','channel':'قنوات','om_social':'واتساب / التواصل'}.entries)
              Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(
                label: Text(entry.value), selected: filter == entry.key, onSelected: (_) => setState(() => filter = entry.key)))
          ])),
        if (busy) const LinearProgressIndicator(),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        Expanded(child: RefreshIndicator(onRefresh: () => refresh(), child: ListView(
          physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 80), children: [
            if (visible.isEmpty && !busy && error == null)
              const Padding(padding: EdgeInsets.all(24), child: Text('لا توجد محادثات مطابقة.')),
            for (final row in ordered) ListTile(
              leading: CircleAvatar(child: Icon(row.type == 'om_social' ? Icons.chat_outlined : row.type == 'chat' ? Icons.person : Icons.groups)),
              title: Text(row.name),
              subtitle: Text(row.type == 'om_social' ? 'صندوق التواصل الاجتماعي' : row.type == 'chat' ? 'محادثة فردية' : row.type == 'group' ? 'مجموعة' : 'قناة'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (row.unread > 0) Badge(label: Text(row.unread.toString())),
                IconButton(onPressed: busy || leaving ? null : () => favorite(row),
                  tooltip: row.favorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                  icon: Icon(row.favorite ? Icons.star : Icons.star_border))
              ]),
              onTap: leaving ? null : () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatThread(service: widget.service, conversation: row)));
                if (mounted) refresh();
              }),
            if (more && rows.isNotEmpty) TextButton(onPressed: busy ? null : () => refresh(append: true), child: const Text('تحميل المزيد')),
          ]))),
        if(widget.service is OdooDiscuss&&filter=='om_social')
          const Padding(padding:EdgeInsets.all(8),child:Text('تظهر القنوات المصرّح بها عند تفعيل إضافة التواصل.')),
      ])));
  }
}

class ChatThread extends StatefulWidget {
  final DiscussService service;
  final Conversation conversation;
  const ChatThread({super.key, required this.service, required this.conversation});
  @override
  State<ChatThread> createState() => _ChatThreadState();
}
class _ChatThreadState extends State<ChatThread> with WidgetsBindingObserver {
  final composer = TextEditingController();
  List<ChatMessage> rows = [];
  bool loading = false, sending = false, more = true, active = true;
  String? error;
  Timer? timer, busDebounce, typingStop, remoteExpiry;
  StreamSubscription<BusEvent>? threadEvents;
  StreamSubscription<bool>? threadStatus;
  final remoteTyping = <int, DateTime>{};
  bool typingSent = false;
  DateTime? lastTyping;
  ChatMessage? reply, editing;
  bool fileUncertain = false, textUncertain = false;
  int get channel => widget.conversation.id;
  bool get socialReadOnly => widget.conversation.type == 'om_social';
  @override
  void initState() {
    super.initState(); WidgetsBinding.instance.addObserver(this);
    threadEvents = widget.service.busEvents.listen(onBus);
    threadStatus = widget.service.busStatus.listen((connected) {
      if (!connected && mounted) setState(() {remoteTyping.clear(); typingSent = false;});
      if (connected) scheduleThreadRefresh();
    });
    load();
    timer = Timer.periodic(const Duration(seconds: 20), (_) => scheduleThreadRefresh());
    remoteExpiry = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || remoteTyping.isEmpty) return;
      final now = DateTime.now();
      if (remoteTyping.values.any((expires) => expires.isBefore(now))) {
        setState(() => remoteTyping.removeWhere((_, expires) => expires.isBefore(now)));
      }
    });
  }
  void onBus(BusEvent event) {
    if (!mounted || !active || ModalRoute.of(context)?.isCurrent != true) return;
    if (event.refresh) scheduleThreadRefresh();
    if (event.channel == channel && event.member != null && event.partner != null &&
        event.partner != widget.service.currentPartner && event.typing != null) {
      setState(() {
        if (event.typing == true) {
          remoteTyping[event.member!] = DateTime.now().add(const Duration(seconds: 8));
        } else {remoteTyping.remove(event.member);}
      });
    }
  }
  void scheduleThreadRefresh() {
    if (!mounted || !active || ModalRoute.of(context)?.isCurrent != true) return;
    busDebounce ??= Timer(const Duration(milliseconds: 600), () {
      busDebounce = null;
      if (!mounted || !active || ModalRoute.of(context)?.isCurrent != true) return;
      if (loading || sending) {scheduleThreadRefresh(); return;}
      if (rows.length <= 50) unawaited(load());
    });
  }
  Future<void> sendTyping(bool value) async {
    try {await widget.service.notifyTyping(channel, value);} catch (_) {}
  }
  void stopTyping() {
    typingStop?.cancel();
    if (!typingSent) return;
    typingSent = false;
    lastTyping = null;
    unawaited(sendTyping(false));
  }
  void composerChanged(String value) {
    if (!active || !widget.service.busConnected || editing != null || value.trim().isEmpty) {
      stopTyping(); return;
    }
    final now = DateTime.now();
    if (!typingSent || lastTyping == null || now.difference(lastTyping!).inSeconds >= 4) {
      typingSent = true; lastTyping = now; unawaited(sendTyping(true));
    }
    typingStop?.cancel();
    typingStop = Timer(const Duration(seconds: 5), stopTyping);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active && mounted) scheduleThreadRefresh();
    else {stopTyping(); if (mounted) setState(() => remoteTyping.clear());}
  }
  Future<void> load({bool older = false}) async {
    if (loading || sending) return;
    setState(() {loading = true; error = null;});
    try {
      final data = await widget.service.messages(channel, before: older && rows.isNotEmpty ? rows.last.id : null);
      if (!mounted) return;
      setState(() {
        rows = older ? [...rows, ...data.where((m) => !rows.any((r) => r.id == m.id))] : data;
        more = data.length == 50;
      });
      if (!older && data.isNotEmpty && active && ModalRoute.of(context)?.isCurrent == true) {
        try {await widget.service.markRead(channel, data.first.id);} catch (_) {}
      }
    } catch (e) {
      if (mounted) setState(() {error = e is ChatFailure ? e.message : 'تعذر تحميل الرسائل.';});
    } finally {if (mounted) setState(() => loading = false);}
  }
  Future<void> send() async {
    if (socialReadOnly || sending || loading || textUncertain || composer.text.trim().isEmpty) return;
    final draft = composer.text;
    stopTyping();
    setState(() {sending = true; error = null;});
    try {
      final target = editing;
      if (target != null) {
        await widget.service.edit(channel, target.id, draft);
      } else {
        await widget.service.send(channel, draft, replyTo: reply?.id);
      }
      if (mounted && composer.text == draft) {
        composer.clear();
        setState(() {reply = null; editing = null;});
      }
    } catch (e) {
      if (mounted) setState(() {
        textUncertain = true;
        error = e is ChatFailure ? e.message : 'تعذر تأكيد الإرسال. حدّث المحادثة قبل إعادة المحاولة.';
      });
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  Future<void> verifyTextSend() async {
    if (sending || loading || !textUncertain) return;
    await load();
    if (!mounted || error != null || !textUncertain) return;
    final decision = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('تحقق من الرسالة السابقة'),
      content: const Text('راجع المحادثة وتأكد من وصول الرسالة أو حفظ التعديل قبل المتابعة. لن تتم إعادة الإرسال تلقائياً.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(context, 'arrived'), child: const Text('وصلت الرسالة')),
        TextButton(onPressed: () => Navigator.pop(context, 'retry'), child: const Text('لم تصل؛ احتفظ بالنص')),
      ]));
    if (!mounted || decision == null) return;
    setState(() {
      textUncertain = false;
      if (decision == 'arrived') {composer.clear(); reply = null; editing = null;}
    });
  }
  Future<void> chooseFile() async {
    if (sending || loading || editing != null || fileUncertain) return;
    setState(() {sending = true; error = null;});
    bool attempted = false;
    try {
      final picked = await FilePicker.platform.pickFiles(allowMultiple: false, withData: false);
      if (!mounted || picked == null) return;
      final file = picked.files.single;
      if (file.size <= 0 || file.size > maxChatFileBytes || file.path == null) {
        throw const ChatFailure('اختر ملفاً صالحاً لا يتجاوز 8 ميجابايت.');
      }
      final approved = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: const Text('إرسال المرفق'),
        content: Text(file.name + '\n' + (file.size / 1024).toStringAsFixed(1) + ' KB'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إرسال الملف')),
        ]));
      if (!mounted || approved != true) return;
      final bytes = await boundedFile(File(file.path!).openRead());
      if (!mounted) return;
      attempted = true;
      await widget.service.sendFile(channel, file.name, bytes, caption: composer.text, replyTo: reply?.id);
      if (mounted) {
        composer.clear();
        setState(() => reply = null);
      }
    } catch (e) {
      if (mounted) setState(() {
        error = (e is ChatFailure ? e.message : 'تعذر إتمام إرسال الملف.') +
          (attempted ? ' تحقق من المحادثة قبل إعادة الإرسال.' : '');
        fileUncertain = attempted;
      });
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  Future<void> recordVoice() async {
    if (sending || loading || editing != null || fileUncertain) return;
    setState(() {sending = true; error = null;});
    bool attempted = false;
    try {
      final draft = await Navigator.of(context).push<VoiceDraft>(MaterialPageRoute(
        builder: (_) => const VoiceRecorderPage()));
      if (!mounted || draft == null) return;
      final approved = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: const Text('إرسال التسجيل الصوتي؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إرسال الصوت')),
        ]));
      if (!mounted || approved != true) return;
      attempted = true;
      await widget.service.sendFile(channel, 'voice_' + DateTime.now().millisecondsSinceEpoch.toString() + '.m4a',
        draft.bytes, caption: composer.text, replyTo: reply?.id);
      if (mounted) {composer.clear(); setState(() => reply = null);}
    } catch (e) {
      if (mounted) setState(() {
        error = e is ChatFailure ? e.message : 'تعذر إتمام إرسال الصوت.';
        fileUncertain = attempted;
      });
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  Future<void> reactTo(ChatMessage message, String emoji) async {
    if (loading || sending) return;
    setState(() {sending = true; error = null;});
    try {
      final mine = message.reactions.any((r) => r.emoji == emoji && r.mine);
      await widget.service.react(channel, message.id, emoji, !mine);
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تأكيد التفاعل.');
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  Future<void> chooseReaction(ChatMessage message) async {
    final emoji = await showModalBottomSheet<String>(context: context, builder: (context) =>
      SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Wrap(spacing: 8, children: [
        for (final item in chatEmojis) ChoiceChip(label: Text(item, style: const TextStyle(fontSize: 26)),
          selected: message.reactions.any((r) => r.emoji == item && r.mine),
          onSelected: (_) => Navigator.pop(context, item)),
      ]))));
    if (mounted && emoji != null) await reactTo(message, emoji);
  }
  Future<void> togglePin(ChatMessage message) async {
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(message.pinned ? 'إلغاء تثبيت الرسالة؟' : 'تثبيت الرسالة للجميع؟'),
      content: const Text('هذا التغيير يخص المحادثة المشتركة، وليس قائمة المفضلة الشخصية.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد')),
      ]));
    if (!mounted || ok != true || loading || sending) return;
    setState(() {sending = true; error = null;});
    try {await widget.service.setMessagePin(channel, message.id, !message.pinned);}
    catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تأكيد التثبيت.');
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  Future<void> showPins() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
      PinnedMessagesPage(service: widget.service, channel: channel)));
    if (mounted) load();
  }
  void chooseAction(String action, ChatMessage message) {
    if (sending || loading) return;
    if (action == 'reaction') {unawaited(chooseReaction(message)); return;}
    if (action == 'pin') {unawaited(togglePin(message)); return;}
    if (action == 'reply') {
      setState(() {reply = message; editing = null;});
    } else if (action == 'edit') {
      setState(() {editing = message; reply = null; composer.text = message.body;});
    } else if (action == 'remove') {
      removeMessage(message);
    }
  }
  Future<void> removeMessage(ChatMessage message) async {
    final accepted = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('حذف نص الرسالة؟'),
      content: const Text('سيزال محتوى رسالتك من المحادثة. لا يمكن استعادته من هذه الشاشة.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
      ]));
    if (!mounted || accepted != true || sending || loading) return;
    setState(() {sending = true; error = null;});
    try {
      await widget.service.remove(channel, message.id);
      if (mounted && editing?.id == message.id) {
        composer.clear();
        setState(() => editing = null);
      }
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تأكيد الحذف.');
      return;
    } finally {if (mounted) setState(() => sending = false);}
    if (mounted) load();
  }
  @override
  void dispose() {
    timer?.cancel(); busDebounce?.cancel(); remoteExpiry?.cancel(); stopTyping();
    unawaited(threadEvents?.cancel()); unawaited(threadStatus?.cancel());
    WidgetsBinding.instance.removeObserver(this); composer.dispose(); super.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.conversation.name),
      if (remoteTyping.isNotEmpty) const Text('يكتب الآن…', style: TextStyle(fontSize: 12)),
    ]), actions: [
      if (!socialReadOnly) IconButton(onPressed: sending ? null : () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConversationInfo(service: widget.service, conversation: widget.conversation)));
        if (mounted) load();
      }, tooltip: 'معلومات المحادثة', icon: const Icon(Icons.info_outline)),
      if (!socialReadOnly) IconButton(onPressed: sending ? null : showPins, tooltip: 'الرسائل المثبتة', icon: const Icon(Icons.push_pin_outlined)),
      IconButton(onPressed: sending ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AttachmentLibrary(service: widget.service, channel: channel))), tooltip: 'المرفقات', icon: const Icon(Icons.attach_file)),
      IconButton(onPressed: loading || sending ? null : () async {await load();}, tooltip: 'تحديث', icon: const Icon(Icons.refresh))
    ]),
    body: SafeArea(child: Column(children: [
      if (loading) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.all(8), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Expanded(child: ListView.builder(reverse: true, padding: const EdgeInsets.all(12),
        itemCount: rows.length + 1, itemBuilder: (context, index) {
          if (index == rows.length) return more && rows.isNotEmpty
            ? TextButton(onPressed: loading ? null : () => load(older: true), child: const Text('رسائل أقدم'))
            : const SizedBox.shrink();
          final m = rows[index];
          return Align(alignment: m.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: Container(margin: const EdgeInsets.symmetric(vertical: 4),
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
              padding: const EdgeInsets.all(12), decoration: BoxDecoration(
                color: m.mine ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(m.author.isEmpty ? 'رسالة' : m.author, style: Theme.of(context).textTheme.labelMedium)),
                  if (!socialReadOnly && m.type == 'comment' && (m.body.isNotEmpty || m.attachments > 0))
                    PopupMenuButton<String>(enabled: !sending && !loading && !textUncertain,
                      tooltip: 'خيارات الرسالة', onSelected: (action) => chooseAction(action, m),
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'reply', child: Text('رد')),
                        const PopupMenuItem(value: 'reaction', child: Text('تفاعل')),
                        PopupMenuItem(value: 'pin', child: Text(m.pinned ? 'إلغاء التثبيت' : 'تثبيت الرسالة')),
                        if (m.canEdit) const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                        if (m.canEdit) const PopupMenuItem(value: 'remove', child: Text('حذف')),
                      ]),
                ]),
                if (m.parentId != null) Text('رد على رسالة #' + m.parentId.toString(),
                  style: Theme.of(context).textTheme.labelSmall),
                SelectableText(m.body.isEmpty && m.attachments == 0 ? 'رسالة بلا محتوى' : m.body),
                if (m.attachments > 0) Text('مرفقات: ' + m.attachments.toString()),
                if (m.pinned) const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.push_pin, size: 14), Text(' مثبتة')]),
                if (m.reactions.isNotEmpty) Wrap(spacing: 4, children: [
                  for (final reaction in m.reactions)
                    ActionChip(label: Text(reaction.emoji + ' ' + reaction.count.toString()),
                      backgroundColor: reaction.mine ? Theme.of(context).colorScheme.secondaryContainer : null,
                      onPressed: socialReadOnly || sending || loading || !chatEmojis.contains(reaction.emoji) ? null : () => reactTo(m, reaction.emoji)),
                ]),
                Text(m.date, style: Theme.of(context).textTheme.labelSmall),
              ])));
        })),
      if (reply != null || editing != null)
        ListTile(dense: true,
          leading: Icon(editing != null ? Icons.edit : Icons.reply),
          title: Text(editing != null ? 'تعديل رسالتك' : 'رد على ' + (reply?.author ?? '')),
          subtitle: Text((editing ?? reply)!.body, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: IconButton(tooltip: 'إلغاء', onPressed: sending || textUncertain ? null : () {
            if (editing != null) composer.clear();
            setState(() {reply = null; editing = null;});
          }, icon: const Icon(Icons.close))),
      if (textUncertain) ListTile(
        title: const Text('لم يتأكد إرسال النص أو حفظ التعديل.'),
        subtitle: const Text('احتفظنا بالنص. تحقق قبل إعادة الإرسال.'),
        trailing: TextButton(onPressed: sending || loading ? null : verifyTextSend, child: const Text('تحقق'))),
      if (fileUncertain) ListTile(
        title: const Text('لم يتأكد إرسال المرفق.'),
        subtitle: const Text('راجع الرسائل أولاً لتجنب التكرار.'),
        trailing: TextButton(onPressed: sending || loading ? null : () async {
          await load();
          if (!mounted || error != null) return;
          final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
            title: const Text('هل تحققت من الرسائل؟'),
            content: const Text('فعّل إرسال الملفات مجدداً فقط بعد التأكد من عدم وصول المرفق السابق.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
              TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('تم التحقق')),
            ]));
          if (mounted && ok == true) setState(() => fileUncertain = false);
        }, child: const Text('تحقق'))),
      if (socialReadOnly)
        const Padding(padding: EdgeInsets.all(12), child: Text('عرض محادثات التواصل فقط. أرسل من أودو حتى يكتمل ربط مزوّد واتساب وحالات التسليم.')),
      if (!socialReadOnly) Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        IconButton(onPressed: sending || loading || editing != null || fileUncertain ? null : chooseFile,
          tooltip: 'إرفاق ملف', icon: const Icon(Icons.attach_file)),
        Expanded(child: TextField(controller: composer, onChanged: composerChanged, enabled: !sending && !textUncertain, minLines: 1, maxLines: 4,
          maxLength: 10000, decoration: const InputDecoration(hintText: 'اكتب رسالة…', counterText: '', border: OutlineInputBorder()))),
        IconButton(onPressed: sending || loading || editing != null || fileUncertain ? null : recordVoice,
          tooltip: 'تسجيل صوتي', icon: const Icon(Icons.mic_none)),
        IconButton.filled(onPressed: sending || loading || textUncertain ? null : send, tooltip: editing == null ? 'إرسال' : 'حفظ التعديل', icon: Icon(editing == null ? Icons.send : Icons.check)),
      ])),
    ])));
}

class NewConversation extends StatefulWidget {
  final DiscussService service;
  const NewConversation({super.key, required this.service});
  @override
  State<NewConversation> createState() => _NewConversationState();
}
class _NewConversationState extends State<NewConversation> {
  final query = TextEditingController(), name = TextEditingController();
  final selected = <int, ChatContact>{};
  List<ChatContact> contacts = [];
  bool group = false, searching = false, creating = false, uncertain = false;
  String? error;
  int generation = 0;
  Future<void> search() async {
    final token = ++generation;
    setState(() {searching = true; error = null; contacts = [];});
    try {
      final result = await widget.service.findContacts(query.text);
      if (mounted && generation == token) setState(() => contacts = result);
    } catch (e) {
      if (mounted && generation == token) setState(() => error = e is ChatFailure ? e.message : 'تعذر البحث.');
    } finally {
      if (mounted && generation == token) setState(() => searching = false);
    }
  }
  Future<void> create() async {
    if (creating || uncertain || selected.isEmpty || (group && name.text.trim().isEmpty)) return;
    setState(() {creating = true; error = null;});
    try {
      final result = await widget.service.createConversation(
        selected.values.toList(), groupName: group ? name.text : null);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) setState(() {
        error = (e is ChatFailure ? e.message : 'تعذر تأكيد الإنشاء.') + ' ارجع إلى القائمة وتحقق قبل إعادة المحاولة.';
        uncertain = true;
      });
    } finally {if (mounted) setState(() => creating = false);}
  }
  @override
  void dispose() {query.dispose(); name.dispose(); super.dispose();}
  @override
  Widget build(BuildContext context) => PopScope(canPop: !creating, child: Scaffold(
    appBar: AppBar(title: const Text('محادثة جديدة')),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: Column(children: [
        SegmentedButton<bool>(segments: const [
          ButtonSegment(value: false, label: Text('فردية'), icon: Icon(Icons.person)),
          ButtonSegment(value: true, label: Text('مجموعة'), icon: Icon(Icons.group)),
        ], selected: {group}, onSelectionChanged: creating || uncertain ? null : (values) {
          setState(() {group = values.single; selected.clear();});
        }),
        const SizedBox(height: 8),
        const Text('المرحلة الحالية: زملاء المؤسسة الداخلية فقط.'),
        if (group) TextField(controller: name, enabled: !creating && !uncertain,
          maxLength: 100, onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        Row(children: [
          Expanded(child: TextField(controller: query, enabled: !creating && !uncertain,
            maxLength: 80, decoration: const InputDecoration(labelText: 'اسم الزميل', counterText: ''),
            onSubmitted: (_) {if (!creating && !uncertain) search();})),
          IconButton(onPressed: creating || uncertain ? null : search, icon: const Icon(Icons.search), tooltip: 'بحث')
        ]),
        if (selected.isNotEmpty) Wrap(spacing: 4, children: [
          for (final c in selected.values) InputChip(label: Text(c.name),
            onDeleted: creating || uncertain ? null : () => setState(() => selected.remove(c.userId)))
        ]),
        if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ])),
      if (searching || creating) const LinearProgressIndicator(),
      Expanded(child: ListView(children: [
        for (final c in contacts) CheckboxListTile(title: Text(c.name),
          value: selected.containsKey(c.userId),
          onChanged: creating || uncertain ? null : (checked) => setState(() {
            if (checked == true) {
              if (!group) selected.clear();
              if (selected.length < 20) selected[c.userId] = c;
            } else {selected.remove(c.userId);}
          })),
      ])),
      Padding(padding: const EdgeInsets.all(12), child: FilledButton(
        onPressed: creating || uncertain || selected.isEmpty || (group && name.text.trim().isEmpty) ? null : create,
        child: Text(group ? 'إنشاء المجموعة' : 'فتح المحادثة'))),
    ]))));
}

class AttachmentLibrary extends StatefulWidget {
  final DiscussService service;
  final int channel;
  const AttachmentLibrary({super.key, required this.service, required this.channel});
  @override
  State<AttachmentLibrary> createState() => _AttachmentLibraryState();
}
class _AttachmentLibraryState extends State<AttachmentLibrary> {
  List<ChatAttachment> files = [];
  bool busy = false, more = true;
  String? error;
  @override
  void initState() {super.initState(); load();}
  Future<void> load({bool append = false}) async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      final result = await widget.service.attachments(widget.channel,
        before: append && files.isNotEmpty ? files.last.id : null);
      if (mounted) setState(() {
        files = append ? [...files, ...result.where((f) => !files.any((old) => old.id == f.id))] : result;
        more = result.length == 30;
      });
    } catch (e) {
      if (mounted) setState(() {files = []; more = false; error = e is ChatFailure ? e.message : 'تعذر تحميل المرفقات.';});
    } finally {if (mounted) setState(() => busy = false);}
  }
  Future<void> save(ChatAttachment file) async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      final bytes = await widget.service.downloadFile(widget.channel, file);
      if (!mounted) return;
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ المرفق', fileName: safeFileName(file.name), bytes: bytes);
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الملف')));
      }
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر حفظ المرفق.');
    } finally {if (mounted) setState(() => busy = false);}
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مرفقات المحادثة'), actions: [
      IconButton(onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh), tooltip: 'تحديث')
    ]),
    body: SafeArea(child: Column(children: [
      if (busy) const LinearProgressIndicator(),
      const Padding(padding: EdgeInsets.all(12), child: Text('يمكن تنزيل الملفات المصرح بها حتى 8 ميجابايت.')),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      Expanded(child: ListView(children: [
        if (files.isEmpty && !busy && error == null) const ListTile(title: Text('لا توجد مرفقات')),
        for (final file in files) ListTile(
          leading: Icon(canPreviewImage(file.mime) ? Icons.image_outlined : canPlayAudio(file.mime) ? Icons.audiotrack : Icons.insert_drive_file_outlined),
          onTap: busy || file.size > maxChatFileBytes || !(canPreviewImage(file.mime) || canPlayAudio(file.mime)) ? null : () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MediaPreviewPage(service: widget.service, channel: widget.channel, file: file)));
            if (mounted) load();
          },
          title: Text(file.name),
          subtitle: Text(file.mime + ' — ' + (file.size / 1024).toStringAsFixed(1) + ' KB'),
          trailing: IconButton(onPressed: busy || file.size > maxChatFileBytes ? null : () => save(file),
            tooltip: 'تنزيل المرفق', icon: const Icon(Icons.download))),
        if (more && files.isNotEmpty) TextButton(onPressed: busy ? null : () => load(append: true), child: const Text('تحميل المزيد')),
      ])),
    ])));
}

class PinnedMessagesPage extends StatefulWidget {
  final DiscussService service;
  final int channel;
  const PinnedMessagesPage({super.key, required this.service, required this.channel});
  @override
  State<PinnedMessagesPage> createState() => _PinnedMessagesPageState();
}
class _PinnedMessagesPageState extends State<PinnedMessagesPage> {
  List<ChatMessage> rows = [];
  bool busy = false;
  String? error;
  @override
  void initState() {super.initState(); load();}
  Future<void> load() async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      final result = await widget.service.pinnedMessages(widget.channel);
      if (mounted) setState(() => rows = result);
    } catch (e) {
      if (mounted) setState(() {rows = []; error = e is ChatFailure ? e.message : 'تعذر جلب الرسائل المثبتة.';});
    } finally {if (mounted) setState(() => busy = false);}
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الرسائل المثبتة'), actions: [
      IconButton(onPressed: busy ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))
    ]),
    body: SafeArea(child: Column(children: [
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      if (!busy && error == null && rows.isEmpty) const ListTile(title: Text('لا توجد رسائل مثبتة')),
      Expanded(child: ListView(children: [
        for (final m in rows) ListTile(leading: const Icon(Icons.push_pin),
          title: Text(m.author), subtitle: Text(m.body.isEmpty ? 'مرفق أو رسالة بلا نص' : m.body)),
      ])),
    ])));
}



class WorkHome extends StatefulWidget {
  final OdooDiscuss api;
  final VoidCallback logout;
  const WorkHome(this.api, this.logout, {super.key});

  @override
  State<WorkHome> createState() => _WorkHomeState();
}

class _WorkHomeState extends State<WorkHome> {
  late var choices = widget.api.workspaces();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: choices,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final rows = snapshot.data ?? const <({int id, String name, bool manager, bool invoice})>[];
      final api = widget.api;
      final selected = api.workspace;
      final active = selected==null?null:rows.where((row)=>row.id==selected.id&&row.manager==selected.manager&&row.invoice==selected.invoice).firstOrNull;
      if (selected != null && (snapshot.hasError || active==null)) {
        return SafeArea(child: Center(child: Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.lock_outline,size:36),const SizedBox(height:12),
          const Text('تعذر تأكيد صلاحيات جهة العمل',textAlign:TextAlign.center),
          const SizedBox(height:12),
          FilledButton.icon(onPressed:()=>setState(()=>choices=api.workspaces()),icon:const Icon(Icons.refresh),label:const Text('إعادة المحاولة')),
          TextButton(onPressed:()=>setState((){api.workspace=null;choices=api.workspaces();}),child:const Text('العودة لحسابي الشخصي')),
        ]))));
      }
      if(active!=null&&active!=selected)api.workspace=active;
      Future<void> switchAccount() async {
        final id = await showModalBottomSheet<int>(
          context: context, showDragHandle: true, useSafeArea: true, isScrollControlled: true,
          builder: (ctx) {
            Widget option(int id, String title, String role, IconData icon) {
              final selected = id == (active?.id ?? 0);
              return ListTile(
                leading: CircleAvatar(child: Icon(icon)),
                title: Text(title), subtitle: Text(role),
                selected: selected, selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
                trailing: selected ? const Icon(Icons.check_circle) : null,
                onTap: () => Navigator.pop(ctx, id),
              );
            }
            return SafeArea(child: ConstrainedBox(constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(ctx).height*.72),child:ListView(shrinkWrap: true, children: [
              const ListTile(title: Text('اختيار الحساب', style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold))),
              option(0, 'حسابي الشخصي', 'التسوق والدعوات', Icons.person_outline),
              for (final row in rows)
                option(row.id, row.name, row.manager ? 'إدارة' : 'موظف', Icons.storefront),
            ])));
          },
        );
        if (!mounted || id == null || id == (active?.id ?? 0)) return;
        setState(() {
          api.workspace = id == 0 ? null : rows.firstWhere((e) => e.id == id);
          choices = api.workspaces();
        });
      }

      final employee = active != null && !active.manager;
      return Column(children: [
        Material(color: const Color(0xff103e42), child: SafeArea(
          bottom: false,
          child: Row(children: [
            Expanded(child: InkWell(onTap: switchAccount, child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(active == null ? 'تبديل الحساب' : employee ? 'موظف' : 'إدارة',
                    style: const TextStyle(color: Color(0xffa9e4d3), fontSize: 12)),
                  Text(active?.name ?? 'حسابي الشخصي', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ])),
                const Icon(Icons.expand_more, color: Colors.white),
              ]),
            ))),
            if (active?.invoice == true)
              IconButton(color: Colors.white, tooltip: 'فاتورة بيع',
                icon: const Icon(Icons.receipt_long),
                onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => MobileInvoice(api)))),
            if (active == null)
              IconButton(color: Colors.white,tooltip:'خدماتي',icon:const Icon(Icons.apps_rounded),
                onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomerServicesPage(api)))),
            if (active == null)
              IconButton(color: Colors.white, tooltip: 'دعواتي ومهامي',
                icon: const Icon(Icons.groups_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => TeamPage(api, null, null)))),
            if (active != null && active.manager)
              IconButton(color: Colors.white, tooltip: 'مهام المشاريع',
                icon: const Icon(Icons.assignment_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => WorkPage(api, active.id, active.name)))),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.white),
              tooltip: 'خيارات الحساب',
              onSelected: (value) {
                if (value == 'team' && active != null && active.manager) {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => TeamPage(api, active.id, active.name)));
                } else if (value == 'identity') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>IdentityPage.forApi(api)));
                } else if (active==null&&value=='services') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomerServicesPage(api)));
                } else if (active!=null&&active.manager&&value=='operations') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>merchantOperations(api,active.id)));
                } else if (active!=null&&active.invoice&&value=='sale_history') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>SaleHistoryPage(api,active.id)));
                } else if (active==null&&value=='family') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>familyPage(api)));
                } else if (active==null&&value=='directory') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>storeDirectory(api)));
                } else if (active==null&&value=='accounts') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>accountRequests(api)));
                } else if (active==null&&value=='credit') {
                  Navigator.push(context,MaterialPageRoute(builder:(_)=>creditAccounts(api)));
                } else if (value == 'refresh') {
                  setState(() { choices = api.workspaces(); });
                } else if (value == 'logout') {
                  widget.logout();
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value:'identity',child:Text('حسابي وهويتي')),
                if(active==null)...const [
                  PopupMenuItem(value:'services',child:Text('خدماتي والتسوق والطلبات')),
                  PopupMenuItem(value:'directory',child:Text('دليل المتاجر')),
                  PopupMenuItem(value:'accounts',child:Text('طلبات حساباتي')),
                  PopupMenuItem(value:'family',child:Text('أسرتي')),
                  PopupMenuItem(value:'credit',child:Text('ائتماني')),
                ],
                if (active?.manager == true)
                  const PopupMenuItem(value:'operations',child:Text('إدارة العمليات')),
                if (active?.invoice == true)
                  const PopupMenuItem(value:'sale_history',child:Text('سجل فواتير البيع')),
                if (active?.manager == true)
                  const PopupMenuItem(value: 'team', child: Text('الدعوات الخارجية')),
                const PopupMenuItem(value: 'refresh', child: Text('تحديث جهات العمل')),
                const PopupMenuItem(value: 'logout', child: Text('تسجيل الخروج')),
              ],
            ),
          ]),
        )),
        if (snapshot.hasError) const Text('تعذر تحميل جهات العمل، حدّثها من خيارات الحساب'),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: true,
          child: active != null && !active.manager
            ? WorkPage(api, active.id, active.name, embedded: true, key: ValueKey(active.id))
            : MerchantChatDirectory(key: ValueKey(active?.id), service: api, onLogout: widget.logout))),
      ]);
    },
  );
}

