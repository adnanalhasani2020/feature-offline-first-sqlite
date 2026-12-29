import 'dart:typed_data';
import 'package:matjari_merchant/chat/odoo_bus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/discuss_screens.dart';
import 'package:matjari_merchant/chat/chat_media.dart';
import 'package:matjari_merchant/chat/conversation_info.dart';
import 'package:matjari_merchant/chat/merchant_chat.dart';
import 'package:matjari_merchant/chat/assistant_chat.dart';
import 'package:matjari_merchant/chat/statement_panel.dart';
import 'package:matjari_merchant/chat/statement_service.dart';
import 'package:matjari_merchant/chat/voucher_reporting.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_report_panel.dart';
import 'package:matjari_merchant/chat/remote_catalog_panel.dart';
import 'package:matjari_merchant/chat/stock_admin.dart';
import 'package:matjari_merchant/chat/financial_documents.dart';
import 'package:matjari_merchant/chat/catalog_admin.dart';
import 'package:matjari_merchant/chat/catalog_admin_panel.dart';
import 'package:matjari_merchant/chat/stock_admin_panel.dart';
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

class FakeAssistant implements AssistantService {
  int? searchedAccount;
  String? searchedQuery;
  @override
  Future<MerchantChatAccountsPage> assistantMerchants({int? before}) async =>
    const MerchantChatAccountsPage([MerchantChatAccount(12, 4, 'متجر النور')], null);
  @override
  Future<AssistantCatalog> searchAssistantCatalog(int accountId, String query) async {
    searchedAccount = accountId; searchedQuery = query;
    return const AssistantCatalog([AssistantProduct(9, 'سكر', 'كيلو', 'available')], false);
  }

  String? question, selectedMerchant;
  int? selectedAccount;
  @override
  Future<AssistantReply> askAssistant(String value) async {
    question = value;
    return const AssistantReply('choose_account', 'اختر الحساب المقصود.',
      merchant: 'بقالة النور', choices: [
        AssistantChoice(1, 'بقالة النور', 'active'),
        AssistantChoice(2, 'بقالة النور', 'closed'),
      ]);
  }
  @override
  Future<AssistantReply> selectAssistantAccount(String merchant, int accountId) async {
    selectedMerchant = merchant; selectedAccount = accountId;
    return const AssistantReply('balance', 'رصيدك من أودو', merchant: 'بقالة النور',
      accountId: 2, balance: -125, currency: 'YER', date: '2026-12-16');
  }
}

