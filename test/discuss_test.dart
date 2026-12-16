import 'dart:typed_data';
import 'package:matjari_merchant/chat/odoo_bus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/discuss_screens.dart';
import 'package:matjari_merchant/chat/chat_media.dart';
import 'package:matjari_merchant/chat/conversation_info.dart';
import 'package:matjari_merchant/chat/merchant_chat.dart';
import 'package:matjari_merchant/main.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class FakeDiscuss implements DiscussService {
  List<GroupMember> members = [];
  int? removedMember;
  @override
  Future<List<GroupMember>> groupMembers(int channel, {String? search, List<int> known = const []}) async => members;
  @override
  Future<void> addGroupMember(int channel, ChatContact contact) async {}
  @override
  Future<void> removeGroupMember(int channel, int member) async {removedMember = member;}
  @override
  Future<void> changeGroupRole(int channel, int member, bool admin) async {}
  @override
  Future<void> renameGroup(int channel, String name) async {}
  @override
  Stream<BusEvent> get busEvents => const Stream.empty();
  @override
  Stream<bool> get busStatus => const Stream.empty();
  @override
  bool get busConnected => false;
  @override
  int? get currentPartner => 8;
  @override
  void resumeBus() {}
  @override
  void pauseBus() {}
  @override
  Future<void> notifyTyping(int channel, bool typing) async {}
  List<ChatContact>? chosen;
  String? group;
  int? replyId;
  String? sentText;
  List<ChatMessage> history = [];
  List<Conversation> inbox = [];
  String? reacted;
  bool? added, favorite;
  @override
  Future<void> setFavorite(int channel, bool value) async {favorite = value;}
  @override
  Future<void> setMessagePin(int channel, int message, bool pinned) async {}
  @override
  Future<List<ChatMessage>> pinnedMessages(int channel) async => history.where((m) => m.pinned).toList();
  @override
  Future<void> react(int channel, int message, String emoji, bool add) async {reacted = emoji; added = add;}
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
  Future<List<Conversation>> conversations({int offset = 0}) async => inbox;
  @override
  Future<List<ChatMessage>> messages(int channel, {int? before}) async => history;
  @override
  Future<void> send(int channel, String text, {int? replyTo}) async {replyId = replyTo; sentText = text;}
  @override
  Future<void> sendFile(int channel, String name, Uint8List bytes, {String caption = '', int? replyTo}) async {}
  @override
  Future<Uint8List> downloadFile(int channel, ChatAttachment file) async => Uint8List(0);
  @override
  Future<void> edit(int channel, int message, String text) async {}
  @override
  Future<void> remove(int channel, int message) async {}
  @override
  Future<List<ChatAttachment>> attachments(int channel, {int? before}) async => [const ChatAttachment(7, 'invoice.pdf', 'application/pdf', 1024)];
  @override
  Future<void> markRead(int channel, int message) async {}
  @override
  Future<void> logout() async {}
  @override
  void close() {}
}

class FakeMerchantChat implements MerchantChatService {
  final keys = <String>[];
  bool fail = true;
  @override
  Future<int?> merchantCompany() async => null;
  @override
  Future<MerchantChatAccountsPage> merchantAccounts({int? companyId, int? before}) async =>
    const MerchantChatAccountsPage([MerchantChatAccount(12, 4, 'متجر النور')], null);
  @override
  Future<List<ChatMessage>> merchantMessages(int account, {int? companyId, int? before}) async => [];
  @override
  Future<void> merchantSend(int account, String text, String requestKey, {int? companyId}) async {
    keys.add(requestKey);
    if (fail) throw const ChatFailure('timeout');
  }
}

