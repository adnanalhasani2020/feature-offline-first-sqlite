import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:matjari_merchant/main.dart' show matjariTheme;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/discuss_screens.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class _PlatformApi extends OdooDiscuss {
  _PlatformApi(this.account, {this.manyActions = false}) : super('http://127.0.0.1:8070');
  final String account;
  final bool manyActions;
  bool failMarket = false;
  int accountLoads = 0;
  final families = <Map<String,dynamic>>[];
  final projects = <Map<String,dynamic>>[];
  final projectTokens = <String>[];
  bool verified = true;
  bool uncertainProject = false;
  bool canReview = false;
  final mobileCalls = <MobileAction>[];
  @override String? get accountName => 'صاحب الحساب';
  @override Future<dynamic> mobile(MobileAction action, [Map<String,dynamic> params = const {}]) async {
    mobileCalls.add(action);
    switch (action) {
      case MobileAction.projects:
        return {'rows': projects.reversed.toList(), 'next': null, 'verified': verified, 'can_review': canReview};
      case MobileAction.projectCreate:
        final token = params['request_key'] as String;
        projectTokens.add(token);
        final existing = projects.where((p) => p['request_key'] == token).firstOrNull;
        if (existing != null) return existing;
        final project = <String,dynamic>{'id': projects.length + 1, 'name': params['name'],
          'activity': params['activity'], 'state': 'pending', 'company_id': null, 'request_key': token};
        projects.add(project);
        if (uncertainProject) {
          uncertainProject = false;
          throw const ChatFailure('فقد الاتصال بعد الحفظ');
        }
        return project;
      case MobileAction.projectCancel:
        final project = projects.firstWhere((p) => p['id'] == params['project']);
        project['state'] = 'cancelled';
        return project;
      case MobileAction.projectReview:
        return {'rows': projects.where((p) => p['state'] == 'pending').map((p) => {...p, 'owner': 'المالك'}).toList(), 'next': null};
      case MobileAction.projectCandidates:
        return {'rows': [{'id': 2, 'name': 'منشأة مجهزة'}]};
      case MobileAction.projectDecision:
        final project = projects.firstWhere((p) => p['id'] == params['project']);
        project['state'] = params['decision'] == 'link' ? 'linked' : 'rejected';
        project['company_id'] = params['company'];
        return project;
      case MobileAction.families:
        return {'owned': families, 'memberships': []};
      case MobileAction.createFamily:
        final id = families.length + 1;
        families.add({'id': id, 'name': params['name'], 'archived': false, 'members': []});
        return {'id': id};
      case MobileAction.directory:
        return {'rows': [], 'next_after_id': null};
      default:
        throw StateError('unexpected mobile call');
    }
  }
  @override String? get navigationPreferenceKey => 'navigation-test-$account';
  @override Future<List<({int id, String name, bool manager, bool invoice})>> workspaces() async => [
    (id: 1, name: 'متجري الأول', manager: true, invoice: true),
    (id: 2, name: 'متجري الثاني', manager: true, invoice: false),
    (id: 3, name: 'جهة توظيف', manager: false, invoice: false),
  ];
  @override Future<MerchantChatAccountsPage> merchantAccounts({int? companyId, int? before}) async {
    expect(companyId, isNull);
    accountLoads++;
    if (failMarket) throw const ChatFailure('الاتصال ضعيف');
    return const MerchantChatAccountsPage([MerchantChatAccount(24, 9, 'متجر أتسوق منه')], null);
  }
  @override Future<List<Conversation>> conversations({int offset = 0}) async => [
    const Conversation(7, 'مستخدم تجريبي', 'chat', 3, presence: 'online', lastText: 'رسالة تجريبية'),
  ];
  final queries = <String>[];
  String? newName;
  @override Future<int> createInboxCustomer(int company, {required String name, required String phone,
      required String address, required String number, String? photo, int? parent}) async {
    expect(company, 1);
    expect(parent, isNull);
    newName = name;
    return 110;
  }
  @override Future<Map> inboxDirectory(String kind, {int? company, int? before, String? attention, String query = ''}) async {
    if (kind == 'customer' && company == 1) queries.add(query);
    return {'rows': [
      if (kind == 'contact' && company == 1 && newName != null)
        {'id': 110, 'name': newName, 'company': 1, 'kind': 'contact', 'expandable': true, 'number': '92'},
      if (kind == 'customer' && company == 1 && query.isEmpty)
        {'id': 12, 'kind': kind, 'company': company, 'name': 'عميل تجريبي', 'unread': 2},
      if (kind == 'customer' && company == 1 && query == 'بعيد')
        {'id': 53, 'kind': kind, 'company': company, 'name': 'عميل بعيد', 'unread': 0},
    ], 'next': null};
  }
  @override Future<({List<Conversation> rows, int? next})> searchInboxNative(String query, {String? type, int? before}) async =>
    (rows: query == 'بعيد' ? <Conversation>[const Conversation(9, 'مستخدم بعيد', 'chat', 0)] : <Conversation>[], next: null);
  @override Future<Map> inboxActions(String kind, int resource, {int? company}) async {
    expect(kind, 'customer');
    expect(resource, 12);
    expect(company, 1);
    return {'kind': kind, 'resource': resource, 'company': company,
      'actions': ['new_invoice', 'statement', if (manyActions) ...['orders','invoices','payments','credit']], 'invoice_partner': 601};
  }
  @override Future<Map> inboxProfile(String kind, int resource, {int? company}) async {
    if (kind == 'contact' && resource == 110 && company == 1) {
      return {'name': newName, 'children': [{'name': 'حساب تابع', 'number': '93'}]};
    }
    expect(kind, 'customer');
    expect(resource, 12);
    expect(company, 1);
    return {'name': 'عميل تجريبي', 'gross_receivable': 1200, 'unapplied_credit': 50,
      'currency': 'YER', 'credit_limit': 5000, 'net_receivable': 1150};
  }
}

