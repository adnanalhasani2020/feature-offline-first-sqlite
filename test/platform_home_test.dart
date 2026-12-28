import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/discuss_screens.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class _PlatformApi extends OdooDiscuss {
  _PlatformApi(this.account) : super('http://127.0.0.1:8070');
  final String account;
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
  @override Future<List<Conversation>> conversations({int offset = 0}) async => [];
}

void main() {
  testWidgets('five destinations, separate owned work and shopping, chat shortcuts and persisted favorites', (tester) async {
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
    expect(find.text('الذكاء الاصطناعي'), findsOneWidget);
    expect(find.text('محادثات التجار'), findsOneWidget);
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
}