void main() {
  test('merchant retry keys have 128 bits of random input', () {
    final first = merchantRequestKey();
    expect(RegExp(r'^[a-f0-9]{32}
  test('native membership parser excludes unrelated channels and reads presence', () {
    final members = parseGroupMembers({
      'discuss.channel.member': [
        {'id': 1, 'channel_id': 12, 'partner_id': 8, 'channel_role': 'owner'},
        {'id': 2, 'channel_id': 99, 'partner_id': 9},
      ],
      'res.partner': [{'id': 8, 'name': 'أحمد', 'main_user_id': 4}],
      'res.users': [{'id': 4, 'im_status': 'online'}],
    }, 12);
    expect(members.single.name, 'أحمد');
    expect(members.single.role, 'owner');
    expect(members.single.presence, 'online');
    expect(presenceLabel(''), 'الحضور غير متاح');
  });
  testWidgets('group owner can manage members after confirmation', (tester) async {
    final service = FakeDiscuss()..members = [
      const GroupMember(1, 8, 'أنا', 'owner', 'online'),
      const GroupMember(2, 9, 'أحمد', '', 'away'),
    ];
    await tester.pumpWidget(MaterialApp(home: ConversationInfo(service: service,
      conversation: const Conversation(12, 'المجموعة', 'group', 0))));
    await tester.pumpAndSettle();
    expect(find.text('إضافة عضو'), findsOneWidget);
    expect(find.text('مالك · متصل'), findsOneWidget);
    await tester.tap(find.byTooltip('إدارة العضو'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إزالة العضو'));
    await tester.pumpAndSettle();
    expect(service.removedMember, isNull);
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(service.removedMember, 2);
  });
  testWidgets('ordinary members cannot administer the group', (tester) async {
    final service = FakeDiscuss()..members = [
      const GroupMember(1, 8, 'أنا', '', ''),
      const GroupMember(2, 9, 'أحمد', 'owner', 'online'),
    ];
    await tester.pumpWidget(MaterialApp(home: ConversationInfo(service: service,
      conversation: const Conversation(12, 'المجموعة', 'group', 0))));
    await tester.pumpAndSettle();
    expect(find.text('إضافة عضو'), findsNothing);
    expect(find.byTooltip('إدارة العضو'), findsNothing);
    expect(find.byTooltip('تغيير اسم المجموعة'), findsNothing);
  });
  test('Bus invalidates message changes but not bare read receipts', () {
    final events = parseBusEvents([
      {'id': 1, 'message': {'type': 'mail.record/insert', 'payload': {
        'mail.message': [{'id': 5, 'body': 'hello'}]
      }}},
      {'id': 2, 'message': {'type': 'mail.record/insert', 'payload': {
        'discuss.channel.member': [{'id': 3, 'seen_message_id': 5}]
      }}},
      {'id': 3, 'message': {'type': 'mail.record/insert', 'payload': {
        'discuss.channel.member': [{'id': 3, 'channel_id': 12, 'partner_id': 9, 'isTyping': true}]
      }}},
    ]);
    expect(events.length, 2);
    expect(events.first.refresh, isTrue);
    expect(events.last.channel, 12);
    expect(events.last.partner, 9);
    expect(events.last.typing, isTrue);
    expect(parseBusEvents([{'internal': true, 'type': 'bus/last_id_reset'}]).single.refresh, isTrue);
    expect(parseBusEvents({'not': 'a list'}), isEmpty);
  });
  test('reaction summary uses native grouped counts and current partner', () {
    final groups = parseReactionGroups({'mail.message': [
      {'id': 7, 'reactions': [
        {'message': 7, 'content': '👍', 'count': 2, 'partners': [8, 9]},
        {'message': 99, 'content': '❤️', 'count': 1, 'partners': [8]}
      ]}
    ]}, 8);
    expect(groups[7]!.single.emoji, '👍');
    expect(groups[7]!.single.count, 2);
    expect(groups[7]!.single.mine, isTrue);
    expect(parseReactionGroups({}, 8), isEmpty);
  });
  testWidgets('favorite filter and toggle', (tester) async {
    final service = FakeDiscuss()..inbox = [
      const Conversation(1, 'أحمد', 'chat', 0, favorite: true),
      const Conversation(2, 'علي', 'chat', 0)
    ];
    await tester.pumpWidget(MaterialApp(home: Inbox(service: service)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('علي'), findsNothing);
    await tester.tap(find.byTooltip('إزالة من المفضلة'));
    await tester.pumpAndSettle();
    expect(service.favorite, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('reaction chip removes current reaction', (tester) async {
    final service = FakeDiscuss()..history = [
      const ChatMessage(51, 'أحمد', 'سؤال', '', false, 0, reactions: [ChatReaction('👍', 2, true)])
    ];
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: service,
      conversation: const Conversation(12, 'أحمد', 'chat', 0))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('👍 2'));
    await tester.pumpAndSettle();
    expect(service.reacted, '👍');
    expect(service.added, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('pinned messages screen shows pinned content', (tester) async {
    final service = FakeDiscuss()..history = [
      const ChatMessage(51, 'أحمد', 'مهم', '', false, 0, pinned: true),
      const ChatMessage(52, 'علي', 'عادي', '', false, 0)
    ];
    await tester.pumpWidget(MaterialApp(home: PinnedMessagesPage(service: service, channel: 12)));
    await tester.pumpAndSettle();
    expect(find.text('مهم'), findsOneWidget);
    expect(find.text('عادي'), findsNothing);
  });
  test('media preview allows supported raster images and audio only', () {
    expect(canPreviewImage('image/png'), isTrue);
    expect(canPreviewImage('image/svg+xml'), isFalse);
    expect(canPreviewImage('text/html'), isFalse);
    expect(canPlayAudio('audio/mp4'), isTrue);
    expect(canPlayAudio('application/pdf'), isFalse);
  });
  testWidgets('voice recorder requires an explicit start', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: VoiceRecorderPage()));
    expect(find.text('بدء التسجيل'), findsOneWidget);
    expect(find.text('استخدام التسجيل'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('voice composer is offered in a conversation', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: FakeDiscuss(),
      conversation: const Conversation(12, 'أحمد', 'chat', 0))));
    await tester.pumpAndSettle();
    expect(find.byTooltip('تسجيل صوتي'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('file limits and filename sanitation', () async {
    expect(safeFileName('../a"\r\n.pdf'), '.._a___.pdf');
    expect(safeFileName('..'), 'attachment');
    expect(await boundedFile(Stream.value([1, 2]), limit: 2), [1, 2]);
    await expectLater(boundedFile(Stream.value([1, 2, 3]), limit: 2), throwsA(isA<ChatFailure>()));
  });
  test('upload response must match its attachment and ownership token', () {
    final pending = parsePendingAttachment({'data': {'attachment_id': 8, 'store_data': {
      'ir.attachment': [{'id': 8, 'ownership_token': 'opaque'}]
    }}});
    expect(pending.id, 8);
    expect(pending.token, 'opaque');
    expect(() => parsePendingAttachment({'data': {'attachment_id': 8, 'store_data': {
      'ir.attachment': [{'id': 9, 'ownership_token': 'opaque'}]
    }}}), throwsA(isA<ChatFailure>()));
    expect(csrfFromPage('<script>var odoo = {csrf_token: "token_123"};</script>'), 'token_123');
    expect(() => csrfFromPage('<p>csrf_token: "fake"</p>'), throwsA(isA<ChatFailure>()));
  });
  test('attachment parser exposes metadata but no access tokens', () {
    final files = parseAttachments({'count': 1, 'store_data': {'ir.attachment': [
      {'id': 7, 'name': 'invoice.pdf', 'mimetype': 'application/pdf', 'file_size': 1024, 'raw_access_token': 'secret'}
    ]}});
    expect(files.single.name, 'invoice.pdf');
    expect(files.single.size, 1024);
    expect(parseAttachments({'count': 0, 'store_data': {}}), isEmpty);
    expect(() => parseAttachments({}), throwsA(isA<ChatFailure>()));
  });
  test('only own nonempty text comments may be changed', () {
    expect(const ChatMessage(1, 'أنا', 'نص', '', true, 0).canEdit, isTrue);
    expect(const ChatMessage(1, 'أحمد', 'نص', '', false, 0).canEdit, isFalse);
    expect(const ChatMessage(1, 'أنا', 'نص', '', true, 1).canEdit, isFalse);
    expect(const ChatMessage(1, 'أنا', 'نص', '', true, 0, type: 'notification').canEdit, isFalse);
  });
  testWidgets('attachment library displays file metadata', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AttachmentLibrary(service: FakeDiscuss(), channel: 12)));
    await tester.pumpAndSettle();
    expect(find.text('invoice.pdf'), findsOneWidget);
    expect(find.text('application/pdf — 1.0 KB'), findsOneWidget);
  });
  testWidgets('reply composer sends native parent id', (tester) async {
    final service = FakeDiscuss()..history = [const ChatMessage(51, 'أحمد', 'سؤال', '', false, 0)];
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: service,
      conversation: const Conversation(12, 'أحمد', 'chat', 0))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خيارات الرسالة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رد'));
    await tester.pumpAndSettle();
    expect(find.text('رد على أحمد'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'جواب');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(service.replyId, 51);
    expect(service.sentText, 'جواب');
    await tester.pumpWidget(const SizedBox.shrink());
  });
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
).hasMatch(first), isTrue);
    expect(merchantRequestKey(), isNot(first));
  });
  testWidgets('merchant chat retries use the same request key', (tester) async {
    final service = FakeMerchantChat();
    await tester.pumpWidget(MaterialApp(home: MerchantAccountThread(service: service,
      account: const MerchantChatAccount(12, 4, 'متجر النور'))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'السلام عليكم');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(service.keys.length, 1);
    service.fail = false;
    await tester.tap(find.byTooltip('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(service.keys.length, 2);
    expect(service.keys[0], service.keys[1]);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('merchant directory exposes active account titles', (tester) async {
    await tester.pumpWidget(MaterialApp(home: MerchantChatDirectory(service: FakeMerchantChat())));
    await tester.pumpAndSettle();
    expect(find.text('متجر النور'), findsOneWidget);
    expect(find.text('حساب معتمد'), findsOneWidget);
  });
  test('native membership parser excludes unrelated channels and reads presence', () {
    final members = parseGroupMembers({
      'discuss.channel.member': [
        {'id': 1, 'channel_id': 12, 'partner_id': 8, 'channel_role': 'owner'},
        {'id': 2, 'channel_id': 99, 'partner_id': 9},
      ],
      'res.partner': [{'id': 8, 'name': 'أحمد', 'main_user_id': 4}],
      'res.users': [{'id': 4, 'im_status': 'online'}],
    }, 12);
    expect(members.single.name, 'أحمد');
    expect(members.single.role, 'owner');
    expect(members.single.presence, 'online');
    expect(presenceLabel(''), 'الحضور غير متاح');
  });
  testWidgets('group owner can manage members after confirmation', (tester) async {
    final service = FakeDiscuss()..members = [
      const GroupMember(1, 8, 'أنا', 'owner', 'online'),
      const GroupMember(2, 9, 'أحمد', '', 'away'),
    ];
    await tester.pumpWidget(MaterialApp(home: ConversationInfo(service: service,
      conversation: const Conversation(12, 'المجموعة', 'group', 0))));
    await tester.pumpAndSettle();
    expect(find.text('إضافة عضو'), findsOneWidget);
    expect(find.text('مالك · متصل'), findsOneWidget);
    await tester.tap(find.byTooltip('إدارة العضو'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إزالة العضو'));
    await tester.pumpAndSettle();
    expect(service.removedMember, isNull);
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(service.removedMember, 2);
  });
  testWidgets('ordinary members cannot administer the group', (tester) async {
    final service = FakeDiscuss()..members = [
      const GroupMember(1, 8, 'أنا', '', ''),
      const GroupMember(2, 9, 'أحمد', 'owner', 'online'),
    ];
    await tester.pumpWidget(MaterialApp(home: ConversationInfo(service: service,
      conversation: const Conversation(12, 'المجموعة', 'group', 0))));
    await tester.pumpAndSettle();
    expect(find.text('إضافة عضو'), findsNothing);
    expect(find.byTooltip('إدارة العضو'), findsNothing);
    expect(find.byTooltip('تغيير اسم المجموعة'), findsNothing);
  });
  test('Bus invalidates message changes but not bare read receipts', () {
    final events = parseBusEvents([
      {'id': 1, 'message': {'type': 'mail.record/insert', 'payload': {
        'mail.message': [{'id': 5, 'body': 'hello'}]
      }}},
      {'id': 2, 'message': {'type': 'mail.record/insert', 'payload': {
        'discuss.channel.member': [{'id': 3, 'seen_message_id': 5}]
      }}},
      {'id': 3, 'message': {'type': 'mail.record/insert', 'payload': {
        'discuss.channel.member': [{'id': 3, 'channel_id': 12, 'partner_id': 9, 'isTyping': true}]
      }}},
    ]);
    expect(events.length, 2);
    expect(events.first.refresh, isTrue);
    expect(events.last.channel, 12);
    expect(events.last.partner, 9);
    expect(events.last.typing, isTrue);
    expect(parseBusEvents([{'internal': true, 'type': 'bus/last_id_reset'}]).single.refresh, isTrue);
    expect(parseBusEvents({'not': 'a list'}), isEmpty);
  });
  test('reaction summary uses native grouped counts and current partner', () {
    final groups = parseReactionGroups({'mail.message': [
      {'id': 7, 'reactions': [
        {'message': 7, 'content': '👍', 'count': 2, 'partners': [8, 9]},
        {'message': 99, 'content': '❤️', 'count': 1, 'partners': [8]}
      ]}
    ]}, 8);
    expect(groups[7]!.single.emoji, '👍');
    expect(groups[7]!.single.count, 2);
    expect(groups[7]!.single.mine, isTrue);
    expect(parseReactionGroups({}, 8), isEmpty);
  });
  testWidgets('favorite filter and toggle', (tester) async {
    final service = FakeDiscuss()..inbox = [
      const Conversation(1, 'أحمد', 'chat', 0, favorite: true),
      const Conversation(2, 'علي', 'chat', 0)
    ];
    await tester.pumpWidget(MaterialApp(home: Inbox(service: service)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('علي'), findsNothing);
    await tester.tap(find.byTooltip('إزالة من المفضلة'));
    await tester.pumpAndSettle();
    expect(service.favorite, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('reaction chip removes current reaction', (tester) async {
    final service = FakeDiscuss()..history = [
      const ChatMessage(51, 'أحمد', 'سؤال', '', false, 0, reactions: [ChatReaction('👍', 2, true)])
    ];
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: service,
      conversation: const Conversation(12, 'أحمد', 'chat', 0))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('👍 2'));
    await tester.pumpAndSettle();
    expect(service.reacted, '👍');
    expect(service.added, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('pinned messages screen shows pinned content', (tester) async {
    final service = FakeDiscuss()..history = [
      const ChatMessage(51, 'أحمد', 'مهم', '', false, 0, pinned: true),
      const ChatMessage(52, 'علي', 'عادي', '', false, 0)
    ];
    await tester.pumpWidget(MaterialApp(home: PinnedMessagesPage(service: service, channel: 12)));
    await tester.pumpAndSettle();
    expect(find.text('مهم'), findsOneWidget);
    expect(find.text('عادي'), findsNothing);
  });
  test('media preview allows supported raster images and audio only', () {
    expect(canPreviewImage('image/png'), isTrue);
    expect(canPreviewImage('image/svg+xml'), isFalse);
    expect(canPreviewImage('text/html'), isFalse);
    expect(canPlayAudio('audio/mp4'), isTrue);
    expect(canPlayAudio('application/pdf'), isFalse);
  });
  testWidgets('voice recorder requires an explicit start', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: VoiceRecorderPage()));
    expect(find.text('بدء التسجيل'), findsOneWidget);
    expect(find.text('استخدام التسجيل'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('voice composer is offered in a conversation', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: FakeDiscuss(),
      conversation: const Conversation(12, 'أحمد', 'chat', 0))));
    await tester.pumpAndSettle();
    expect(find.byTooltip('تسجيل صوتي'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('file limits and filename sanitation', () async {
    expect(safeFileName('../a"\r\n.pdf'), '.._a___.pdf');
    expect(safeFileName('..'), 'attachment');
    expect(await boundedFile(Stream.value([1, 2]), limit: 2), [1, 2]);
    await expectLater(boundedFile(Stream.value([1, 2, 3]), limit: 2), throwsA(isA<ChatFailure>()));
  });
  test('upload response must match its attachment and ownership token', () {
    final pending = parsePendingAttachment({'data': {'attachment_id': 8, 'store_data': {
      'ir.attachment': [{'id': 8, 'ownership_token': 'opaque'}]
    }}});
    expect(pending.id, 8);
    expect(pending.token, 'opaque');
    expect(() => parsePendingAttachment({'data': {'attachment_id': 8, 'store_data': {
      'ir.attachment': [{'id': 9, 'ownership_token': 'opaque'}]
    }}}), throwsA(isA<ChatFailure>()));
    expect(csrfFromPage('<script>var odoo = {csrf_token: "token_123"};</script>'), 'token_123');
    expect(() => csrfFromPage('<p>csrf_token: "fake"</p>'), throwsA(isA<ChatFailure>()));
  });
  test('attachment parser exposes metadata but no access tokens', () {
    final files = parseAttachments({'count': 1, 'store_data': {'ir.attachment': [
      {'id': 7, 'name': 'invoice.pdf', 'mimetype': 'application/pdf', 'file_size': 1024, 'raw_access_token': 'secret'}
    ]}});
    expect(files.single.name, 'invoice.pdf');
    expect(files.single.size, 1024);
    expect(parseAttachments({'count': 0, 'store_data': {}}), isEmpty);
    expect(() => parseAttachments({}), throwsA(isA<ChatFailure>()));
  });
  test('only own nonempty text comments may be changed', () {
    expect(const ChatMessage(1, 'أنا', 'نص', '', true, 0).canEdit, isTrue);
    expect(const ChatMessage(1, 'أحمد', 'نص', '', false, 0).canEdit, isFalse);
    expect(const ChatMessage(1, 'أنا', 'نص', '', true, 1).canEdit, isFalse);
    expect(const ChatMessage(1, 'أنا', 'نص', '', true, 0, type: 'notification').canEdit, isFalse);
  });
  testWidgets('attachment library displays file metadata', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AttachmentLibrary(service: FakeDiscuss(), channel: 12)));
    await tester.pumpAndSettle();
    expect(find.text('invoice.pdf'), findsOneWidget);
    expect(find.text('application/pdf — 1.0 KB'), findsOneWidget);
  });
  testWidgets('reply composer sends native parent id', (tester) async {
    final service = FakeDiscuss()..history = [const ChatMessage(51, 'أحمد', 'سؤال', '', false, 0)];
    await tester.pumpWidget(MaterialApp(home: ChatThread(service: service,
      conversation: const Conversation(12, 'أحمد', 'chat', 0))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خيارات الرسالة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رد'));
    await tester.pumpAndSettle();
    expect(find.text('رد على أحمد'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'جواب');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(service.replyId, 51);
    expect(service.sentText, 'جواب');
    await tester.pumpWidget(const SizedBox.shrink());
  });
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