class _PreviewApi extends _PlatformApi {
  _PreviewApi() : super('layout-sample');
  @override Future<Map> inboxDirectory(String kind, {int? company, int? before, String? attention, String query = ''}) async =>
    {'rows': [
      if (kind == 'customer' && company == 1)
        {'id': 12, 'kind': kind, 'company': company, 'name': 'محمد عبدالله الحسني', 'unread': 12,
        'number': '1075', 'expandable': true, 'presence': 'online', 'last_text': 'ممكن ترسل لي كشف الحساب؟', 'last_date': '2026-12-29 11:45:00'},
      if (kind == 'supplier' && company == 1)
        {'id': 13, 'kind': kind, 'company': company, 'name': 'مؤسسة الندى للمواد الغذائية', 'number': '1099'},
      if (kind == 'merchant')
        {'id': 14, 'kind': kind, 'company': company, 'name': 'بقالة السلام', 'number': '2014'},
    ], 'next': null};
  @override Future<Map> inboxProfile(String kind, int resource, {int? company}) async =>
    {'name':'محمد عبدالله الحسني','number':'1075','gross_receivable':1245000,'unapplied_credit':45000,
    'net_receivable':1200000,'currency':'YER','credit_limit':2000000,'phone':'+967 000 000 000',
    'joined':'2026-03-21','address':'صنعاء، شارع الزبيري',
    'children':[{'name':'أحمد محمد','number':'1076'}, {'name':'علي محمد','number':'1077'}]};
}
void previewTests() {
  testWidgets('Review Arabic subscriber samples', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    await t.runAsync(() async {
      for(final entry in {'SampleArabic':'/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
          'MaterialIcons':'${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'}.entries) {
        final f=File(entry.value);
        if (f.existsSync()) {
          final loader=FontLoader(entry.key)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
          await loader.load();
        }
      }
    });
    final previousShadows = debugDisableShadows;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = previousShadows);
    final key=GlobalKey();
    Future<void> capture(String tag) async {
      await t.pumpAndSettle();
      final boundary=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final png=await t.runAsync(() async {
        final image=await boundary.toImage();
        final bytes=await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return base64Encode(bytes!.buffer.asUint8List());
      });
      if (png!=null) {
        for(final piece in RegExp('.{1,4000}').allMatches(png)) {
          print('LAYOUT-$tag-${piece.start}=${piece.group(0)}');
        }
      }
    }
    addTearDown(() => t.binding.setSurfaceSize(null));
    for (final size in [const Size(390,844),const Size(320,568)]) {
      final narrow=size.width<350;
      await t.binding.setSurfaceSize(size);
      final theme=matjariTheme(narrow ? Brightness.dark : Brightness.light);
      await t.pumpWidget(RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner: false,
        theme:theme.copyWith(textTheme:theme.textTheme.apply(fontFamily:'SampleArabic'),
          primaryTextTheme:theme.primaryTextTheme.apply(fontFamily:'SampleArabic')),
        locale:const Locale('ar'),supportedLocales:const [Locale('ar')],
        localizationsDelegates:GlobalMaterialLocalizations.delegates,
        builder:(ctx,child)=>MediaQuery(data:MediaQuery.of(ctx).copyWith(textScaler:TextScaler.linear(narrow?1.25:1)),child:child!),
        home: Inbox(service:_PreviewApi()))));
      await t.pumpAndSettle();
      await t.tap(find.descendant(of:find.byType(NavigationBar),matching:find.text('المحادثات')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('inbox-actions-customer:1:12')));
      await capture(narrow?'small':'list');
      await t.tap(find.byKey(const ValueKey('inbox-profile-customer:1:12')));
      await capture(narrow?'dark':'profile');
      await t.tap(find.byTooltip('إغلاق المعلومات'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('new-subscriber')));
      await capture(narrow?'addsmall':'add');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    }
  });
}

