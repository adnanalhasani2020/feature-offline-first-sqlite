import 'package:flutter/material.dart';
import '../chat/odoo_discuss.dart';
import '../chat/discuss_screens.dart' show Inbox;
import 'account_layout.dart';
import 'session_store.dart';
import 'signup_page.dart';
import 'phone_signup.dart' show internationalNumber;

class DiscussLogin extends StatefulWidget {
  final LoginStore store;
  const DiscussLogin({super.key, this.store = const DeviceLoginStore()});
  @override
  State<DiscussLogin> createState() => _DiscussLoginState();
}

class _DiscussLoginState extends State<DiscussLogin> {
  final server = TextEditingController(), db = TextEditingController(),
      login = TextEditingController(), password = TextEditingController();
  OdooDiscuss? active, pending;
  bool busy = false, restoring = true, remember = true, retry = false;
  String? error, notice;
  bool storageFailed = false;

  @override
  void initState() {
    super.initState();
    restore();
  }

  OdooDiscuss service() {
    final client = OdooDiscuss(server.text);
    client.onStorageFailure = () {
      storageFailed = true;
      if (mounted && active == client) warnStorage();
    };
    client.onSessionEnded = () {
      if (mounted && active == client) signedOut(expired: true);
    };
    pending = client;
    return client;
  }

