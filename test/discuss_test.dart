import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/discuss_screens.dart';
import 'package:matjari_merchant/main.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class FakeDiscuss implements DiscussService {
  List<ChatContact>? chosen;
  String? group;
  @override
  Future<List<ChatContact>> findContacts(String query) async => [
    const ChatContact(2, 22, 'أحمد'), const ChatContact(3, 33, 'علي')];
  @override
  Future<Conversation> createConversation(List<ChatContact> contacts, {String? groupName}) async {
    chosen = contacts;
    group = groupName;
    return Conversation(12, groupName ?? 'أحمد', groupName == null ? 'chat' : 'group', 0);
  }
  @override
  Future<List<Conversation>> conversations({int offset = 0}) async => [];
  @override
  Future<List<ChatMessage>> messages(int channel, {int? before}) async => [];
  @override
  Future<void> send(int channel, String text) async {}
  @override
  Future<void> markRead(int channel, int message) async {}
  @override
  Future<void> logout() async {}
  @override
  void close() {}
}

void main() {
  test('native store creation response is tied to the requested result', () {
    expect(createdChannelId({'DataResponse': [{'id': 1, '_resolve': true, 'channel': 32}]}), 32);
    expect(() => createdChannelId({'DataResponse': [{'id': 2, '_resolve': true, 'channel': 32}]}),
      throwsA(isA<ChatFailure>()));
    expect(() => createdChannelId({'DataResponse': [{'id': 1, '_resolve': true, 'channel': false}]}),
      throwsA(isA<ChatFailure>()));
  });
  testWidgets('group screen submits the named selected members', (tester) async {
    final service = FakeDiscuss();
    await tester.pumpWidget(MaterialApp(home: NewConversation(service: service)));
    await tester.tap(find.text('مجموعة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'المتجر');
    await tester.enterText(find.byType(TextField).last, 'أح');
    await tester.tap(find.byTooltip('بحث'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أحمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('علي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المجموعة'));
    await tester.pumpAndSettle();
    expect(service.group, 'المتجر');
    expect(service.chosen!.map((c) => c.userId), [2, 3]);
  });
  test('origin validation rejects insecure remote servers and credentials', () {
    expect(validatedOrigin('https://example.org').host, 'example.org');
    expect(validatedOrigin('http://127.0.0.1:8069').port, 8069);
    expect(() => validatedOrigin('http://example.org'), throwsA(isA<ChatFailure>()));
    expect(() => validatedOrigin('https://user:pass@example.org'), throwsA(isA<ChatFailure>()));
    expect(() => validatedOrigin('https://example.org/path'), throwsA(isA<ChatFailure>()));
  });
  test('message HTML is converted to inert text', () {
    expect(plainBody('<p>أهلاً &amp; مرحباً</p><script>bad()</script>'), 'أهلاً & مرحباً');
    expect(plainBody(false), '');
  });
  testWidgets('Arabic login screen is visible', (tester) async {
    await tester.pumpWidget(const MerchantApp());
    await tester.pumpAndSettle();
    expect(find.text('متجري | المحادثات'), findsOneWidget);
    expect(find.text('عنوان الخادم HTTPS'), findsOneWidget);
    expect(find.text('دخول'), findsOneWidget);
  });
}