void main() {
  previewTests();
  testWidgets('store contact creation and inline subaccounts', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 840));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _PlatformApi('new-customer');
    await tester.pumpWidget(MaterialApp(home: Inbox(service: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المحادثات')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-subscriber')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ البيانات'));
    await tester.pumpAndSettle();
    expect(api.newName, isNull);
    expect(find.text('أدخل اسم العميل'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'ضيف جديد');
    await tester.tap(find.text('حفظ البيانات'));
    await tester.pumpAndSettle();
    expect(api.newName, 'ضيف جديد');
    expect(find.text('ضيف جديد'), findsOneWidget);
    final expand = find.byKey(const ValueKey('inbox-actions-contact:1:110'));
    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pumpAndSettle();
    final child = find.text('حساب تابع');
    expect(child, findsOneWidget);
    expect(tester.getTopLeft(child).dy, greaterThan(tester.getBottomLeft(expand).dy));
    expect(tester.getBottomLeft(child).dy, lessThan(tester.getTopLeft(find.text('حساب فرعي')).dy));
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.text('حساب تابع'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('five destinations, separate owned work and shopping, chat shortcuts and persisted favorites', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(home: Inbox(service: _PlatformApi('first'))));
    await tester.pumpAndSettle();
    final nav = find.byType(NavigationBar);
    expect(tester.widget<NavigationBar>(nav).destinations.map((d) => (d as NavigationDestination).label),
      ['أنا', 'مشاريعي', 'السوق', 'المحادثات', 'المفضلة']);
    final identity = find.widgetWithText(ListTile, 'حسابي وهويتي');
    await tester.tap(find.descendant(of: identity, matching: find.byTooltip('إضافة الشاشة للمفضلة')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاريعي'));
    await tester.pumpAndSettle();
    expect(find.text('متجري الأول'), findsOneWidget);
    expect(find.text('متجري الثاني'), findsOneWidget);
    expect(find.text('جهة توظيف'), findsNothing);
    await tester.tap(find.text('السوق'));
    await tester.pumpAndSettle();
    expect(find.text('متجر أتسوق منه'), findsOneWidget);
    expect(find.text('استكشاف المتاجر'), findsOneWidget);
    await tester.tap(find.descendant(of: nav, matching: find.text('المحادثات')));
    await tester.pumpAndSettle();
    expect(find.text('مساعد متجري'), findsOneWidget);
    expect(find.text('عميل تجريبي'), findsOneWidget);
    await tester.tap(find.byTooltip('بحث وتصفية'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'العملاء'));
    await tester.pumpAndSettle();
    expect(find.text('عميل تجريبي'), findsOneWidget);
    expect(find.text('مستخدم تجريبي'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('inbox-profile-customer:1:12')));
    await tester.pumpAndSettle();
    expect(find.text('مدين (عليه)'), findsOneWidget);
    expect(find.text('دائن (له)'), findsOneWidget);
    expect(find.text('1150 YER'), findsOneWidget);
    expect(find.text('1200 YER'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق المعلومات'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: nav, matching: find.text('المفضلة')));
    await tester.pumpAndSettle();
    expect(find.text('حسابي وهويتي'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(home: Inbox(service: _PlatformApi('first'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('حسابي وهويتي'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(home: Inbox(service: _PlatformApi('second'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('حسابي وهويتي'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('market retains search and loaded accounts after navigation and refresh failure', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _PlatformApi('market');
    await tester.pumpWidget(MaterialApp(home: Inbox(service: api)));
    await tester.pumpAndSettle();
    final nav = find.byType(NavigationBar);
    Future<void> tab(String label) async {
      await tester.tap(find.descendant(of: nav, matching: find.text(label)));
      await tester.pumpAndSettle();
    }
    await tab('السوق');
    await tester.enterText(find.byType(TextField), 'أتسوق');
    await tester.pumpAndSettle();
    expect(find.text('متجر أتسوق منه'), findsOneWidget);
    await tab('أنا');
    await tab('السوق');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'أتسوق');
    expect(api.accountLoads, 1);
    api.failMarket = true;
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();
    expect(find.text('الاتصال ضعيف'), findsOneWidget);
    expect(find.text('متجر أتسوق منه'), findsOneWidget);
    await tester.tap(find.text('استكشاف المتاجر'));
    await tester.pumpAndSettle();
    expect(api.mobileCalls, contains(MobileAction.directory));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('create multiple families using the same authenticated service', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _PlatformApi('family');
    await tester.pumpWidget(MaterialApp(home: Inbox(service: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أسري'));
    await tester.pumpAndSettle();
    for (final name in ['أسرتي الأولى', 'أسرتي الثانية']) {
      await tester.tap(find.text(api.families.isEmpty ? 'إنشاء أسرة' : 'إنشاء أسرة أخرى'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), name);
      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();
    }
    expect(api.families.map((f) => f['name']), ['أسرتي الأولى', 'أسرتي الثانية']);
    expect(api.mobileCalls.where((a) => a == MobileAction.createFamily).length, 2);
    expect(api.mobileCalls.every((a) => a == MobileAction.families || a == MobileAction.createFamily), isTrue);
    expect(find.text('توثيق الحساب الحالي'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('one account opens two projects and retry preserves request identity', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _PlatformApi('projects')..uncertainProject = true;
    await tester.pumpWidget(MaterialApp(home: Inbox(service: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('مشاريعي')));
    await tester.pumpAndSettle();
    Future<void> create(String name) async {
      await tester.tap(find.byKey(const ValueKey('new-personal-project')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), name);
      // Wait for onChanged to rebuild the initially disabled submit button.
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء المشروع'));
      await tester.pumpAndSettle();
    }
    await create('مشروعي الجديد');
    expect(api.projectTokens.length, 1);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(api.projects.length, 1);
    expect(api.projectTokens[0], api.projectTokens[1]);
    expect(find.text('مشروعي الجديد'), findsOneWidget);
    await create('مشروعي الثاني');
    expect(api.projects.length, 2);
    expect(api.projectTokens[2], isNot(api.projectTokens[0]));
    expect(find.text('مشروعي الثاني'), findsOneWidget);
    expect(find.text('قيد التجهيز'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('unverified account keeps its session and project creation is gated', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _PlatformApi('unverified')..verified = false;
    await tester.pumpWidget(MaterialApp(home: Inbox(service: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('مشاريعي')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('new-personal-project'))).onPressed, isNull);
    expect(find.text('وثّق حسابك الحالي مرة واحدة'), findsOneWidget);
    expect(api.mobileCalls, isNot(contains(MobileAction.projectCreate)));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('review explicitly links only a listed provisioned company', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _PlatformApi('review')..canReview = true;
    api.projects.add({'id': 1, 'name': 'متجر جديد', 'activity': 'grocery', 'state': 'pending', 'company_id': null});
    await tester.pumpWidget(MaterialApp(home: Inbox(service: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('مشاريعي')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مراجعة طلبات المشاريع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ربط المنشأة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منشأة مجهزة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(api.projects.single['state'], 'linked');
    expect(api.projects.single['company_id'], 2);
    expect(find.text('لا توجد طلبات معلقة'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final size in [const Size(320, 568), const Size(412, 892)]) {
    testWidgets('RTL inbox filters and profile reflow at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      FlutterSecureStorage.setMockInitialValues({});
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(colorSchemeSeed: const Color(0xff00695c), useMaterial3: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.25)),
          child: Directionality(textDirection: TextDirection.rtl, child: child!)),
        home: Inbox(service: _PlatformApi('responsive'))));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المحادثات')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('بحث وتصفية'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'العملاء'));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('inbox-actions-customer:1:12'));
      final avatar = find.byKey(const ValueKey('inbox-profile-customer:1:12'));
      final name = find.text('عميل تجريبي');
      expect(tester.getRect(avatar).right, lessThanOrEqualTo(tester.getRect(name).left));
      expect(tester.getRect(name).right, lessThanOrEqualTo(tester.getRect(button).left));
      await tester.tap(button);
      await tester.pumpAndSettle();
      final menu = find.byKey(const ValueKey('inbox-action-menu'));
      expect(menu, findsOneWidget);
      expect(find.text('إنشاء فاتورة بيع'), findsOneWidget);
      expect(find.text('كشف الحساب'), findsOneWidget);
      expect(find.text('فواتير المورد'), findsNothing);
      expect(find.text('السندات وطلبات القبض والصرف'), findsNothing);
      final bounds = tester.getRect(menu);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.top, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(size.width));
      expect(bounds.bottom, lessThanOrEqualTo(size.height));
      await tester.tap(find.byKey(const ValueKey('inbox-action-profile')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final sheet = find.byKey(const ValueKey('subscriber-profile'));
      final scroll = find.descendant(of: sheet, matching: find.byType(Scrollable));
      final expand = find.byKey(const ValueKey('inbox-expand-profile'));
      await tester.scrollUntilVisible(expand, 100, scrollable: scroll);
      await tester.pumpAndSettle();
      await tester.ensureVisible(expand);
      await tester.pumpAndSettle();
      if (find.text('توسيع المعلومات').evaluate().isNotEmpty) {
        await tester.tap(expand);
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('طي المعلومات'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('search queries scoped server directories and native memberships, with debounce', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _PlatformApi('search');
    await tester.pumpWidget(MaterialApp(home: Inbox(service: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المحادثات')));
    await tester.pumpAndSettle();
    expect(find.text('عميل بعيد'), findsNothing);
    await tester.tap(find.byTooltip('بحث وتصفية'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'ب');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(field, 'بعيد');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.queries, contains('بعيد'));
    expect(api.queries, isNot(contains('ب')));
    expect(find.text('عميل بعيد'), findsOneWidget);
    expect(find.text('مستخدم بعيد'), findsOneWidget);
    expect(find.text('عميل تجريبي'), findsNothing);
    await tester.tap(find.byTooltip('مسح البحث'));
    await tester.pumpAndSettle();
    expect(find.text('عميل تجريبي'), findsOneWidget);
    expect(find.text('عميل بعيد'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('long action menu keeps account header visible while scrolling', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(home: Inbox(service: _PlatformApi('long', manyActions: true))));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المحادثات')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('بحث وتصفية'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'العملاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('inbox-actions-customer:1:12')));
    await tester.pumpAndSettle();
    final menu = find.byKey(const ValueKey('inbox-action-menu'));
    final close = find.byTooltip('إغلاق الإجراءات');
    final previous = tester.getCenter(close);
    expect(find.text('العمليات'), findsOneWidget);
    expect(find.text('الحساب والمال'), findsOneWidget);
    final scroll = find.descendant(of: menu, matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('inbox-action-profile')), 200, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(tester.getCenter(close), previous);
    expect(tester.takeException(), isNull);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}