import 'package:flutter/material.dart';
import '../chat/odoo_discuss.dart';
import 'phone_signup.dart' show internationalNumber, latinDigits;

class WhatsAppDialog extends StatefulWidget {
  final OdooDiscuss api;
  final String purpose, initial;
  final String? database;
  const WhatsAppDialog(this.api, this.purpose, {super.key, this.database, this.initial = ''});
  @override
  State<WhatsAppDialog> createState() => _WhatsAppDialogState();
}

class _WhatsAppDialogState extends State<WhatsAppDialog> {
  late final phone = TextEditingController(text: widget.initial.isEmpty ? '+967' : widget.initial);
  final name = TextEditingController(), code = TextEditingController(),
      current = TextEditingController(), password = TextEditingController(), confirm = TextEditingController();
  bool busy = false, sent = false;
  String? error;
  String get mode => widget.purpose;

  @override
  void dispose() {
    for (final c in [phone, name, code, current, password, confirm]) { c.dispose(); }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      final number = mode == 'password' ? '' : internationalNumber(phone.text.trim());
      if (mode == 'signup' && name.text.trim().isEmpty) throw const ChatFailure('اكتب اسمك');
      if (sent && !RegExp(r'^[0-9]{6}$').hasMatch(latinDigits(code.text.trim()))) {
        throw const ChatFailure('أدخل الرمز المكوّن من ستة أرقام');
      }
      if (sent && mode == 'password' && (password.text.trim().length < 10 ||
          password.text != confirm.text || password.text.trim() != password.text)) {
        throw const ChatFailure('أدخل 10 أحرف على الأقل بدون مسافات في الطرفين وأكّد كلمة المرور');
      }
      if (sent && mode == 'link' && current.text.isEmpty) throw const ChatFailure('أدخل كلمة المرور الحالية');
      await widget.api.whatsapp(mode, database: widget.database, phone: number,
        code: sent ? latinDigits(code.text.trim()) : null, name: name.text.trim(),
        current: current.text, password: password.text);
      if (!mounted) return;
      if (sent) {
        Navigator.pop(context, true);
      } else {
        setState(() => sent = true);
      }
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذّر الاتصال بالخادم');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget secret(TextEditingController c, String label) => TextField(
    controller: c, enabled: !busy, obscureText: true, autocorrect: false, enableSuggestions: false,
    decoration: InputDecoration(labelText: label));

  @override
  Widget build(BuildContext context) => PopScope(canPop: !busy, child: AlertDialog(
    scrollable: true, title: Text(const {'signup':'حساب جديد', 'login':'دخول بواتساب',
        'password':'كلمة مرور الدخول', 'link':'ربط الرقم بواتساب'}[mode]!),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (mode == 'signup') TextField(controller: name, enabled: !sent && !busy,
        maxLength: 150, decoration: const InputDecoration(labelText: 'الاسم')),
      if (mode != 'password') TextField(controller: phone, enabled: !sent && !busy,
        keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
        decoration: const InputDecoration(labelText: 'رقم واتساب مع مفتاح الدولة')),
      if (!sent && mode == 'password') const Text('سنرسل رمزًا لرقمك الموثّق. قد تحتاج لتسجيل الدخول مجددًا.'),
      if (sent) ...[
        const Text('أدخل رمز واتساب خلال خمس دقائق. لا تشاركه مع أحد.'),
        TextField(controller: code, keyboardType: TextInputType.number, enabled: !busy,
          autofocus: true, maxLength: 6, autofillHints: const [AutofillHints.oneTimeCode],
          textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رمز التحقق')),
        if (mode == 'link' || mode == 'password')
          secret(current, mode == 'link' ? 'كلمة المرور الحالية' : 'الكلمة الحالية إن وُجدت'),
        if (mode == 'password') ...[
          secret(password, 'كلمة جديدة من 10 أحرف على الأقل'), secret(confirm, 'تأكيد كلمة المرور'),
        ],
        TextButton(onPressed: busy ? null : () => setState(() {
          sent = false; code.clear(); error = null;
        }), child: const Text('العودة لطلب رمز جديد')),
      ],
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ]),
    actions: [
      TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: busy ? null : submit, child: Text(sent ? 'تأكيد' : 'إرسال رمز واتساب')),
    ],
  ));
}
