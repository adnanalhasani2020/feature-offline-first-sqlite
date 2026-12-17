import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/merchant_chat.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class ChatStub implements MerchantChatService {
  final sent = <String>[];
  @override
  Future<int?> merchantCompany() async => null;
  @override
  Future<MerchantChatAccountsPage> merchantAccounts({int? companyId, int? before}) async =>
      const MerchantChatAccountsPage([], null);
  @override
  Future<List<ChatMessage>> merchantMessages(int account, {int? companyId, int? before}) async => [];
  @override
  Future<void> merchantSend(int account, String text, String requestKey, {int? companyId}) async {
    sent.add(text);
  }
}

void main() {
  late ChatStub service;
  Future<void> open(WidgetTester tester, {int? company, bool family = false}) async {
    service = ChatStub();
    await tester.pumpWidget(MaterialApp(home: MerchantAccountThread(
      service: service, account: const MerchantChatAccount(1, 2, 'النور'),
      company: company, familyMode: family)));
    await tester.pumpAndSettle();
  }

  Future<void> insert(WidgetTester tester) async {
    final button = find.text('إضافة إلى المسودة');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(button), alignment: 0.5);
    await tester.pumpAndSettle();
    expect(button.hitTestable(), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('customer can review, append and explicitly send', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'السلام عليكم');
    await tester.tap(find.byTooltip('استفسار عن صنف'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'سكر');
    await tester.tap(find.byTooltip('زيادة الكمية'));
    await tester.tap(find.text('كيلو'));
    await tester.pumpAndSettle();
    await insert(tester);
    expect(service.sent, isEmpty);
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(service.sent.single, startsWith('السلام عليكم\nهل يتوفر سكر؟'));
    expect(service.sent.single, contains('2 كيلو'));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('unavailable reply excludes previous price', (tester) async {
    await open(tester, company: 2);
    await tester.tap(find.byTooltip('رد عن صنف'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'رز');
    await tester.enterText(find.byType(TextField).last, '500 ريال');
    await tester.tap(find.text('غير متوفر'));
    await tester.pumpAndSettle();
    await insert(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'رز غير متوفر حالياً.');
    expect(service.sent, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('multiple inquiry lines can be added and removed before sending', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('استفسار عن صنف'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'سكر');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إضافة صنف آخر'));
    await tester.tap(find.text('إضافة صنف آخر'));
    await tester.pumpAndSettle();
    expect(find.text('الأصناف المضافة (1)'), findsOneWidget);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'رز');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إضافة صنف آخر'));
    await tester.tap(find.text('إضافة صنف آخر'));
    await tester.pumpAndSettle();
    expect(find.text('الأصناف المضافة (2)'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('حذف الصنف 1'));
    await tester.tap(find.byTooltip('حذف الصنف 1'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'زيت');
    await tester.pumpAndSettle();
    await insert(tester);
    expect(find.byTooltip('إرسال'), findsOneWidget);
    expect(service.sent, isEmpty);
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(service.sent.single, contains('هل يتوفر رز؟'));
    expect(service.sent.single, contains('هل يتوفر زيت؟'));
    expect(service.sent.single, isNot(contains('سكر')));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('family conversations have no trade controls', (tester) async {
    await open(tester, family: true);
    expect(find.byIcon(Icons.add_box_outlined), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