class FakeExpiryAssistant extends FakeAssistant
    implements MerchantChatService, StockAdminService, StockExpiryService {
  int? company = 4;
  int warehouseCalls = 0;
  int expiryCalls = 0;
  int? reportedCompany, reportedWarehouse;
  @override
  Future<int?> merchantCompany() async => company;
  @override
  Future<List<StockWarehouse>> stockWarehouses(int company) async {
    warehouseCalls++;
    return const [StockWarehouse(8, 'مخزن البقالة')];
  }
  @override
  Future<StockExpiryPage> stockExpiry(int company, int warehouse, String status,
      int days, String query, {int after = 0}) async {
    expiryCalls++;
    reportedCompany = company; reportedWarehouse = warehouse;
    return const StockExpiryPage(true, '2026-12-17 12:00:00',
      '2027-01-16 12:00:00', [], null);
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeMerchantTools extends FakeExpiryAssistant implements CatalogAdminService {
  int catalogCalls = 0, stockCalls = 0, writes = 0;
  @override
  Future<CatalogAdminPage> adminCatalog(int company, String query, String status, {int after = 0}) async {
    catalogCalls++;
    reportedCompany = company;
    return const CatalogAdminPage([], null);
  }
  @override
  Future<CatalogAdminProduct> changeCatalog(int company, CatalogAdminProduct product,
      Map<String,dynamic> change) async {
    writes++;
    return product;
  }
  @override
  Future<StockAdminPage> stockAdminList(int company, int warehouse, String query, {int after = 0}) async {
    stockCalls++;
    reportedCompany = company; reportedWarehouse = warehouse;
    return const StockAdminPage([], null, '2026-12-17 12:00:00');
  }
}
class FakeFinancialAssistant extends FakeAssistant implements FinancialDocumentService {
  int? account;
  bool? payments;
  @override
  Future<FinancialDocumentPage> financialDocuments(int account, {required bool payments, int? before}) async {
    this.account = account; this.payments = payments;
    return const FinancialDocumentPage([], null);
  }
  @override
  Future<NativeInvoice> financialInvoice(int account, int invoice, {int after = 0}) async =>
    throw StateError('Unexpected invoice request');
}
class FakeShoppingAssistant extends FakeExpiryAssistant implements RemoteCatalogService {
  int? shoppingAccount;
  @override
  Future<RemoteCatalogPage> remoteCatalog(int account, String query, {int after = 0}) async {
    shoppingAccount = account;
    return const RemoteCatalogPage([AssistantProduct(8, 'سكر', 'كيلو', 'available')], null);
  }
}

class FakeVoucherReportAssistant extends FakeAssistant implements VoucherReportingService {
  int? account, company;
  @override
  Future<VoucherActivity> voucherActivity(int account, int? company, String start, String end) async {
    this.account = account; this.company = company;
    return VoucherActivity(start, end, const []);
  }
  @override
  Future<VoucherCounts> voucherCounts(int account, int? company) async =>
    VoucherCounts({for (final key in voucherStates.keys) key: 0}, 0, 0, 0, 0);
  @override
  Future<VoucherPage> searchVouchers(int account, int? company, VoucherFilter filter, {int? before}) async =>
    throw StateError('Unexpected search');
}

class _SuggestedTools extends OdooDiscuss {
  _SuggestedTools() : super('http://127.0.0.1:8070');

  @override
  Future<Object?> composeAssistant(String text, List<String> contextLines) async =>
      {'text': text, 'fields': [], 'actions': text == 'البيع والتسوق'
          ? ['shopping'] : ['shopping', 'stock']};
}

Future<void> _sendCommand(WidgetTester tester, String command) async {
  await tester.enterText(find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'اكتب رسالتك…'), command);
  await tester.tap(find.byTooltip('إرسال السؤال'));
}

void main() {
  testWidgets('Only the latest contextual shortcuts appear without changing command routing', (tester) async {
    final service = _SuggestedTools();
    addTearDown(service.close);
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    expect(find.byType(ActionChip), findsNothing);
    await _sendCommand(tester, 'البيع والتسوق');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'التسوق'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'إدارة المخزون'), findsNothing);
    expect(merchantAssistantTool('إدارة المخزون'), MerchantAssistantTool.stock);
    expect(merchantToolSpec(MerchantAssistantTool.shopping).group, AssistantToolGroup.commerce);
    expect(merchantToolSpec(MerchantAssistantTool.stock).group, AssistantToolGroup.inventory);
    await _sendCommand(tester, 'كل الأدوات');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'التسوق'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'إدارة المخزون'), findsOneWidget);
  });
  test('assistant registry covers every tool and aliases are unambiguous', () {
    expect(assistantTools.map((s) => s.tool).toSet(), MerchantAssistantTool.values.toSet());
    expect(assistantTools.length, MerchantAssistantTool.values.length);
    final commands = <String>{};
    for (final spec in assistantTools) {
      expect(spec.title, isNotEmpty);
      for (final command in [spec.label, ...spec.aliases]) {
        expect(commands.add(normalizeMerchantCommand(command)), isTrue);
        expect(merchantAssistantTool(command), spec.tool);
      }
      expect(isAccountTool(spec.tool), spec.accountScoped);
    }
  });
  test('statement chart uses native period movements rather than balances', () {
    final points = statementMovementChart(const StatementPage(company: 4, currency: 'YER',
      opening: -25, debit: 100, credit: 70, closing: 5, current: 12,
      includesLegacy: false, rows: [], next: null));
    expect(points.map((p) => p['value']).toList(), [100, 70]);
    expect(merchantAssistantTool('تقرير السندات؟'), MerchantAssistantTool.voucherReport);
    expect(merchantAssistantTool('صافي الأرباح'), MerchantAssistantTool.profitSummary);
  });
  testWidgets('voucher report opens inline for explicitly selected account', (tester) async {
    final service = FakeVoucherReportAssistant();
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await _sendCommand(tester, 'تقرير السندات');
    await tester.pumpAndSettle();
    expect(service.account, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('متجر النور — 12').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('فتح تقرير السندات'));
    await tester.pumpAndSettle();
    expect(find.byType(VoucherReportPanel), findsOneWidget);
    expect(service.account, isNull);
    await tester.ensureVisible(find.text('تحميل التقرير'));
    await tester.tap(find.text('تحميل التقرير'));
    await tester.pumpAndSettle();
    expect(service.account, 12);
    expect(service.company, isNull);
  });
  testWidgets('shopping opens scoped catalog inline and locks conversation until closed', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = FakeShoppingAssistant();
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await _sendCommand(tester, 'التسوق');
    await tester.pumpAndSettle();
    expect(service.shoppingAccount, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('متجر النور — 12').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('فتح كتالوج التاجر'));
    await tester.pumpAndSettle();
    expect(find.byType(AssistantChatPage), findsOneWidget);
    expect(find.byType(RemoteCatalogPanel), findsOneWidget);
    expect(service.shoppingAccount, 12);
    expect(tester.widget<IconButton>(find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'مسح المحادثة')).onPressed, isNull);
    expect(tester.widget<IconButton>(find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'إرسال السؤال')).onPressed, isNull);
    await tester.ensureVisible(find.text('العودة للمحادثة'));
    await tester.tap(find.text('العودة للمحادثة'));
    await tester.pumpAndSettle();
    expect(find.byType(RemoteCatalogPanel), findsNothing);
    expect(tester.widget<IconButton>(find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'مسح المحادثة')).onPressed, isNotNull);
  });
  test('customer and seller commands route to distinct scopes', () {
    expect(merchantAssistantTool('طلبات العملاء'), MerchantAssistantTool.orders);
    expect(merchantAssistantTool('فواتيري'), MerchantAssistantTool.invoices);
    expect(merchantAssistantTool('مدفوعاتي'), MerchantAssistantTool.payments);
    expect(merchantAssistantTool('كشف الحساب'), MerchantAssistantTool.statement);
    expect(merchantAssistantTool('التسوق'), MerchantAssistantTool.shopping);
    expect(merchantAssistantTool('أنشئ فاتورة بمبلغ 500'), isNull);
  });
  testWidgets('payments require explicit account selection before native read', (tester) async {
    final service = FakeFinancialAssistant();
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await _sendCommand(tester, 'مدفوعاتي');
    await tester.pumpAndSettle();
    expect(service.account, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('متجر النور — 12').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('عرض المستندات'));
    await tester.pumpAndSettle();
    expect(service.account, 12);
    expect(service.payments, isTrue);
    expect(service.question, isNull);
  });
  test('merchant tools route exact phrases without automatic mutations', () {
    expect(merchantAssistantTool('إدارة الأسعار؟'), MerchantAssistantTool.catalog);
    expect(merchantAssistantTool('جرد المخزون'), MerchantAssistantTool.stock);
    expect(merchantAssistantTool('غيّر سعر السكر إلى 500'), isNull);
    expect(merchantAssistantTool('احذف المخزون'), isNull);
  });
  testWidgets('catalog and stock reuse native panels inside assistant', (tester) async {
    final service = FakeMerchantTools();
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await _sendCommand(tester, 'إدارة الأصناف');
    await tester.pumpAndSettle();
    expect(find.byType(CatalogAdminPanel), findsOneWidget);
    expect(service.catalogCalls, 1);
    expect(service.reportedCompany, 4);
    expect(service.writes, 0);
    await _sendCommand(tester, 'إدارة المخزون');
    await tester.pumpAndSettle();
    expect(find.byType(StockAdminPanel), findsOneWidget);
    expect(service.stockCalls, 1);
    expect(service.reportedWarehouse, 8);
    expect(service.question, isNull);
    expect(service.writes, 0);
  });
  testWidgets('catalog tool denies sessions without merchant scope', (tester) async {
    final service = FakeMerchantTools()..company = null;
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await _sendCommand(tester, 'إدارة الأصناف');
    await tester.pumpAndSettle();
    expect(find.text('هذه الأداة متاحة لصاحب متجر مصرح له فقط.'), findsOneWidget);
    expect(service.catalogCalls, 0);
    expect(find.byType(CatalogAdminPanel), findsNothing);
  });
  test('local expiry recognizes explicit read-only requests only', () {
    expect(isStockExpiryQuestion('ما الأصناف التي قاربت على الانتهاء؟'), isTrue);
    expect(isStockExpiryQuestion('احذف الأصناف المنتهية'), isFalse);
    expect(isStockExpiryQuestion('كم علي عند بقالة النور؟'), isFalse);
  });
  testWidgets('assistant renders native expiry in the same conversation', (tester) async {
    final service = FakeExpiryAssistant();
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await _sendCommand(tester, 'صلاحية المنتجات');
    await tester.pumpAndSettle();
    expect(find.text('تقرير صلاحية المنتجات'), findsOneWidget);
    expect(service.question, isNull);
    expect(service.reportedCompany, 4);
    expect(service.reportedWarehouse, 8);
    expect(service.expiryCalls, 1);
    await tester.tap(find.byTooltip('مسح المحادثة'));
    await tester.pumpAndSettle();
    expect(find.text('تقرير صلاحية المنتجات'), findsNothing);
  });
  testWidgets('assistant expiry denies users without a merchant company', (tester) async {
    final service = FakeExpiryAssistant()..company = null;
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await _sendCommand(tester, 'صلاحية المنتجات');
    await tester.pumpAndSettle();
    expect(find.text('هذا التقرير متاح لصاحب متجر مصرح له فقط.'), findsOneWidget);
    expect(service.warehouseCalls, 0);
    expect(service.expiryCalls, 0);
  });
  test('assistant catalog rejects unverified pricing contracts', () {
    expect(() => parseAssistantCatalog({'products': [], 'pricing': 'model_guess', 'more': false}),
      throwsA(isA<ChatFailure>()));
    final catalog = parseAssistantCatalog({'products': [
      {'product_id': 9, 'name': 'سكر', 'unit': 'كيلو', 'availability': 'available'}
    ], 'pricing': 'native_quotation', 'more': false});
    expect(catalog.products.single.id, 9);
  });
  testWidgets('catalog search uses explicitly selected merchant account', (tester) async {
    final service = FakeAssistant();
    await tester.pumpWidget(MaterialApp(home: AssistantCatalogPage(service: service)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختر حساب التاجر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('متجر النور — 12').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'سكر');
    await tester.tap(find.byTooltip('بحث في الكتالوج'));
    await tester.pumpAndSettle();
    expect(service.searchedAccount, 12);
    expect(service.searchedQuery, 'سكر');
    expect(find.text('متوفر'), findsOneWidget);
    expect(find.text('الوحدة: كيلو'), findsOneWidget);
  });

  test('assistant cards require native typed financial values', () {
    final reply = parseAssistantReply({'kind': 'balance', 'text': 'رصيد', 'data': {
      'merchant': 'بقالة النور', 'account_id': 2, 'net_receivable': -125,
      'currency': 'YER', 'date': '2026-12-16',
    }});
    expect(reply.balance, -125);
    expect(() => parseAssistantReply({'kind': 'balance', 'text': 'رصيد', 'data': {}}),
      throwsA(isA<ChatFailure>()));
  });
  testWidgets('assistant chat asks for explicit account choice and displays credit', (tester) async {
    final service = FakeAssistant();
    await tester.pumpWidget(MaterialApp(home: AssistantChatPage(service: service)));
    await tester.enterText(find.byType(TextField), 'كم علي عند بقالة النور؟');
    await tester.tap(find.byTooltip('إرسال السؤال'));
    await tester.pumpAndSettle();
    expect(service.question, 'كم علي عند بقالة النور؟');
    expect(find.text('اختيار'), findsNWidgets(2));
    await tester.tap(find.text('اختيار').last);
    await tester.pumpAndSettle();
    expect(service.selectedAccount, 2);
    expect(service.selectedMerchant, 'بقالة النور');
    expect(find.text('رصيد لصالحك'), findsOneWidget);
    expect(find.text('125 YER'), findsOneWidget);
    await tester.tap(find.byTooltip('مسح المحادثة'));
    await tester.pumpAndSettle();
    expect(find.text('125 YER'), findsNothing);
  });

  testWidgets('family mode reuses scoped directory without merchant switch', (tester) async {
    await tester.pumpWidget(MaterialApp(home: MerchantChatDirectory(
      service: FakeMerchantChat(), familyMode: true)));
    await tester.pumpAndSettle();
    expect(find.text('محادثات الأسرة'), findsOneWidget);
    expect(find.text('عضوية معتمدة'), findsOneWidget);
    expect(find.text('عملاء مؤسستي'), findsNothing);
  });

  test('merchant retry keys have 128 bits of random input', () {
    final first = merchantRequestKey();
    expect(RegExp(r'^[a-f0-9]{32}$').hasMatch(first), isTrue);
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
    expect(find.text('إنشاء حساب'), findsOneWidget);
    expect(find.text('عنوان الخادم HTTPS'), findsOneWidget);
    expect(find.text('دخول برمز واتساب'), findsOneWidget);
    await tester.tap(find.text('كلمة المرور'));
    await tester.pumpAndSettle();
    expect(find.text('دخول'), findsOneWidget);
  });
}
