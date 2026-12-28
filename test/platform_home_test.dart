import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/discuss_screens.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class _PlatformApi extends OdooDiscuss {
  _PlatformApi(this.account, {this.manyActions = false}) : super('http://127.0.0.1:8070');
  final String account;
  final bool manyActions;
  @override String? get navigationPreferenceKey => 'navigation-test-$account';
  @override Future<List<({int id, String name, bool manager, bool invoice})>> workspaces() async => [
    (id: 1, name: 'متجري الأول', manager: true, invoice: true),
    (id: 2, name: 'متجري الثاني', manager: true, invoice: false),
    (id: 3, name: 'جهة توظيف', manager: false, invoice: false),
  ];
  @override Future<MerchantChatAccountsPage> merchantAccounts({int? companyId, int? before}) async {
    expect(companyId, isNull);
    return const MerchantChatAccountsPage([MerchantChatAccount(24, 9, 'متجر أتسوق منه')], null);
  }
  @override Future<List<Conversation>> conversations({int offset = 0}) async => [
    const Conversation(7, 'مستخدم تجريبي', 'chat', 3, presence: 'online', lastText: 'رسالة تجريبية'),
  ];
  final queries = <String>[];
  @override Future<Map> inboxDirectory(String kind, {int? company, int? before, String? attention, String query = ''}) async {
    if (kind == 'customer' && company == 1) queries.add(query);
    return {'rows': [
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
    expect(kind, 'customer');
    expect(resource, 12);
    expect(company, 1);
    return {'name': 'عميل تجريبي', 'gross_receivable': 1200, 'unapplied_credit': 50,
      'currency': 'YER', 'credit_limit': 5000, 'net_receivable': 1150};
  }
}

void main() {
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
    await tester.tap(find.widgetWithText(ChoiceChip, 'العملاء'));
    await tester.pumpAndSettle();
    expect(find.text('عميل تجريبي'), findsOneWidget);
    expect(find.text('مستخدم تجريبي'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('inbox-profile-customer:1:12')));
    await tester.pumpAndSettle();
    expect(find.text('المستحق على العميل'), findsOneWidget);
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
      await tester.tap(find.widgetWithText(ChoiceChip, 'العملاء'));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('inbox-actions-customer:1:12'));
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
      final sheet = find.byType(DraggableScrollableSheet);
      final scroll = find.descendant(of: sheet, matching: find.byType(Scrollable));
      final expand = find.byKey(const ValueKey('inbox-expand-profile'));
      await tester.scrollUntilVisible(expand, 100, scrollable: scroll);
      await tester.pumpAndSettle();
      await tester.ensureVisible(expand);
      await tester.pumpAndSettle();
      // Dragging the sheet to full height can reveal details before pressing the button.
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