  void warnStorage() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('تعذّر تحديث الجلسة المحفوظة على هذا الجهاز. راجع تسجيل الدخول عند فتح التطبيق.')));
  }

  void enter(OdooDiscuss client) {
    if (!mounted) {client.close(); return;}
    pending = null;
    password.clear();
    login.clear();
    setState(() {
      active = client;
      busy = restoring = retry = false;
      error = notice = null;
    });
    if (storageFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {if (mounted) warnStorage();});
    }
  }

  void signedOut({bool expired = false}) {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      active = null;
      error = expired ? const SessionEnded().message : null;
      notice = storageFailed ? 'تعذّر تحديث تخزين الجلسة. تحقّق من الجهاز قبل مشاركته.' : null;
      storageFailed = false;
    });
  }

  Future<void> restore() async {
    setState(() {restoring = true; error = null; retry = false;});
    SavedSession? saved;
    try {
      // A missing or unresponsive platform keystore must not trap the user on startup.
      saved = await widget.store.read().timeout(const Duration(seconds: 6));
      if (!mounted || saved == null) return;
      server.text = saved.server;
      db.text = saved.database;
      final client = service();
      await client.restore(saved, widget.store);
      enter(client);
    } on SessionEnded {
      error = const SessionEnded().message;
    } catch (_) {
      if (saved == null) {
        remember = false;
        error = 'التخزين الآمن غير متاح حاليًا. يمكنك الدخول دون حفظ الجلسة.';
      } else {
        retry = true;
        error = 'تعذّر الاتصال للتحقّق من جلستك. تأكّد من تشغيل أودو ثم أعد المحاولة.';
      }
    } finally {
      pending?.close();
      pending = null;
      if (mounted) setState(() => restoring = false);
    }
  }

  Future<void> forget() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.store.clear();
      retry = false;
      error = null;
    } catch (_) {
      error = 'تعذّر مسح الجلسة المحفوظة. أعد المحاولة.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool connectionReady() {
    try {
      validatedOrigin(server.text);
      if (db.text.trim().isEmpty) throw const ChatFailure('أدخل اسم قاعدة البيانات.');
      return true;
    } on ChatFailure catch (e) {
      setState(() => error = e.message);
      return false;
    }
  }

  Future<void> connect() async {
    if (busy || !connectionReady()) return;
    FocusScope.of(context).unfocus();
    var name = login.text.trim();
    if (name.isEmpty || password.text.isEmpty) {
      setState(() => error = 'أدخل اسم الدخول وكلمة المرور.');
      return;
    }
    if (name.startsWith('+') || name.startsWith('00')) {
      try {name = internationalNumber(name);} on ChatFailure { /* Keep non-phone logins intact. */ }
    }
    setState(() {busy = true; error = notice = null;});
    try {
      final client = service();
      await client.login(db.text.trim(), name, password.text);
      if (!mounted) return;
      password.clear();
      if (remember) await client.rememberWith(widget.store);
      enter(client);
    } catch (e) {
      error = e is ChatFailure ? e.message : 'تعذّر تسجيل الدخول. راجع بيانات الاتصال.';
    } finally {
      pending?.close();
      pending = null;
      if (mounted) setState(() {busy = false; password.clear();});
    }
  }

  Future<void> register() async {
    if (busy || !connectionReady()) return;
    password.clear();
    setState(() => error = notice = null);
    final phone = await Navigator.push<String>(context, MaterialPageRoute(
      builder: (_) => SignupPage(server: server.text.trim(), database: db.text.trim())));
    if (!mounted || phone == null) return;
    login.text = phone;
    setState(() => notice = 'تم إنشاء حسابك. أدخل كلمة المرور للدخول.');
  }

  @override
  void dispose() {
    pending?.close();
    active?.close();
    for (final c in [server, db, login, password]) {c.dispose();}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = active;
    if (client != null) return Inbox(service: client, onSignedOut: () => signedOut());
    if (restoring || retry) {
      return AccountLayout(title: 'أهلًا بعودتك', detail: 'التحقّق من جلسة أودو', children: [
        if (restoring) const LinearProgressIndicator() else ...[
          if (error != null) AccountNotice(error!),
          FilledButton(onPressed: busy ? null : restore, child: const Text('إعادة المحاولة')),
          TextButton(onPressed: busy ? null : forget, child: const Text('نسيان الجلسة والدخول بحساب آخر')),
        ],
      ]);
    }
    return AccountLayout(title: 'تسجيل الدخول', detail: 'ادخل برقم الجوال أو رقم المنصة أو اسم المستخدم.',
      children: [
        if (notice != null) AccountNotice(notice!, error: false),
        AutofillGroup(child: Column(children: [
          TextField(controller: login, enabled: !busy, autocorrect: false,
            autofillHints: const [AutofillHints.username], textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'الجوال أو اسم الدخول',
              prefixIcon: Icon(Icons.person_outline_rounded))),
          const SizedBox(height: 14),
          SecretField(password, enabled: !busy, submit: connect),
        ])),
        CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
          title: const Text('ابقني مسجّلًا على هذا الجهاز'),
          value: remember, onChanged: busy ? null : (v) => setState(() => remember = v == true)),
        if (error != null) AccountNotice(error!),
        FilledButton.icon(onPressed: busy ? null : connect,
          icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(
            color: Colors.white, strokeWidth: 2)) : const Icon(Icons.login_rounded),
          label: Text(busy ? 'جارٍ الاتصال…' : 'دخول')),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: busy ? null : register,
          icon: const Icon(Icons.person_add_alt_1_outlined), label: const Text('إنشاء حساب')),
        const SizedBox(height: 10),
        ExpansionTile(tilePadding: EdgeInsets.zero, shape: const Border(),
          initiallyExpanded: server.text.isEmpty,
          leading: const Icon(Icons.dns_outlined), title: const Text('إعدادات الاتصال'),
          children: [
            const SizedBox(height: 6),
            TextField(controller: server, enabled: !busy, textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url, autocorrect: false, textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'عنوان الخادم HTTPS', hintText: 'https://…')),
            const SizedBox(height: 12),
            TextField(controller: db, enabled: !busy, autocorrect: false, textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'قاعدة البيانات')),
            TextButton.icon(onPressed: busy ? null : () => setState(() {
              server.text = 'http://127.0.0.1:8070';
              db.text = 'matjari_test';
              error = null;
            }), icon: const Icon(Icons.phone_android), label: const Text('استخدام أودو التجريبي على الهاتف')),
          ]),
      ]);
  }
}
