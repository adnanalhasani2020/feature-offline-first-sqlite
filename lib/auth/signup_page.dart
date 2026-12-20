import 'dart:async';
import 'package:flutter/material.dart';
import '../chat/odoo_discuss.dart' show ChatFailure;
import 'account_layout.dart';
import 'phone_signup.dart';

class SignupPage extends StatefulWidget {
  final String server, database;
  const SignupPage({super.key, required this.server, required this.database});
  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  late PhoneSignup flow = PhoneSignup(widget.server, widget.database);
  final phone = TextEditingController(), code = TextEditingController(),
    name = TextEditingController(), password = TextEditingController(),
    confirm = TextEditingController();
  String channel = 'whatsapp';
  bool busy = false, restart = false;
  String? error;
  Timer? ticker;
  int seconds = 0;

  @override
  void dispose() {
    ticker?.cancel();
    flow.close();
    for (final c in [phone, code, name, password, confirm]) {c.dispose();}
    super.dispose();
  }

  void reset() {
    ticker?.cancel();
    flow.close();
    flow = PhoneSignup(widget.server, widget.database);
    for (final c in [code, name, password, confirm]) {c.clear();}
    setState(() {error = null; restart = false; seconds = 0;});
  }

  void cooldown() {
    ticker?.cancel();
    seconds = 60;
    final until = DateTime.now().add(const Duration(seconds: 60));
    ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final left = until.difference(DateTime.now()).inSeconds;
      if (!mounted || left <= 0) timer.cancel();
      if (mounted) setState(() => seconds = left > 0 ? left : 0);
    });
  }

  Future<void> submit({bool resend = false}) async {
    if (busy || restart) return;
    FocusScope.of(context).unfocus();
    final before = flow.step;
    if (before == SignupStep.done) {
      Navigator.pop(context, flow.number);
      return;
    }
    setState(() {busy = true; error = null;});
    try {
      final sending = before == SignupStep.phone || resend;
      final operation = sending ? flow.send(phone.text, channel)
        : before == SignupStep.code ? flow.verify(code.text)
        : flow.finish(name.text, password.text, confirm.text);
      await operation.timeout(const Duration(seconds: 45));
      if (!mounted) return;
      if (sending) {
        code.clear();
        cooldown();
      } else {
        ticker?.cancel();
        code.clear();
      }
    } on ChatFailure catch (e) {
      error = e.message;
      if (flow.step == SignupStep.phone && before == SignupStep.code) {
        ticker?.cancel();
        code.clear();
      }
    } catch (_) {
      flow.close();
      restart = true;
      error = before == SignupStep.profile
          ? 'لم يتأكد إنشاء الحساب. جرّب الدخول برقمك قبل بدء التسجيل من جديد.'
          : 'انقطع الاتصال بخادم التسجيل. تحقّق من الاتصال قبل المحاولة مجددًا.';
    } finally {
      if (mounted) setState(() {
        busy = false;
        if (flow.step != SignupStep.profile || restart) {password.clear(); confirm.clear();}
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = flow.step;
    final enabled = !busy && !restart;
    final (title, detail, label) = switch (step) {
      SignupStep.phone => ('إنشاء حساب', '١ من ٣  ·  اختر طريقة استلام الرمز.', 'إرسال رمز التحقق'),
      SignupStep.code => ('تأكيد الجوال', '٢ من ٣  ·  أدخل الرمز المرسل إلى ‎${flow.number}', 'تحقّق من الرمز'),
      SignupStep.profile => ('بيانات الحساب', '٣ من ٣  ·  تم التحقق من رقم جوالك.', 'إنشاء حسابي'),
      SignupStep.done => ('تم إنشاء حسابك', 'يمكنك الدخول بالجوال أو برقم المنصة.', 'العودة لتسجيل الدخول'),
    };
    return AccountLayout(title: title, detail: detail, back: true,
      progress: step == SignupStep.done ? 1 : (step.index + 1) / 3, children: [
        if (step == SignupStep.phone) ...[
          TextField(controller: phone, enabled: enabled, textDirection: TextDirection.ltr,
            autofillHints: const [AutofillHints.telephoneNumber], keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'الجوال مع مفتاح الدولة',
              hintText: '+967 …', prefixIcon: Icon(Icons.phone_outlined))),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 6, children: [
            for (final entry in const {'whatsapp': 'واتساب', 'sms': 'رسالة نصية'}.entries)
              ChoiceChip(label: Text(entry.value), selected: channel == entry.key,
                onSelected: !enabled ? null : (_) => setState(() => channel = entry.key)),
          ]),
          const SizedBox(height: 14),
          const Text('ينشئ التسجيل حساب عميل. تحتاج إدارة متجر إلى صلاحيات إضافية من مسؤول أودو.'),
        ] else if (step == SignupStep.code) ...[
          TextField(controller: code, enabled: enabled, keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr, textAlign: TextAlign.center, maxLength: 10,
            autofillHints: const [AutofillHints.oneTimeCode],
            style: const TextStyle(fontSize: 22, letterSpacing: 3),
            decoration: const InputDecoration(labelText: 'رمز التحقق', counterText: ''),
            onSubmitted: (_) => submit()),
          TextButton(onPressed: !enabled || seconds > 0 ? null : () => submit(resend: true),
            child: Text(seconds > 0 ? 'إعادة الإرسال بعد $seconds ث' : 'إعادة إرسال الرمز')),
        ] else if (step == SignupStep.profile) ...[
          TextField(controller: name, enabled: enabled, maxLength: 150,
            textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(labelText: 'اسم صاحب الحساب', prefixIcon: Icon(Icons.person_outline))),
          SecretField(password, enabled: enabled, creating: true),
          const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('١٠ أحرف على الأقل')),
          SecretField(confirm, label: 'تأكيد كلمة المرور', enabled: enabled, creating: true,
            submit: () => submit()),
        ] else ...[
          const Icon(Icons.check_circle_rounded, color: Color(0xff087362), size: 56),
          const SizedBox(height: 14),
          const Text('رقمك في المنصة', textAlign: TextAlign.center),
          SelectableText(flow.account, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.headlineSmall),
        ],
        const SizedBox(height: 18),
        if (error != null) AccountNotice(error!),
        if (!restart) FilledButton(onPressed: enabled ? () => submit() : null,
          child: Text(busy ? 'جارٍ التحقق…' : label)),
        if (restart || step == SignupStep.code || step == SignupStep.profile)
          TextButton(onPressed: busy ? null : reset,
            child: Text(restart ? 'بدء التسجيل من جديد' : 'تغيير الرقم أو وسيلة الإرسال')),
      ]);
  }
}
