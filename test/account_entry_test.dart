import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/auth/login_page.dart';
import 'package:matjari_merchant/chat/today.dart' show StoreHeader;
import 'package:matjari_merchant/auth/phone_signup.dart';
import 'package:matjari_merchant/auth/session_store.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class _Memory implements LoginStore {
  SavedSession? value;
  int deleted = 0;
  bool unavailable = false, blocked = false;
  @override
  Future<SavedSession?> read() async {
    if (blocked) return Completer<SavedSession?>().future;
    if (unavailable) throw StateError('unavailable');
    return value;
  }
  @override
  Future<void> write(SavedSession session) async {value = SavedSession.decode(session.encode());}
  @override
  Future<void> clear() async {deleted++; value = null;}
}

class _LocalHttp extends HttpOverrides {}

Future<void> withServer(Future<void> Function(HttpServer server, String origin) run) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  try {
    await HttpOverrides.runWithHttpOverrides(() => run(server, 'http://127.0.0.1:${server.port}'), _LocalHttp());
  } finally {
    await server.close(force: true);
  }
}

void main() {
  final sid = 'a' * 86;
  final next = 'b' * 86;
  const info = {'uid': 6, 'partner_id': 8, 'db': 'shop', 'is_public': false};

  test('Only the bound cookie is restored, rotated, and removed on sign out', () async {
    await withServer((server, origin) async {
      final requests = <String>[];
      server.listen((req) async {
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
        requests.add(req.uri.path);
        if (requests.length == 1) {
          req.response.cookies.add(Cookie('session_id', sid)..maxAge = 3600);
        } else {
          expect(req.cookies.single.value, requests.length == 2 ? sid : next);
          expect(body['params'], isEmpty);
          if (requests.length == 2) req.response.cookies.add(Cookie('session_id', next));
        }
        req.response.write(jsonEncode({'result': info}));
        await req.response.close();
      });
      final store = _Memory();
      final first = OdooDiscuss(origin);
      await first.login('shop', 'member', 'not-stored');
      await first.rememberWith(store);
      expect(store.value!.encode(), isNot(contains('not-stored')));
      expect(store.value!.cookie, sid);
      first.close();
      final second = OdooDiscuss(origin);
      await second.restore(store.value!, store);
      expect(second.currentPartner, 8);
      expect(store.value!.cookie, next);
      await second.logout();
      expect(store.value, isNull);
      expect(requests, ['/web/session/authenticate','/web/session/get_session_info','/web/session/destroy']);
    });
  });

  test('Expiry and mismatched user or database block session restoration', () async {
    await withServer((server, origin) async {
      final results = [
        {'result': {...info, 'uid': 100}},
        {'result': {...info, 'db': 'different'}},
        {'error': {'code': 100}},
      ];
      server.listen((req) async {
        await req.drain<void>();
        req.response.write(jsonEncode(results.removeAt(0)));
        await req.response.close();
      });
      for (var i = 0; i < 4; i++) {
        final store = _Memory()..value = SavedSession(origin, 'shop', 6, sid,
          i == 0 ? DateTime.utc(2000) : null);
        final client = OdooDiscuss(origin);
        await expectLater(client.restore(store.value!, store), throwsA(isA<SessionEnded>()));
        expect(store.value, isNull);
        expect(client.currentPartner, isNull);
      }
      expect(results, isEmpty);
    });
  });

  test('Server unavailable does not erase session or expose cached user', () async {
    await withServer((server, origin) async {
      server.listen((req) async {
        await req.drain<void>();
        req.response.statusCode = 503;
        await req.response.close();
      });
      final client = OdooDiscuss(origin);
      final store = _Memory()..value = SavedSession(origin, 'shop', 6, sid, null);
      await expectLater(client.restore(store.value!, store), throwsA(isA<ChatFailure>()));
      expect(store.value!.cookie, sid);
      expect(client.currentPartner, isNull);
    });
  });

  test('International phone, OTP, and profile follow verified Odoo forms in an isolated session', () async {
    await withServer((server, origin) async {
      var index = 0;
      final paths = <String>[];
      String form(String action, String body) => '<form action="/platform/$action"><input name="csrf_token" value="t$index">$body</form>';
      server.listen((req) async {
        final raw = await utf8.decoder.bind(req).join();
        final args = raw.isEmpty ? <String,String>{} : Uri.splitQueryString(raw);
        final response = req.response;
        response.headers.contentType = ContentType.html;
        paths.add(req.uri.path);
        if (index > 0) expect(req.cookies.single.value, sid);
        switch (index++) {
          case 0:
            expect(req.uri.queryParameters['db'], 'shop');
            response.cookies.add(Cookie('session_id', sid));
            response.write('<input name="db" value="shop">');
          case 1:
            response.write(form('start', ''));
          case 2:
            expect(args, {'number': '+967712345678','channel': 'whatsapp','csrf_token': 't2'});
            response.statusCode = 303;
            response.headers.set('location','/platform');
          case 3:
            response.write(form('check','<label for="otp"><b>+967712345678</b></label>'));
          case 4:
            expect(args['code'], '0000');
            response.write('<section><p class="alert-warning">راجع الرمز</p></section>');
            response.write(form('check','<label for="otp"><b>+967712345678</b></label>'));
          case 5:
            expect(args, {'code': '123456','csrf_token': 't5'});
            response.write(form('finish','<input name="confirm">'));
          case 6:
            expect(args['name'], 'مستخدم تجريبي');
            expect(args['password'], args['confirm']);
            expect(args['csrf_token'], 't6');
            response.write('<section><p class="alert-success"><strong>M-00000008</strong></p></section>');
        }
        await response.close();
      });
      final flow = PhoneSignup(origin, 'shop');
      await flow.send('٠٠٩٦٧ ٧١٢٣٤٥٦٧٨','whatsapp');
      expect(flow.step, SignupStep.code);
      await expectLater(flow.verify('0000'), throwsA(isA<ChatFailure>()));
      expect(flow.step, SignupStep.code);
      await flow.verify('١٢٣٤٥٦');
      expect(flow.step, SignupStep.profile);
      await expectLater(flow.finish('test','invalid','different'), throwsA(isA<ChatFailure>()));
      await flow.finish('مستخدم تجريبي','password-123','password-123');
      expect(flow.step, SignupStep.done);
      expect(flow.account, 'M-00000008');
      expect(paths, ['/web/login','/platform','/platform/start','/platform','/platform/check',
        '/platform/check','/platform/finish']);
      flow.close();
    });
  });

  test('Registration never forwards the session to another origin', () async {
    await withServer((server, origin) async {
      server.listen((req) async {
        await req.drain<void>();
        req.response.statusCode = 302;
        req.response.headers.set('location','https://other.invalid/web/login?db=shop');
        await req.response.close();
      });
      final flow = PhoneSignup(origin, 'shop');
      await expectLater(flow.send('+967712345678','sms'), throwsA(isA<ChatFailure>()));
      flow.close();
    });
  });

  for (final size in const [Size(320,568), Size(412,892), Size(760,360)]) {
    testWidgets('Login and registration fit $size at large text scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl,
          child: MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.35)),
            child: child!)),
        home: DiscussLogin(store: _Memory())));
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await tap('استخدام أودو التجريبي على الهاتف');
      await tap('إنشاء حساب');
      expect(find.text('حساب جديد'), findsOneWidget);
      expect(find.text('رقم واتساب مع مفتاح الدولة'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tap('إرسال رمز واتساب');
      expect(find.textContaining('أدخل رقم الجوال'), findsOneWidget);
      await tap('إلغاء');
      await tap('كلمة المرور');
      expect(find.text('الجوال أو اسم الدخول'), findsOneWidget);
      expect(find.text('دخول'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Store shortcuts reflow for a narrow screen and large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opened = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child:
      MediaQuery(data: const MediaQueryData(textScaler: TextScaler.linear(1.6)), child:
        StoreHeader(name: 'متجر المواد الغذائية واحتياجات المنزل', customers: () {},
          setup: () => opened = true, updated: DateTime.utc(2026)))))));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('تجهيز المتجر'));
    expect(opened, isTrue);
  });

  testWidgets('A stalled platform keystore never blocks manual sign-in indefinitely', (tester) async {
    await tester.pumpWidget(MaterialApp(home: DiscussLogin(store: _Memory()..blocked = true)));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('دخول برمز واتساب'), findsOneWidget);
    await tester.tap(find.text('كلمة المرور'));
    await tester.pumpAndSettle();
    expect(find.text('دخول'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isFalse);
  });

  testWidgets('An unavailable secure store keeps manual sign-in accessible', (tester) async {
    await tester.pumpWidget(MaterialApp(home: DiscussLogin(store: _Memory()..unavailable = true)));
    await tester.pumpAndSettle();
    expect(find.text('دخول برمز واتساب'), findsOneWidget);
    await tester.tap(find.text('كلمة المرور'));
    await tester.pumpAndSettle();
    expect(find.text('دخول'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isFalse);
    expect(find.textContaining('التخزين الآمن'), findsOneWidget);
  });
}
