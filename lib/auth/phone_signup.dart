import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import '../chat/odoo_discuss.dart' show ChatFailure, validatedOrigin;

String latinDigits(String value) => String.fromCharCodes(value.runes.map((c) {
  if (c >= 0x660 && c <= 0x669) return c - 0x660 + 48;
  if (c >= 0x6f0 && c <= 0x6f9) return c - 0x6f0 + 48;
  return c;
}));

String internationalNumber(String input) {
  var number = latinDigits(input).replaceAll(RegExp(r'[ ()-]'), '');
  if (number.startsWith('00')) number = '+${number.substring(2)}';
  if (!RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(number)) {
    throw const ChatFailure('أدخل رقم الجوال مع مفتاح الدولة مثل ‎+967…');
  }
  return number;
}

enum SignupStep { phone, code, profile, done }

/// Use the existing phone-identity forms in a separate, anonymous Odoo
/// session. Only the three known form paths can receive a POST.
class PhoneSignup {
  final Uri origin;
  final String database;
  HttpClient? _client;
  bool _closed = false;
  String? _sid;
  Document? _page;
  SignupStep step = SignupStep.phone;
  String number = '', account = '';
  PhoneSignup(String server, this.database) : origin = validatedOrigin(server);
  void close() {
    _closed = true;
    _client?.close(force: true);
    _sid = null;
    _page = null;
  }

  Never _unavailable() => throw const ChatFailure(
    'تعذّر فتح تسجيل الجوال. تحقّق من قاعدة البيانات وإضافة هوية الجوال.');

  Future<Document> _request(Uri uri, [Map<String,String>? form, int hops = 0]) async {
    if (uri.origin != origin.origin || uri.userInfo.isNotEmpty || hops > 2) _unavailable();
    if (_closed) _unavailable();
    final client = _client ??= (HttpClient()..connectionTimeout = const Duration(seconds: 12));
    final request = await client.openUrl(form == null ? 'GET' : 'POST', uri);
    request.followRedirects = false;
    if (_sid != null) request.cookies.add(Cookie('session_id', _sid!));
    if (form != null) {
      request.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      request.write(Uri(queryParameters: form).query);
    }
    final response = await request.close();
    for (final cookie in response.cookies) {
      if (cookie.name == 'session_id') _sid = cookie.value;
    }
    if (response.statusCode == 302 || response.statusCode == 303) {
      final target = response.headers.value('location');
      await response.drain<void>();
      if (target == null) _unavailable();
      final next = uri.resolve(target);
      final selecting = uri.path == '/web/login';
      if (next.origin != origin.origin || next.userInfo.isNotEmpty ||
          (selecting ? next.path != '/web/login' || next.queryParameters['db'] != database
              : next.path != '/platform')) _unavailable();
      // Never forward a POST body on redirect.
      return _request(selecting ? uri : origin.resolve('/platform'), null, hops + 1);
    }
    if (response.statusCode != 200) {
      await response.drain<void>();
      _unavailable();
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 1024 * 1024) _unavailable();
      bytes.add(chunk);
    }
    return html.parse(utf8.decode(bytes.takeBytes()));
  }

  Future<void> _start() async {
    if (database.trim().isEmpty) _unavailable();
    // ensure_db on /web/login selects the DB even in a multi-DB installation.
    final login = await _request(origin.resolve('/web/login').replace(queryParameters:
        {'db': database, 'platform_login': '1'}));
    final selected = login.querySelector('input[name="db"]')?.attributes['value'];
    if (selected != null && selected != database) _unavailable();
    _page = await _request(origin.resolve('/platform'));
    if (_sid == null || _sid!.isEmpty) _unavailable();
  }

  Future<void> _post(String path, Map<String,String> values) async {
    final form = _page?.querySelector('form[action="$path"]');
    final token = form?.querySelector('input[name="csrf_token"]')?.attributes['value'];
    if (token == null || token.isEmpty || _sid == null) _unavailable();
    if (path == '/platform/finish' && form?.querySelector('input[name="confirm"]') == null) {
      _unavailable();
    }
    final page = await _request(origin.resolve(path), {...values, 'csrf_token': token});
    _page = page;
    final warning = page.querySelector('section .alert-warning')?.text.trim();
    final result = page.querySelector('section .alert-success strong')?.text.trim();
    if (result != null && path == '/platform/finish' && RegExp(r'^M-[0-9]{8,}$').hasMatch(result)) {
      account = result;
      step = SignupStep.done;
      return;
    }
    if (page.querySelector('form[action="/platform/finish"] input[name="confirm"]') != null) {
      step = SignupStep.profile;
    } else if (page.querySelector('form[action="/platform/check"]') != null) {
      final destination = page.querySelector('label[for="otp"] b')?.text.trim();
      if (destination != number) _unavailable();
      step = SignupStep.code;
    } else if (page.querySelector('form[action="/platform/start"]') != null) {
      step = SignupStep.phone;
    } else {
      _unavailable();
    }
    if (warning != null && warning.isNotEmpty) {
      throw ChatFailure(warning.length <= 220 ? warning : 'تعذّر إتمام التسجيل.');
    }
  }

  Future<void> send(String input, String channel) async {
    final phone = internationalNumber(input);
    if (!const ['sms','whatsapp'].contains(channel) ||
        step != SignupStep.phone && !(step == SignupStep.code && phone == number)) _unavailable();
    if (_page == null) await _start();
    number = phone;
    await _post('/platform/start', {'number': phone, 'channel': channel});
    if (step != SignupStep.code) _unavailable();
  }

  Future<void> verify(String input) async {
    final code = latinDigits(input.trim());
    if (step != SignupStep.code || !RegExp(r'^[0-9]{4,10}$').hasMatch(code)) {
      throw const ChatFailure('أدخل رمز التحقق المكوّن من ٤ إلى ١٠ أرقام.');
    }
    await _post('/platform/check', {'code': code});
    if (step != SignupStep.profile) _unavailable();
  }

  Future<void> finish(String name, String password, String confirm) async {
    if (step != SignupStep.profile) _unavailable();
    if (name.trim().isEmpty || name.trim().length > 150) throw const ChatFailure('راجع اسم صاحب الحساب.');
    if (password.runes.length < 10 || password.runes.length > 256) {
      throw const ChatFailure('اختر كلمة مرور من ١٠ إلى ٢٥٦ حرفًا.');
    }
    if (password != confirm) throw const ChatFailure('كلمتا المرور غير متطابقتين.');
    await _post('/platform/finish', {'name': name.trim(), 'password': password, 'confirm': confirm});
    if (step != SignupStep.done) _unavailable();
  }
}
