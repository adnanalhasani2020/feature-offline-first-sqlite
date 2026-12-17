import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/discuss_screens.dart';
import 'package:matjari_merchant/chat/odoo_bus.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

const conversation = Conversation(7, 'متجر الاختبار', 'chat', 0);
const existingMessage = ChatMessage(12, 'التاجر', 'رسالة سابقة', '', false, 0);

class RecoveryService implements DiscussService {
  bool failRead = false;
  int sendCalls = 0;
  @override
  Stream<BusEvent> get busEvents => const Stream<BusEvent>.empty();
  @override
  Stream<bool> get busStatus => const Stream<bool>.empty();
  @override
  bool get busConnected => false;
  @override
  int? get currentPartner => 1;
  @override
  void resumeBus() {}
  @override
  void pauseBus() {}
  @override
  void close() {}
  @override
  Future<void> markRead(int channel, int message) async {}
  @override
  Future<List<Conversation>> conversations({int offset = 0}) async {
    if (failRead) throw const ChatFailure('انقطع الاتصال');
    return [conversation];
  }
  @override
  Future<List<ChatMessage>> messages(int channel, {int? before}) async {
    if (failRead) throw const ChatFailure('انقطع الاتصال');
    return [existingMessage];
  }
  @override
  Future<void> send(int channel, String text, {int? replyTo}) async {
    sendCalls++;
    throw const ChatFailure('لم يصل تأكيد الإرسال');
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('inbox keeps previously loaded conversations on failed refresh', (tester) async {
    final service = RecoveryService();
    await tester.pumpWidget(MaterialApp(home: Inbox(service: service)));
    await tester.pumpAndSettle();
    expect(find.text('متجر الاختبار'), findsOneWidget);
    service.failRead = true;
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();
    expect(find.text('متجر الاختبار'), findsOneWidget);
    expect(find.text('انقطع الاتصال'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('thread keeps previously loaded messages on failed refresh', (tester) async {
    final service = RecoveryService();
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: service, conversation: conversation)));
    await tester.pumpAndSettle();
    expect(find.text('رسالة سابقة'), findsOneWidget);
    service.failRead = true;
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();
    expect(find.text('رسالة سابقة'), findsOneWidget);
    expect(find.text('انقطع الاتصال'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('uncertain text send retains draft and requires verification before retry', (tester) async {
    final service = RecoveryService();
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: service, conversation: conversation)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'طلب سكر');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(service.sendCalls, 1);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'طلب سكر');
    expect(tester.widget<IconButton>(find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == 'إرسال')).onPressed, isNull);
    service.failRead = true;
    await tester.tap(find.text('تحقق'));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == 'إرسال')).onPressed, isNull);
    service.failRead = false;
    await tester.tap(find.text('تحقق'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('لم تصل؛ احتفظ بالنص'));
    await tester.pumpAndSettle();
    expect(service.sendCalls, 1);
    expect(tester.widget<IconButton>(find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == 'إرسال')).onPressed, isNotNull);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'طلب سكر');
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('social conversation is readable but cannot send before provider integration', (tester) async {
    final service = RecoveryService();
    const social = Conversation(7, 'واتساب التاجر', 'om_social', 0);
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: service, conversation: social)));
    await tester.pumpAndSettle();
    expect(find.text('رسالة سابقة'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('إرسال'), findsNothing);
    expect(find.byTooltip('تسجيل صوتي'), findsNothing);
    expect(find.textContaining('عرض محادثات التواصل فقط'), findsOneWidget);
    expect(service.sendCalls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

}
