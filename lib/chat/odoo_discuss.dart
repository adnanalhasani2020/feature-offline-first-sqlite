import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math';
import 'odoo_bus.dart';
import 'assistant_intents.dart';
import 'assistant_history.dart';
import '../auth/session_store.dart';
import '../auth/phone_identity.dart';
import '../setup/store_setup.dart' show StoreSetup;
import 'statement_service.dart';
import 'financial_documents.dart';
import 'voucher_service.dart';
import 'voucher_proofs.dart';
import 'voucher_approval.dart';
import 'voucher_settlement.dart';
import 'voucher_reversal.dart';
import 'voucher_reporting.dart';
import 'voucher_recovery.dart';
import 'voucher_purchase_allocations.dart';
import 'catalog_admin.dart';
import 'stock_admin.dart';
import 'receivables_dashboard.dart';
import 'profit_summary.dart';
import 'package:html/parser.dart' as html;

class ChatFailure implements Exception {
  final String message;
  const ChatFailure(this.message);
  @override
  String toString() => message;
}

Uri validatedOrigin(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty ||
      uri.hasQuery || uri.hasFragment || (uri.path.isNotEmpty && uri.path != '/') ||
      (uri.scheme != 'https' && !(uri.scheme == 'http' &&
          ['localhost', '127.0.0.1', '::1'].contains(uri.host)))) {
    throw const ChatFailure('أدخل عنوان HTTPS لخادم أودو، أو عنوان localhost للاختبار.');
  }
  return uri;
}

String plainBody(Object? body) {
  if (body is! String) return '';
  final document = html.parseFragment(body);
  for (final element in document.querySelectorAll('script,style,iframe,object')) {
    element.remove();
  }
  return document.text ?? '';
}

class Conversation {
  final int id, unread;
  final String name, type;
  final bool favorite;
  final String lastText, lastDate, presence, photo, lastSeen;
  const Conversation(this.id, this.name, this.type, this.unread, {this.favorite = false,
    this.lastText = '', this.lastDate = '', this.presence = '', this.photo = '', this.lastSeen = ''});
}

const chatEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

class ChatReaction {
  final String emoji;
  final int count;
  final bool mine;
  const ChatReaction(this.emoji, this.count, this.mine);
}

Map<int, List<ChatReaction>> parseReactionGroups(Object? result, int partner) {
  final parsed = <int, List<ChatReaction>>{};
  if (result is! Map || result['mail.message'] is! List) return parsed;
  for (final message in result['mail.message'] as List) {
    if (message is! Map || message['id'] is! int || message['reactions'] is! List) continue;
    parsed[message['id'] as int] = [
      for (final group in message['reactions'] as List)
        if (group is Map && group['content'] is String && group['count'] is int &&
            (group['count'] as int) > 0 && group['message'] == message['id'])
          ChatReaction(group['content'] as String, group['count'] as int,
            group['partners'] is List && (group['partners'] as List).contains(partner))
    ];
  }
  return parsed;
}

class ChatMessage {
  final int id;
  final String author, body, date;
  final bool mine;
  final int attachments;
  final int? parentId;
  final String type;
  final bool pinned;
  final List<ChatReaction> reactions;
  const ChatMessage(this.id, this.author, this.body, this.date, this.mine, this.attachments, {this.parentId, this.type = 'comment', this.pinned = false, this.reactions = const []});
  bool get canEdit => mine && type == 'comment' && attachments == 0 && body.trim().isNotEmpty;
}

class ChatContact {
  final int userId, partnerId;
  final String name;
  const ChatContact(this.userId, this.partnerId, this.name);
}

int createdChannelId(Object? data) {
  if (data is Map && data['DataResponse'] is List) {
    for (final row in data['DataResponse'] as List) {
      if (row is Map && row['id'] == 1 && row['_resolve'] == true &&
          row['channel'] is int && (row['channel'] as int) > 0) {
        return row['channel'] as int;
      }
    }
  }
  throw const ChatFailure('لم يصل تأكيد الإنشاء. حدّث القائمة قبل إعادة المحاولة.');
}

class ChatAttachment {
  final int id, size;
  final String name, mime;
  const ChatAttachment(this.id, this.name, this.mime, this.size);
}

List<ChatAttachment> parseAttachments(Object? value) {
  if (value is! Map || value['store_data'] is! Map || value['count'] is! int) {
    throw const ChatFailure('تعذر قراءة قائمة المرفقات.');
  }
  final rows = (value['store_data'] as Map)['ir.attachment'];
  if (rows == null && value['count'] == 0) return [];
  if (rows is! List) throw const ChatFailure('صيغة المرفقات غير متوقعة.');
  return [
    for (final row in rows)
      if (row is Map && row['id'] is int && row['name'] is String)
        ChatAttachment(row['id'] as int, row['name'] as String,
          row['mimetype'] is String ? row['mimetype'] as String : '',
          row['file_size'] is int ? row['file_size'] as int : 0)
  ];
}

const maxChatFileBytes = 8 * 1024 * 1024;

String safeFileName(String name) {
  final clean = name.replaceAll(RegExp(r'[/\\\x00-\x1f\x7f"]'), '_').trim();
  if (clean.isEmpty || clean == '.' || clean == '..') return 'attachment';
  return clean.length > 150 ? clean.substring(0, 150) : clean;
}

Future<Uint8List> boundedFile(Stream<List<int>> stream, {int limit = maxChatFileBytes}) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (builder.length + chunk.length > limit) {
      throw const ChatFailure('حجم الملف يتجاوز الحد المسموح.');
    }
    builder.add(chunk);
  }
  return builder.takeBytes();
}

String csrfFromPage(String page) {
  final doc = html.parse(page);
  for (final script in doc.querySelectorAll('script')) {
    final token = RegExp(r'''csrf_token\s*:\s*["']([A-Za-z0-9_+=:/.-]+)["']''').firstMatch(script.text)?.group(1);
    if (token != null) return token;
  }
  throw const ChatFailure('تعذر الحصول على رمز حماية رفع الملفات من أودو.');
}

class PendingAttachment {
  final int id;
  final String token;
  const PendingAttachment(this.id, this.token);
}

PendingAttachment parsePendingAttachment(Object? result) {
  if (result is Map && result['error'] == null && result['data'] is Map) {
    final data = result['data'] as Map;
    final store = data['store_data'];
    final id = data['attachment_id'];
    if (id is int && id > 0 && store is Map && store['ir.attachment'] is List) {
      for (final row in store['ir.attachment'] as List) {
        if (row is Map && row['id'] == id && row['ownership_token'] is String &&
            (row['ownership_token'] as String).isNotEmpty) {
          return PendingAttachment(id, row['ownership_token'] as String);
        }
      }
    }
  }
  throw const ChatFailure('لم يؤكد أودو رفع الملف. لم تُرسل رسالة.');
}

class GroupMember {
  final int id, partnerId;
  final String name, role, presence;
  const GroupMember(this.id, this.partnerId, this.name, this.role, this.presence);
}

List<GroupMember> parseGroupMembers(Object? data, int channel) {
  if (data is! Map) throw const ChatFailure('تعذر قراءة أعضاء المحادثة.');
  final rows = data['discuss.channel.member'];
  if (rows is! List) return [];
  final partners = <int, Map>{};
  final users = <int, Map>{};
  for (final row in data['res.partner'] is List ? data['res.partner'] as List : []) {
    if (row is Map && row['id'] is int) partners[row['id'] as int] = row;
  }
  for (final row in data['res.users'] is List ? data['res.users'] as List : []) {
    if (row is Map && row['id'] is int) users[row['id'] as int] = row;
  }
  return [
    for (final row in rows)
      if (row is Map && row['id'] is int && row['channel_id'] == channel)
        GroupMember(row['id'] as int, row['partner_id'] is int ? row['partner_id'] as int : 0,
          partners[row['partner_id']]?['name']?.toString() ?? 'عضو',
          row['channel_role'] is String ? row['channel_role'] as String : '',
          users[partners[row['partner_id']]?['main_user_id']]?['im_status']?.toString() ?? '')
  ];
}

abstract class DiscussService {
  Future<List<GroupMember>> groupMembers(int channel, {String? search, List<int> known = const []});
  Future<void> addGroupMember(int channel, ChatContact contact);
  Future<void> removeGroupMember(int channel, int member);
  Future<void> changeGroupRole(int channel, int member, bool admin);
  Future<void> renameGroup(int channel, String name);
  Stream<BusEvent> get busEvents;
  Stream<bool> get busStatus;
  bool get busConnected;
  int? get currentPartner;
  void resumeBus();
  void pauseBus();
  Future<void> notifyTyping(int channel, bool typing);
  Future<void> setFavorite(int channel, bool favorite);
  Future<void> setMessagePin(int channel, int message, bool pinned);
  Future<List<ChatMessage>> pinnedMessages(int channel);
  Future<void> react(int channel, int message, String emoji, bool add);
  Future<void> sendFile(int channel, String name, Uint8List bytes, {String caption = '', int? replyTo});
  Future<Uint8List> downloadFile(int channel, ChatAttachment file);
  Future<List<ChatAttachment>> attachments(int channel, {int? before});
  Future<void> edit(int channel, int message, String text);
  Future<void> remove(int channel, int message);
  Future<List<ChatContact>> findContacts(String query);
  Future<Conversation> createConversation(List<ChatContact> contacts, {String? groupName});
  Future<List<Conversation>> conversations({int offset = 0});
  Future<List<ChatMessage>> messages(int channel, {int? before});
  Future<void> send(int channel, String text, {int? replyTo});
  Future<void> markRead(int channel, int message);
  Future<void> logout();
  void close();
}

class MerchantChatAccount {
  final int id, companyId;
  final String name;
  const MerchantChatAccount(this.id, this.companyId, this.name);
}

class MerchantChatAccountsPage {
  final List<MerchantChatAccount> rows;
  final int? next;
  const MerchantChatAccountsPage(this.rows, this.next);
}

abstract class MerchantChatService {
  Future<int?> merchantCompany();
  Future<MerchantChatAccountsPage> merchantAccounts({int? companyId, int? before});
  Future<List<ChatMessage>> merchantMessages(int account, {int? companyId, int? before});
  Future<void> merchantSend(int account, String text, String requestKey, {int? companyId});
}

class FamilyChatAdapter implements MerchantChatService {
  final OdooDiscuss session;
  const FamilyChatAdapter(this.session);
  @override
  Future<int?> merchantCompany() async => null;
  @override
  Future<MerchantChatAccountsPage> merchantAccounts({int? companyId, int? before}) async {
    if (companyId != null) throw const ChatFailure('نطاق الأسرة غير صالح.');
    final data = await session._rpc('/family/v1/chat/directory', {
      if (before != null) 'before_id': before
    });
    if (data is! Map || data['rows'] is! List) throw const ChatFailure('تعذر تحميل محادثات الأسرة.');
    final rows = <MerchantChatAccount>[];
    for (final row in data['rows'] as List) {
      if (row is Map && row['id'] is int && row['family_id'] is int && row['name'] is String && row['family'] is String) {
        rows.add(MerchantChatAccount(row['id'] as int, row['family_id'] as int,
          row['name'].toString() + ' — ' + row['family'].toString()));
      }
    }
    return MerchantChatAccountsPage(rows, data['next_before_id'] is int ? data['next_before_id'] as int : null);
  }
  @override
  Future<List<ChatMessage>> merchantMessages(int account, {int? companyId, int? before}) async {
    if (companyId != null) throw const ChatFailure('نطاق الأسرة غير صالح.');
    final data = await session._rpc('/family/v1/chat/messages', {
      'membership_id': account, if (before != null) 'before_id': before
    });
    if (data is! Map || data['rows'] is! List) throw const ChatFailure('تعذر فتح محادثة الأسرة.');
    final messages = <ChatMessage>[
      for (final row in data['rows'] as List)
        if (row is Map && row['id'] is int && row['mine'] is bool)
          ChatMessage(row['id'] as int, row['author'].toString(), plainBody(row['body']),
            row['date'].toString(), row['mine'] as bool, 0)
    ];
    if (before == null && messages.isNotEmpty) unawaited(session.inboxRead( 'family' , account,
      messages.map((m) => m.id).reduce(max), company: companyId));
    return messages;
  }
  @override
  Future<void> merchantSend(int account, String text, String requestKey, {int? companyId}) async {
    if (companyId != null) throw const ChatFailure('نطاق الأسرة غير صالح.');
    final data = await session._rpc('/family/v1/chat/send', {
      'membership_id': account, 'text': text.trim(), 'request_key': requestKey,
    });
    if (data is! Map || data['id'] is! int || data['mine'] != true) {
      throw const ChatFailure('لم يصل تأكيد الإرسال.');
    }
  }
}

class AssistantChoice {
  final int id;
  final String merchant, state;
  const AssistantChoice(this.id, this.merchant, this.state);
}

class AssistantReply {
  final String kind, text;
  final String? merchant, currency, date;
  final num? balance;
  final int? accountId;
  final List<AssistantChoice> choices;
  const AssistantReply(this.kind, this.text, {this.merchant, this.currency, this.date,
    this.balance, this.accountId, this.choices = const []});
}

AssistantReply parseAssistantReply(Object? data) {
  if (data is! Map || data['text'] is! String) throw const ChatFailure('استجابة المساعد غير صالحة.');
  final text = data['text'] as String;
  switch (data['kind']) {
    case 'help':
    case 'notice':
      return AssistantReply(data['kind'] as String, text);
    case 'balance':
      final row = data['data'];
      if (row is Map && row['merchant'] is String && row['currency'] is String &&
          row['date'] is String && row['account_id'] is int && row['net_receivable'] is num &&
          (row['net_receivable'] as num).isFinite) {
        return AssistantReply('balance', text, merchant: row['merchant'] as String,
          currency: row['currency'] as String, date: row['date'] as String,
          balance: row['net_receivable'] as num, accountId: row['account_id'] as int);
      }
      break;
    case 'choose_account':
      if (data['merchant'] is String && data['choices'] is List) {
        final choices = <AssistantChoice>[];
        for (final row in data['choices'] as List) {
          if (row is Map && row['account_id'] is int && row['merchant'] is String && row['state'] is String) {
            choices.add(AssistantChoice(row['account_id'] as int, row['merchant'] as String, row['state'] as String));
          }
        }
        if (choices.isNotEmpty) return AssistantReply('choose_account', text,
          merchant: data['merchant'] as String, choices: choices);
      }
      break;
  }
  throw const ChatFailure('تعذر التحقق من استجابة المساعد.');
}

class SaleUnit {
  final int id;
  final String name;
  final num baseQuantity;
  const SaleUnit(this.id,this.name,this.baseQuantity);
}
class AssistantProduct {
  final int id;
  final String name, unit;
  final String? availability;
  final num? availableQuantity;
  final int? baseUnitId;
  final List<SaleUnit> saleUnits;
  const AssistantProduct(this.id, this.name, this.unit, this.availability,
    {this.availableQuantity,this.baseUnitId,this.saleUnits=const []});
}

class AssistantCatalog {
  final List<AssistantProduct> products;
  final bool more;
  const AssistantCatalog(this.products, this.more);
}

AssistantCatalog parseAssistantCatalog(Object? data) {
  if (data is! Map || data['products'] is! List || data['pricing'] != 'native_quotation' || data['more'] is! bool) {
    throw const ChatFailure('تعذر التحقق من الكتالوج.');
  }
  final rows = <AssistantProduct>[];
  for (final row in data['products'] as List) {
    if (row is! Map || row['product_id'] is! int || (row['product_id'] as int) <= 0 ||
        row['name'] is! String || row['unit'] is! String) {
      throw const ChatFailure('استجابة الكتالوج غير صالحة.');
    }
    final availability = row['availability'];
    rows.add(AssistantProduct(row['product_id'] as int, row['name'] as String, row['unit'] as String,
      availability is String && ['available', 'out_of_stock', 'not_tracked'].contains(availability) ? availability : null));
  }
  return AssistantCatalog(rows, data['more'] as bool);
}

abstract class AssistantService {
  Future<MerchantChatAccountsPage> assistantMerchants({int? before});
  Future<AssistantCatalog> searchAssistantCatalog(int accountId, String query);
  Future<AssistantReply> askAssistant(String question);
  Future<AssistantReply> selectAssistantAccount(String merchant, int accountId);
}

class RemoteCatalogPage {
  final List<AssistantProduct> products;
  final int? next;
  final int? quantityPrecision;
  final String? availabilityAsOf;
  const RemoteCatalogPage(this.products, this.next, {this.quantityPrecision, this.availabilityAsOf});
}

RemoteCatalogPage parseRemoteCatalog(Object? data, int after) {
  if (data is! Map || data['pricing'] != 'native_quotation' ||
      data['rows'] is! List || (data['rows'] as List).length > 50) {
    throw const ChatFailure('استجابة كتالوج غير صالحة.');
  }
  final hasSnapshot = data['availability_source'] == 'warehouse_snapshot' &&
      data['availability_guaranteed'] == false &&
      data['availability_as_of'] is String &&
      RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(data['availability_as_of'] as String) &&
      DateTime.tryParse('${data['availability_as_of']}Z') != null;
  final products = <AssistantProduct>[];
  var last = after;
  for (final row in data['rows'] as List) {
    if (row is! Map || row['id'] is! int || (row['id'] as int) <= last ||
        row['name'] is! String || row['unit'] is! String ||
        (row['name'] as String).isEmpty || (row['unit'] as String).isEmpty) {
      throw const ChatFailure('استجابة كتالوج غير صالحة.');
    }
    last = row['id'] as int;
    final status = hasSnapshot && ['available','out_of_stock','not_tracked'].contains(row['availability'])
        ? row['availability'] as String : null;
    final rawQuantity = row['available_quantity'];
    final quantity = rawQuantity is num && rawQuantity.isFinite && rawQuantity >= 0 &&
      ((status == 'available' && rawQuantity > 0) || (status == 'out_of_stock' && rawQuantity == 0))
      ? rawQuantity : null;
    final baseId=row['base_unit_id'];
    final rawUnits=row['sale_units'];
    final units=<SaleUnit>[];
    if(baseId!=null||rawUnits!=null){
      if(baseId is! int||baseId<=0||rawUnits is! List||rawUnits.isEmpty||rawUnits.length>50){
        throw const ChatFailure('وحدات البيع غير صالحة.');
      }
      final ids=<int>{};
      for(final u in rawUnits){
        if(u is! Map||u['id'] is! int||(u['id'] as int)<=0||!ids.add(u['id'] as int)||
          u['name'] is! String||(u['name'] as String).trim().isEmpty||
          u['base_quantity'] is! num||!(u['base_quantity'] as num).isFinite||(u['base_quantity'] as num)<=0){
          throw const ChatFailure('وحدة بيع غير صالحة.');
        }
        units.add(SaleUnit(u['id'] as int,u['name'] as String,u['base_quantity'] as num));
      }
      if(!units.any((u)=>u.id==baseId&&u.baseQuantity==1&&u.name==row['unit'])){
        throw const ChatFailure('وحدة المخزون غير صالحة.');
      }
    }
    products.add(AssistantProduct(last, row['name'] as String, row['unit'] as String, status,
      availableQuantity: quantity,baseUnitId:baseId as int?,saleUnits:List.unmodifiable(units)));
  }
  final next = data['next_after_id'];
  if (next != null && (next is! int || next != last || next <= after)) {
    throw const ChatFailure('تعذر متابعة الكتالوج.');
  }
  final precision = data['quantity_precision'];
  if (precision != null && (precision is! int || precision < 0 || precision > 15)) {
    throw const ChatFailure('دقة الكميات غير صالحة.');
  }
  return RemoteCatalogPage(products, next as int?, quantityPrecision: precision as int?,
    availabilityAsOf: hasSnapshot ? data['availability_as_of'] as String : null);
}

abstract class RemoteCatalogService {
  Future<RemoteCatalogPage> remoteCatalog(int account, String query, {int after = 0});
}

class RemoteOrderOptions {
  final List<String> fulfillment, paymentMethods;
  final String? address;
  const RemoteOrderOptions(this.fulfillment, this.paymentMethods, this.address);
}

RemoteOrderOptions parseRemoteOrderOptions(Object? data) {
  if (data is! Map || data['fulfillment'] is! List ||
      data['payment_methods'] is! List ||
      data['cash_checkout_supported'] != false ||
      data['bank_checkout_supported'] != false) {
    throw const ChatFailure('تعذر التحقق من خيارات الطلب.');
  }
  List<String> checked(Object? raw, List<String> allowed) {
    final list = raw as List;
    if (list.any((value) => !allowed.contains(value)) || list.toSet().length != list.length) {
      throw const ChatFailure('خيارات الطلب غير صالحة.');
    }
    return List<String>.unmodifiable(list.cast<String>());
  }
  final fulfillment = checked(data['fulfillment'], ['pickup', 'delivery']);
  final payment = checked(data['payment_methods'], ['credit', 'cash', 'bank']);
  final address = data['delivery_address'];
  String? display;
  if (fulfillment.contains('delivery')) {
    if (address is! Map || ['street', 'city', 'country'].any((key) =>
        address[key] is! String || (address[key] as String).trim().isEmpty)) {
      throw const ChatFailure('عنوان التوصيل غير مكتمل.');
    }
    display = [for (final key in ['street', 'street2', 'city', 'region', 'postal_code', 'country'])
      if (address[key] is String && (address[key] as String).isNotEmpty) address[key] as String].join('، ');
  }
  return RemoteOrderOptions(fulfillment, payment, display);
}

abstract class RemoteOrderService {
  Future<RemoteOrderOptions> remoteOrderOptions(int account);
  Future<String> submitRemoteOrder(int account, String key, Map<int, num> quantities,
      {String fulfillment = 'pickup', String paymentMethod = 'credit'});
}

abstract class RemoteUnitOrderService {
  Future<String> submitRemoteUnitOrder(int account,String key,Map<int,num> quantities,
    Map<int,int> units,{required String fulfillment,required String paymentMethod});
}

Map<String, dynamic> remoteOrderPayload(int account, String key, Map<int, num> quantities,
    {String fulfillment = 'pickup', String paymentMethod = 'credit',Map<int,int> units=const {}}) {
  if (!['pickup', 'delivery'].contains(fulfillment) ||
      !['credit', 'cash', 'bank'].contains(paymentMethod)) {
    throw const ChatFailure('خيارات الطلب غير صالحة.');
  }
  if (account <= 0 || !RegExp(r'^[a-f0-9]{32}$').hasMatch(key) ||
      quantities.isEmpty || quantities.length > 50 || units.entries.any((e)=>!quantities.containsKey(e.key)||e.value<=0||e.value>2147483647) ||
      quantities.entries.any((entry) => entry.key <= 0 || !entry.value.isFinite || entry.value <= 0 || entry.value > 100000)) {
    throw const ChatFailure('تحقق من الأصناف والكميات.');
  }
  return {'account_id': account, 'key': key,
    if (fulfillment != 'pickup') 'fulfillment': fulfillment,
    if (paymentMethod != 'credit') 'payment_method': paymentMethod,
    'lines': [
    for (final entry in quantities.entries)
      {'product_id': entry.key, 'quantity': entry.value,if(units.containsKey(entry.key))'unit_id':units[entry.key]},
  ]};
}

const merchantOrderStatuses = ['open','requested','offered','accepted','confirmed','cancelled','all'];

abstract class MerchantOrderInboxService {
  Future<Map> merchantOrderInbox(int company,String status,{int? before});
}

Map parseMerchantOrderInbox(Object? raw,int? before) {
  if(raw is! Map||raw['rows'] is! List||(raw['rows'] as List).length>25) {
    throw const ChatFailure('قائمة الطلبات غير صالحة.');
  }
  int? last=before;
  for(final row in raw['rows'] as List) {
    if(row is! Map||row['id'] is! int||(row['id'] as int)<=0||
        (last!=null&&(row['id'] as int)>=last)||
        row['account_id'] is! int||(row['account_id'] as int)<=0||
        row['customer'] is! String||(row['customer'] as String).length>250||
        row['account_state'] is! String||row['lines'] is! List||
        (row['lines'] as List).length>50) {
      throw const ChatFailure('بيانات الطلب غير صالحة.');
    }
    last=row['id'] as int;
  }
  final next=raw['next_before_id'];
  if(next!=null&&(next is! int||next<=0||(last!=null&&next>last)||(before!=null&&next>=before))) {
    throw const ChatFailure('صفحة الطلبات غير صالحة.');
  }
  return raw;
}

abstract class QuoteEditService {
  Future<RemoteCatalogPage> quoteEditCatalog(int account,int company,int order,String digest,String query,{int after=0});
  Future<Map> editQuote(int account,int company,int order,String digest,Map<String,dynamic> change);
}

Map<String,dynamic> quoteEditScope(int account,int company,int order,String digest) {
  if([account,company,order].any((v)=>v<=0||v>2147483647)||
    !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest))throw const ChatFailure('نطاق تعديل غير صالح.');
  return {'account_id':account,'company_id':company,'order_id':order,'preview_digest':digest};
}

Map<String,dynamic> quoteEditPayload(int account,int company,int order,String digest,Map<String,dynamic> change) {
  final action=change['action'];
  final keys=action=='update'?{'action','line_id','quantity','price_unit'}:
    action=='remove'?{'action','line_id'}:action=='add'?{'action','product_id','quantity'}:null;
  bool id(Object? v)=>v is int&&v>0&&v<=2147483647;
  final qty=change['quantity'],price=change['price_unit'];
  if(keys==null||change.length!=keys.length||!keys.every(change.containsKey)||
    !id(change[action=='add'?'product_id':'line_id'])||
    (action!='remove'&&!(qty is num&&qty.isFinite&&qty>0&&qty<=100000))||
    (action=='update'&&!(price is num&&price.isFinite&&price>=0&&price<=1000000000000))) {
    throw const ChatFailure('تعديل غير صالح.');
  }
  return {...quoteEditScope(account,company,order,digest),'change':Map<String,dynamic>.of(change)};
}

abstract class QuoteService {
  Future<Map> quotes(int account, int? company, int? before);
  Future<void> decideQuote(int account, int? company, int order, String action, String? digest);
}

class OdooDiscuss implements DiscussService, MerchantChatService, AssistantService, QuoteService, RemoteCatalogService, RemoteOrderService, StatementService, FinancialDocumentService, VoucherService, VoucherSubmissionService, VoucherNegotiationService, VoucherProofService, VoucherCancellationService, VoucherApprovalService, VoucherSettlementService, VoucherAllocationHistoryService, VoucherCrossCurrencyService, VoucherReversalService, VoucherReplacementService, VoucherReportingService, VoucherRecoveryService, VoucherStatusService, VoucherPurchaseAllocationService, MerchantOrderInboxService, QuoteEditService, CatalogAdminService, CatalogCreateService, CatalogImageService, RemoteUnitOrderService, CatalogSaleUnitService, StockAdminService, StockCountService, StockHistoryService, StockReceiptService, StockReceiptValidationService, SupplierReturnService, SupplierReturnDispatchService, StockScrapService, StockExpiryService, ReceivablesDashboardService, CustomerOverviewService, ProfitSummaryService {
  @override
  Future<ProfitSummary> profitSummary(int company, String start, String end) async =>
    parseProfitSummary(await _rpc('/merchant/v1/accounts/profit-summary',
      profitSummaryPayload(company, start, end)), company, start, end);

  @override
  Future<CustomerOverviewPage> customerOverview({int? before}) async =>
    parseCustomerOverview(await _rpc('/merchant/v1/accounts/overview',
      customerOverviewPayload(before: before)), before: before);

  @override
  Future<ReceivablesPage> receivablesDashboard(int company, String query, String? state, {int? before}) async =>
    parseReceivablesDashboard(await _rpc('/merchant/v1/accounts/receivables-dashboard',
      receivablesPayload(company, query, state, before: before)), company, state, before: before);

  @override
  Future<StockExpiryPage> stockExpiry(int company,int warehouse,String status,int days,String query,{int after=0})async=>
    parseStockExpiry(await _rpc('/merchant/v1/stock/expiry',
      stockExpiryPayload(company,warehouse,status,days,query,after:after)),company,warehouse,status,days,after);

  @override
  Future<StockScrapOptions> stockScrapOptions(int company,int warehouse,StockBalance product)async=>
    parseStockScrap(await _rpc('/merchant/v1/stock/scrap/options',
      stockCountScope(company,warehouse,product)),company,warehouse,product);
  @override
  Future<String> applyStockScrap(int company,int warehouse,StockBalance product,ScrapLocation row,num quantity,int reason)async=>
    parseStockScrapped(await _rpc('/merchant/v1/stock/scrap/apply',
      stockScrapPayload(company,warehouse,product,row,quantity,reason)),company,warehouse,product,row,quantity,reason);

  @override
  Future<ReturnDispatchPreview> returnDispatchOptions(int company,int warehouse,int receipt,int returned)async=>
    parseReturnDispatch(await _rpc('/merchant/v1/stock/return/dispatch/options',
      returnDispatchScope(company,warehouse,receipt,returned)),company,warehouse,receipt,returned);
  @override
  Future<void> dispatchSupplierReturn(int company,int warehouse,int receipt,int returned,ReturnDispatchPreview preview)async{
    final result=await _rpc('/merchant/v1/stock/return/dispatch',
      returnDispatchPayload(company,warehouse,receipt,returned,preview));
    validateReturnDispatched(result,company,warehouse,receipt,returned,preview);
  }

  @override
  Future<SupplierReturnOptions> supplierReturnOptions(int company,int warehouse,int receipt)async{
    if(receipt<=0||receipt>2147483647)throw const ChatFailure('الاستلام غير صالح.');
    return parseSupplierReturnOptions(await _rpc('/merchant/v1/stock/return/options',
      {...stockReceiptScope(company,warehouse),'picking_id':receipt}),company,warehouse,receipt);
  }
  @override
  Future<String> createSupplierReturn(int company,int warehouse,int receipt,SupplierReturnOptions options,Map<int,num> quantities)async=>
    parseSupplierReturnCreated(await _rpc('/merchant/v1/stock/return/create',
      supplierReturnPayload(company,warehouse,receipt,options,quantities)),company,warehouse,receipt,quantities);

  @override
  Future<StockReceiptDetail> validateReceipt(int company,int warehouse,StockReceiptDetail detail,Map<int,num> quantities)async=>
    parseValidatedReceipt(await _rpc('/merchant/v1/stock/receipt/validate',
      stockReceiptValidationPayload(company,warehouse,detail,quantities)),company,warehouse,detail,quantities);

  @override
  Future<StockReceiptPage> stockReceipts(int company,int warehouse,String status,String query,{int? before})async=>
    parseStockReceipts(await _rpc('/merchant/v1/stock/receipts',
      stockReceiptsPayload(company,warehouse,status,query,before:before)),
      company,warehouse,status,before:before);
  @override
  Future<StockReceiptDetail> stockReceipt(int company,int warehouse,int receipt)async{
    if(receipt<=0||receipt>2147483647)throw const ChatFailure('الاستلام غير صالح.');
    return parseStockReceipt(await _rpc('/merchant/v1/stock/receipt',
      {...stockReceiptScope(company,warehouse),'picking_id':receipt}),company,warehouse,receipt);
  }

  @override
  Future<StockHistoryPage> stockHistory(int company,int warehouse,StockBalance product,
    String start,String end,String direction,{int? before})async=>
    parseStockHistory(await _rpc('/merchant/v1/stock/history',
      stockHistoryPayload(company,warehouse,product,start,end,direction,before:before)),
      company,warehouse,product,start,end,direction,before:before);

  @override
  Future<StockCountOptions> stockCountOptions(int company,int warehouse,StockBalance product)async=>
    parseStockCountOptions(await _rpc('/merchant/v1/stock/count/options',
      stockCountScope(company,warehouse,product)),company,warehouse,product);
  @override
  Future<void> applyStockCount(int company,int warehouse,StockBalance product,StockCountRow row,num counted,String reason)async{
    final result=await _rpc('/merchant/v1/stock/count/apply',
      stockCountPayload(company,warehouse,product,row,counted,reason));
    validateStockCountResult(result,company,warehouse,product,row,counted);
  }

  @override
  Future<List<StockWarehouse>> stockWarehouses(int company)async{
    if(company<=0||company>2147483647)throw const ChatFailure('نطاق المخزون غير صالح.');
    return parseStockWarehouses(await _rpc('/merchant/v1/stock/warehouses',{'company_id':company}),company);
  }
  @override
  Future<StockAdminPage> stockAdminList(int company,int warehouse,String query,{int after=0})async{
    if(company<=0||warehouse<=0||after<0||after>2147483647||query.length>100)
      throw const ChatFailure('بحث المخزون غير صالح.');
    return parseStockAdminPage(await _rpc('/merchant/v1/stock/list',{
      'company_id':company,'warehouse_id':warehouse,'query':query.trim(),'after_id':after,
    }),company,warehouse,after);
  }

  @override
  Future<CatalogSaleUnitPage> catalogSaleUnits(int company,CatalogAdminProduct product,String query,{int after=0}) async {
    if(!product.canEditUnits||query.length>100||after<0||after>2147483647)throw const ChatFailure('بحث الوحدات غير صالح.');
    return parseCatalogSaleUnits(await _rpc('/merchant/v1/catalog/admin/sale-units',{
      ...catalogImageScope(company,product),'query':query.trim(),'after_id':after,
    }),product,after);
  }
  @override
  Future<CatalogAdminProduct> changeCatalogSaleUnit(int company,CatalogAdminProduct product,int unit,bool enabled) async =>
    parseCatalogSaleUnitChanged(await _rpc('/merchant/v1/catalog/admin/change',
      catalogSaleUnitChange(company,product,unit,enabled)),product);

  @override
  Future<String> submitRemoteUnitOrder(int account,String key,Map<int,num> quantities,
    Map<int,int> units,{required String fulfillment,required String paymentMethod}) async {
    final result=await _rpc('/merchant/v1/remote/submit',remoteOrderPayload(account,key,quantities,
      fulfillment:fulfillment,paymentMethod:paymentMethod,units:units));
    if(result is! Map||result['id'] is! int||(result['id'] as int)<=0||
      result['number'] is! String||(result['number'] as String).trim().isEmpty){
      throw const ChatFailure('لم يتأكد تسجيل الطلب.');
    }
    return result['number'] as String;
  }

  @override
  Future<Uint8List?> catalogImage(int company,CatalogAdminProduct product) async =>
    parseCatalogImage(await _rpc('/merchant/v1/catalog/admin/image',catalogImageScope(company,product)),product);
  @override
  Future<CatalogAdminProduct> changeCatalogImage(int company,CatalogAdminProduct product,Uint8List? bytes) async =>
    parseCatalogImageChanged(await _rpc('/merchant/v1/catalog/admin/change',
      catalogImageChange(company,product,bytes)),product,bytes!=null);

  @override
  Future<CatalogUnitsPage> catalogUnits(int company,String query,{int after=0}) async {
    if(company<=0||query.length>100||after<0||after>2147483647)throw const ChatFailure('بحث الوحدات غير صالح.');
    return parseCatalogUnits(await _rpc('/merchant/v1/catalog/admin/units',{
      'company_id':company,'query':query.trim(),'after_id':after,
    }),company,after);
  }
  @override
  Future<CatalogAdminProduct> createCatalogProduct(int company,Map<String,dynamic> draft) async {
    return parseCatalogCreated(await _rpc('/merchant/v1/catalog/admin/create',
      catalogCreatePayload(company,draft)),draft);
  }

  @override
  Future<CatalogAdminPage> adminCatalog(int company,String query,String status,{int after=0}) async {
    return parseCatalogAdminPage(await _rpc('/merchant/v1/catalog/admin/list',
      catalogAdminQuery(company,query,status,after)),company,after,status);
  }
  @override
  Future<CatalogAdminProduct> changeCatalog(int company,CatalogAdminProduct product,Map<String,dynamic> change) async {
    return parseCatalogAdminChange(await _rpc('/merchant/v1/catalog/admin/change',
      catalogAdminChange(company,product,change)),product,change);
  }

  @override
  Future<RemoteCatalogPage> quoteEditCatalog(int account,int company,int order,String digest,String query,{int after=0}) async {
    if(query.length>100||after<0||after>2147483647)throw const ChatFailure('بحث غير صالح.');
    return parseRemoteCatalog(await _rpc('/merchant/v1/remote/edit/catalog',{
      ...quoteEditScope(account,company,order,digest),'query':query.trim(),'after_id':after,
    }),after);
  }
  @override
  Future<Map> editQuote(int account,int company,int order,String digest,Map<String,dynamic> change) async {
    final raw=await _rpc('/merchant/v1/remote/edit',quoteEditPayload(account,company,order,digest,change));
    if(raw is! Map||raw['id']!=order||!['draft','sent'].contains(raw['state'])||
      raw['stage']!='requested'||raw['offer_current']!=false||raw['offer_digest']!=null||
      raw['preview_digest'] is! String||!RegExp(r'^[a-f0-9]{64}$').hasMatch(raw['preview_digest'] as String)||
      raw['lines'] is! List||(raw['lines'] as List).isEmpty||(raw['lines'] as List).length>50) {
      throw const ChatFailure('لم يؤكد أودو التعديل.');
    }
    return raw;
  }

  @override
  Future<Map> merchantOrderInbox(int company,String status,{int? before}) async {
    if(company<=0||!merchantOrderStatuses.contains(status)||(before!=null&&before<=0)) {
      throw const ChatFailure('نطاق الطلبات غير صالح.');
    }
    return parseMerchantOrderInbox(await _rpc('/merchant/v1/remote/inbox',{
      'company_id':company,'status':status,if(before!=null)'before_id':before,
    }),before);
  }

  @override
  Future<List<OwnedVoucherFamily>> voucherFamilies(int account,VoucherRow row) async {
    checkPurchaseScope(account,null,row);
    return parseOwnedVoucherFamilies(await _rpc('/family/v1/list',{}));
  }

  @override
  Future<PurchaseAllocations> familyVoucherAllocations(int account,VoucherRow row,int family) async {
    checkPurchaseScope(account,null,row);
    if(family<=0||family>2147483647)throw const ChatFailure('معرف الأسرة غير صالح.');
    return parsePurchaseAllocations(await _rpc('/vouchers/v1/family/allocations',{
      'voucher_id':row.id,'family_id':family,
    }),row,family:family);
  }

  @override
  Future<PurchaseAllocations> posVoucherAllocations(int account,int? company,VoucherRow row) async {
    checkPurchaseScope(account,company,row);
    return parsePurchaseAllocations(await _rpc('/vouchers/v1/pos/allocations',{
      'voucher_id':row.id,if(company!=null)'company_id':company,
    }),row);
  }

  @override
  Future<VoucherRow?> checkPendingVoucher(int account,int? company,PendingVoucher expected) async {
    if(expected.account!=account||expected.company!=company) throw const ChatFailure('نطاق طلب غير صالح.');
    final scope=_journalScope(account,company);
    return _voucherJournal.check(scope,expected,
      (data)=>_rpc('/vouchers/v1/submission/status',data),
      authorized:()=>_journalAuthorized(scope,account,company));
  }

  final _voucherJournal = const VoucherJournal(SecureVoucherJournalStore());
  String? _database;
  // A preference namespace, never a session cookie. Separate accounts and servers.
  String? get navigationPreferenceKey {
    final history = assistantHistory;
    return history == null ? null : 'matjari.navigation.v1.${history.key}';
  }

  AssistantHistory? get assistantHistory {
    final db=_database,uid=_uid,partner=_partner;
    if(db==null||uid==null||partner==null||_session==null||_ending||_closed)return null;
    final key=AssistantHistory.scope(origin.origin,db,uid,partner);
    return AssistantHistory.device(key,()=>!_closed&&!_ending&&_session!=null&&
      _database==db&&_uid==uid&&_partner==partner&&(_expires?.isAfter(DateTime.now())??true));
  }

  String _journalScope(int account,int? company) {
    final uid=_uid, db=_database;
    if(_session==null||uid==null||db==null) throw const ChatFailure('سجل الدخول أولاً.');
    return voucherJournalScope(origin.toString(),db,uid,account,company);
  }

  bool _journalAuthorized(String scope,int account,int? company) {
    try{return _journalScope(account,company)==scope;}catch(_){return false;}
  }

  @override
  Future<PendingVoucher?> pendingVoucher(int account,int? company) async {
    final scope=_journalScope(account,company);
    final pending=await _voucherJournal.read(scope,account,company);
    if(!_journalAuthorized(scope,account,company)) throw const ChatFailure('تغيرت الجلسة.');
    return pending;
  }

  Future<VoucherRow> _sendJournaledVoucher(PendingVoucher pending,{bool recovery=false}) async {
    final scope=_journalScope(pending.account,pending.company);
    return _voucherJournal.submit(scope,pending,(path,data)=>_rpc(path,data),
      authorized:()=>_journalAuthorized(scope,pending.account,pending.company),recovery:recovery);
  }

  @override
  Future<VoucherRow> retryPendingVoucher(int account,int? company,PendingVoucher expected) async {
    if(expected.account!=account||expected.company!=company) throw const ChatFailure('نطاق طلب غير صالح.');
    return _sendJournaledVoucher(expected,recovery:true);
  }

  @override
  Future<VoucherPage> searchVouchers(int account,int? company,VoucherFilter filter,{int? before}) async {
    final result = parseVoucherPage(await _rpc('/vouchers/v1/list',
      filter.payload(account,company,before:before)),account,company,before:before);
    if (result.rows.any((r)=>!filter.matches(r,company))) throw const ChatFailure('استجابة الفلترة غير صالحة.');
    return result;
  }

  @override
  Future<VoucherCounts> voucherCounts(int account,int? company) async {
    if(account<=0||(company!=null&&company<=0)) throw const ChatFailure('حساب غير صالح.');
    return parseVoucherCounts(await _rpc('/vouchers/v1/counts',{
      'account_id':account,if(company!=null)'company_id':company,
    }));
  }

  @override
  Future<VoucherActivity> voucherActivity(int account,int? company,String start,String end) async {
    if(account<=0||(company!=null&&company<=0)||!validStatementPeriod(start,end)) {
      throw const ChatFailure('تحقق من الحساب والفترة.');
    }
    return parseVoucherActivity(await _rpc('/vouchers/v1/report',{
      'account_id':account,if(company!=null)'company_id':company,
      'start_date':start,'end_date':end,
    }),start,end);
  }

  @override
  Future<VoucherRow> replaceVoucher(int account,int? company,VoucherRow original,
      String key,VoucherDraft draft) async {
    voucherReplacementPayload(account,company,original,key,draft);
    return _sendJournaledVoucher(PendingVoucher(account:account,company:company,
      key:key,draft:draft,original:original.id,revision:original.revision));
  }

  @override
  Future<VoucherRow> reverseVoucher(int account,int company,VoucherRow row,
      String action,String reason,{int? reversalId,required bool confirmed}) async {
    final payload = reversalPayload(account,company,row,action,reason,reversalId:reversalId,confirmed:confirmed);
    return parseReversalResult(await _rpc(reversalPath(action),payload),account,company,row,action,reversalId:reversalId);
  }

  @override
  Future<AllocationHistory> allocationHistory(int account,int? company,VoucherRow row) async {
    if (account <= 0 || row.account != account || (company != null && (company <= 0 || company != row.company))) {
      throw const ChatFailure('حساب غير صالح.');
    }
    return parseAllocationHistory(await _rpc('/vouchers/v1/settlement/history',{
      'voucher_id':row.id,if(company != null) 'company_id':company,
    }),row);
  }

  @override
  Future<CrossCurrencyPage> crossCurrencyOptions(int account,int company,VoucherRow row,{int? before}) async {
    checkSettlementScope(account,company,row);
    if (before != null && before <= 0) throw const ChatFailure('صفحة غير صالحة.');
    return parseCrossCurrencyPage(await _rpc('/vouchers/v1/settlement/cross/options',{
      'voucher_id':row.id,'company_id':company,if(before != null) 'before_id':before,
    }),row,before:before);
  }

  @override
  Future<VoucherRow> confirmCrossCurrency(int account,int company,VoucherRow row,CrossCurrencyPlan plan,{required bool confirmed}) async {
    return parseCrossCurrencyResult(await _rpc('/vouchers/v1/settlement/cross/confirm',
      crossCurrencyPayload(account,company,row,plan,confirmed:confirmed)),account,company,row,plan);
  }

  @override
  Future<SettlementOptions> settlementOptions(int account,int company,VoucherRow row,{int? before}) async {
    checkSettlementScope(account,company,row);
    if (before != null && before <= 0) throw const ChatFailure('صفحة غير صالحة.');
    return parseSettlementOptions(await _rpc('/vouchers/v1/settlement/options',{
      'voucher_id':row.id,'company_id':company,if (before != null) 'before_id':before,
    }),row,before:before);
  }

  @override
  Future<SettlementPlan> previewSettlement(int account,int company,VoucherRow row,
      SettlementOptions options,List<int> invoices) async {
    final payload = settlementPreviewPayload(account,company,row,options,invoices);
    return parseSettlementPlan(await _rpc('/vouchers/v1/settlement/batch/preview',payload),
      row,invoices,options.currencyId);
  }

  @override
  Future<VoucherRow> confirmSettlement(int account,int company,VoucherRow row,
      SettlementPlan plan,{required bool confirmed}) async {
    final payload = settlementConfirmPayload(account,company,row,plan,confirmed:confirmed);
    return parseSettlementResult(await _rpc('/vouchers/v1/settlement/batch/confirm',payload),
      account,company,row,plan);
  }

  @override
  Future<VoucherApprovalOptions> voucherApprovalOptions(int account, int company, VoucherRow row) async {
    checkApprovalScope(account, company, row);
    final raw = await _rpc('/vouchers/v1/approval/options', {
      'voucher_id':row.id, 'company_id':company,
    });
    return parseVoucherApprovalOptions(raw, row);
  }

  @override
  Future<VoucherRow> approveVoucher(int account, int company, VoucherRow row,
      VoucherApprovalOptions options, VoucherApprovalChoice choice, {required bool confirmed}) async {
    final payload = voucherApprovalPayload(account, company, row, options, choice, confirmed:confirmed);
    final result = parseVoucher(await _rpc('/vouchers/v1/approval/confirm', payload), account, company);
    if (!validVoucherApproval(row, result)) throw const ChatFailure('لم يتأكد الاعتماد. حدّث السند ولا تنشئ دفعة أخرى.');
    return result;
  }

  @override
  Future<VoucherRow> cancelVoucher(int account, int? company, VoucherRow row,
      String action, String reason) async {
    final payload = voucherCancellationPayload(account, company, row, action, reason);
    final updated = parseVoucher(await _rpc(voucherCancellationPath(action), payload), account, company);
    if (!validCancellationResult(row, updated, action)) {
      throw const ChatFailure('لم يتأكد إجراء الإلغاء. حدّث السند.');
    }
    return updated;
  }

  @override
  Future<List<VoucherProof>> voucherProofs(int account, int? company, VoucherRow row) async {
    checkProofScope(account, company, row);
    return parseVoucherProofs(await _rpc('/vouchers/v1/proof/list', {
      'voucher_id': row.id, if (company != null) 'company_id': company,
    }));
  }

  @override
  Future<Uint8List> voucherProofContent(int account, int? company, VoucherRow row, VoucherProof proof) async {
    checkProofScope(account, company, row);
    return parseVoucherProofContent(await _rpc('/vouchers/v1/proof/content', {
      'voucher_id': row.id, 'proof_id': proof.id, if (company != null) 'company_id': company,
    }), proof);
  }

  @override
  Future<VoucherRow> addVoucherProof(int account, int? company, VoucherRow row, Uint8List bytes) async {
    final raw = await _rpc('/vouchers/v1/proof/add', voucherProofPayload(account, company, row, bytes));
    if (raw is! Map) throw const ChatFailure('لم يتأكد إرفاق الإثبات.');
    final updated = parseVoucher(raw['voucher'], account, company);
    final proof = parseVoucherProof(raw['proof']);
    if (updated.id != row.id || updated.revision != row.revision + 1 ||
        updated.state != row.state || updated.paymentStatus != row.paymentStatus ||
        updated.proposer != row.proposer || proof.revision != updated.revision ||
        proof.side != row.proposer || proof.size != bytes.length ||
        proof.mime != voucherProofMime(bytes)) {
      throw const ChatFailure('لم يتأكد إرفاق الإثبات. حدّث السند.');
    }
    return updated;
  }

  @override
  Future<VoucherRow> counterVoucher(int account, int? company, VoucherRow row,
      VoucherDraft draft, String reason) async {
    final result = await _rpc('/vouchers/v1/decide',
      voucherCounterPayload(account, company, row, draft, reason));
    final updated = parseVoucher(result, account, company);
    if (updated.id != row.id || updated.revision != row.revision + 1 ||
        updated.state != 'pending' || updated.paymentStatus != 'unlinked' ||
        updated.proposer != (company == null ? 'customer' : 'merchant')) {
      throw const ChatFailure('لم يتأكد المقترح. حدّث السند.');
    }
    return updated;
  }

  @override
  Future<VoucherHistoryPage> voucherHistory(int account, int? company, int voucher, {int? before}) async {
    if (account <= 0 || voucher <= 0 || (company != null && company <= 0) ||
        (before != null && before <= 0)) throw const ChatFailure('بيانات السند غير صالحة.');
    return parseVoucherHistory(await _rpc('/vouchers/v1/history', {
      'voucher_id': voucher, if (company != null) 'company_id': company,
      if (before != null) 'before_id': before,
    }), account, company, voucher, before: before);
  }

  @override
  Future<VoucherCurrencies> voucherCurrencies(int account, int? company) async {
    if (account <= 0 || (company != null && company <= 0)) throw const ChatFailure('حساب غير صالح.');
    return parseVoucherCurrencies(await _rpc('/vouchers/v1/currencies', {
      'account_id': account, if (company != null) 'company_id': company,
    }));
  }

  @override
  Future<VoucherRow> submitVoucher(int account, int? company, String key, VoucherDraft draft) async {
    return _sendJournaledVoucher(PendingVoucher(account:account,company:company,key:key,draft:draft));
  }

  @override
  Future<VoucherPage> vouchers(int account, int? company, {int? before}) async {
    if (account <= 0 || (company != null && company <= 0) ||
        (before != null && before <= 0)) throw const ChatFailure('بيانات الحساب غير صالحة.');
    final result = await _rpc('/vouchers/v1/list', {
      'account_id': account, if (company != null) 'company_id': company,
      if (before != null) 'before_id': before,
    });
    return parseVoucherPage(result, account, company, before: before);
  }

  @override
  Future<void> decideVoucher(int account, int? company, VoucherRow row,
      String action, String reason) async {
    final result = await _rpc('/vouchers/v1/decide',
      voucherDecisionPayload(account, company, row, action, reason));
    final updated = parseVoucher(result, account, company);
    final expected = {'accept':'confirmed','reject':'rejected','withdraw':'withdrawn'}[action];
    if (updated.id != row.id || updated.revision != row.revision + 1 ||
        updated.state != expected || updated.paymentStatus != 'unlinked') {
      throw const ChatFailure('لم يتأكد الإجراء. حدّث السند.');
    }
  }

  @override
  Future<FinancialDocumentPage> financialDocuments(int account,
      {required bool payments, int? before}) async {
    if (account <= 0 || (before != null && before <= 0)) {
      throw const ChatFailure('حساب أو صفحة غير صالحة.');
    }
    final result = await _rpc(payments ? '/merchant/v1/accounts/payments' :
        '/merchant/v1/accounts/invoices', {
      'account_id': account, if (before != null) 'before_id': before,
    });
    return parseFinancialDocuments(result, payments: payments, before: before);
  }

  @override
  Future<NativeInvoice> financialInvoice(int account, int invoice, {int after = 0}) async {
    if (account <= 0 || invoice <= 0 || after < 0 || after > 2147483647) {
      throw const ChatFailure('بيانات الفاتورة غير صالحة.');
    }
    final result = await _rpc('/merchant/v1/accounts/invoice', {
      'account_id': account, 'invoice_id': invoice, 'after_line_id': after,
    });
    return parseNativeInvoice(result, invoice, after: after);
  }

  @override
  Future<StatementPage> statement(int account, String start, String end,
      {StatementCursor? after}) async {
    if (account <= 0 || !validStatementPeriod(start, end) ||
        (after != null && (after.id <= 0 || parseStatementDate(after.date) == null ||
          after.date.compareTo(start) < 0 || after.date.compareTo(end) > 0))) {
      throw const ChatFailure('تحقق من الحساب والفترة.');
    }
    final result = await _rpc('/merchant/v1/accounts/statement', {
      'account_id': account, 'start_date': start, 'end_date': end,
      if (after != null) 'after_date': after.date,
      if (after != null) 'after_id': after.id,
    });
    return parseStatement(result, start, end, after: after);
  }

  @override
  Future<RemoteOrderOptions> remoteOrderOptions(int account) async {
    if (account <= 0) throw const ChatFailure('حساب غير صالح.');
    return parseRemoteOrderOptions(await _rpc('/merchant/v1/remote/options', {'account_id': account}));
  }

  @override
  Future<String> submitRemoteOrder(int account, String key, Map<int, num> quantities,
      {String fulfillment = 'pickup', String paymentMethod = 'credit'}) async {
    final result = await _rpc('/merchant/v1/remote/submit',
      remoteOrderPayload(account, key, quantities, fulfillment: fulfillment, paymentMethod: paymentMethod));
    if (result is! Map || result['id'] is! int || (result['id'] as int) <= 0 ||
        result['number'] is! String || (result['number'] as String).trim().isEmpty) {
      throw const ChatFailure('لم يتأكد تسجيل الطلب.');
    }
    return result['number'] as String;
  }

  @override
  Future<RemoteCatalogPage> remoteCatalog(int account, String query, {int after = 0}) async {
    if (account <= 0 || query.length > 100 || after < 0 || after > 2147483647) {
      throw const ChatFailure('تحقق من بيانات البحث.');
    }
    final result = await _rpc('/merchant/v1/remote/catalog', {
      'account_id': account, 'query': query.trim(), 'after_id': after,
    });
    return parseRemoteCatalog(result, after);
  }

  @override
  Future<Map> quotes(int account, int? company, int? before) async {
    final result = await _rpc('/merchant/v1/remote/list', {
      'account_id': account, if (company != null) 'company_id': company,
      if (before != null) 'before_id': before,
    });
    if (result is! Map || result['rows'] is! List) {
      throw const ChatFailure('تعذر قراءة عروض الأسعار.');
    }
    return result;
  }

  @override
  Future<void> decideQuote(int account, int? company, int order, String action, String? digest) async {
    final hasDigest=digest!=null&&RegExp(r'^[a-f0-9]{64}$').hasMatch(digest);
    if(account<=0||order<=0||(company!=null&&company<=0)||
        (company == null ? !(action == 'withdraw' || action == 'accept' && hasDigest)
        : !(action == 'reject'||['publish','confirm'].contains(action)&&hasDigest))) {
      throw const ChatFailure('إجراء غير متاح.');
    }
    await _rpc('/merchant/v1/remote/action', {
      'account_id': account, 'order_id': order, 'action': action,
      if (company != null) 'company_id': company,
      if (['accept','publish','confirm'].contains(action)) 'offer_digest': digest,
    });
  }

  final Uri origin;
  final HttpClient _http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  String? _session;
  DateTime? _expires;
  LoginStore? _store;
  Future<void> _pendingSave = Future.value();
  bool _closed = false, _ending = false;
  void Function()? onSessionEnded;
  void Function()? onStorageFailure;

  // Queue rotations behind earlier writes. A sign-out drains this queue
  // before deleting the key and cannot be undone by a late HTTP response.
  Future<void> _saveSession() {
    final store = _store, sid = _session, uid = _uid, db = _database;
    if (_closed || _ending || store == null || sid == null || uid == null || db == null) {
      return Future.value();
    }
    final value = SavedSession(origin.origin, db, uid, sid, _expires);
    return _pendingSave = _pendingSave.then((_) async {
      try {
        await store.write(value);
      } catch (_) {
        onStorageFailure?.call();
      }
    });
  }

  Future<void> rememberWith(LoginStore store) async {
    _store = store;
    await _saveSession();
  }

  Future<void> _forget() async {
    _ending = true;
    final store = _store;
    _store = null;
    await _pendingSave;
    try {
      await store?.clear();
    } catch (_) {
      onStorageFailure?.call();
    }
  }

  Future<void> _expire() async {
    if (_ending || _closed) return;
    await _forget();
    close();
    onSessionEnded?.call();
  }

  Future<void> _receiveCookies(List<Cookie> cookies) async {
    if (_closed || _ending) return;
    for (final cookie in cookies) {
      if (cookie.name != 'session_id') continue;
      final age = cookie.maxAge;
      _expires = age == null ? cookie.expires : DateTime.now().toUtc().add(Duration(seconds: age));
      if (cookie.value.isEmpty || (_expires?.isBefore(DateTime.now()) ?? false)) {
        await _expire();
        throw const SessionEnded();
      }
      _session = cookie.value;
      await _saveSession();
    }
  }
  int? _uid, _partner;
  String? _accountName;
  String? get accountName => _closed || _ending || _session == null ? null : _accountName;
  int _requestId = 0;
  OdooBus? _bus;
  @override
  Stream<BusEvent> get busEvents => _bus?.events ?? const Stream.empty();
  @override
  Stream<bool> get busStatus => _bus?.status ?? const Stream.empty();
  @override
  bool get busConnected => _bus?.connected ?? false;
  @override
  int? get currentPartner => _partner;
  @override
  void resumeBus() => _bus?.start();
  @override
  void pauseBus() => _bus?.pause();
  @override
  Future<void> notifyTyping(int channel, bool typing) async {
    if (!busConnected) return;
    await _checkMember(channel);
    await _rpc('/discuss/channel/notify_typing', {'channel_id': channel, 'is_typing': typing});
  }
  OdooDiscuss(String url) : origin = validatedOrigin(url);

  PhoneIdentityFlow phoneIdentity() {
    final uid = _uid;
    if (uid == null || _session == null) throw const ChatFailure('سجل الدخول أولاً.');
    return PhoneIdentityFlow(uid, (path, form) async {
      try {
        if (_closed || _ending || _uid != uid || _session == null) throw const SessionEnded();
        if (form == null ? path != '/platform' :
            !const ['/platform/start','/platform/check','/platform/finish'].contains(path)) {
          throw const ChatFailure('مسار الهوية غير صالح.');
        }
        final request = await _fileRequest(form == null ? 'GET' : 'POST', path);
        if (form != null) {
          request.headers.contentType = ContentType('application','x-www-form-urlencoded',charset:'utf-8');
          request.write(Uri(queryParameters:form).query);
        }
        var response = await request.close().timeout(const Duration(seconds:20));
        if (form != null && (response.statusCode == 302 || response.statusCode == 303)) {
          final location=response.headers.value('location');
          final next=location==null?null:origin.resolve(location);
          await _receiveCookies(response.cookies);
          await response.drain<void>().timeout(const Duration(seconds:10));
          if(next==null||next.origin!=origin.origin||next.userInfo.isNotEmpty||
             next.path!='/platform'||next.hasQuery||next.hasFragment) {
            throw const ChatFailure('لم يتأكد تنفيذ طلب الهوية. حدّث الصفحة.');
          }
          response=await (await _fileRequest('GET','/platform')).close().timeout(const Duration(seconds:20));
        }
        if (response.statusCode != 200) {
          await response.drain<void>().timeout(const Duration(seconds:10));
          throw const ChatFailure('تعذر فتح حساب المنصة. تحقق من الجلسة وإضافة الهوية.');
        }
        return utf8.decode(await _fileResponse(response,1024*1024).timeout(const Duration(seconds:15)));
      } on TimeoutException {
        throw const ChatFailure('لم يتأكد الطلب. حدّث حالة الهوية قبل المحاولة مرة أخرى.');
      } on SocketException {
        throw const ChatFailure('تعذر الاتصال بخادم أودو.');
      } on FormatException {
        throw const ChatFailure('استجابة صفحة الهوية غير صالحة.');
      }
    });
  }

  Future<HttpClientRequest> _fileRequest(String method, String path) async {
    if (_session == null || _uid == null) throw const ChatFailure('سجل الدخول أولاً.');
    final req = await _http.openUrl(method, origin.resolve(path));
    req.followRedirects = false;
    req.cookies.add(Cookie('session_id', _session!));
    return req;
  }

  Future<Uint8List> _fileResponse(HttpClientResponse response, int limit) async {
    if (response.statusCode == 404) {
      throw const ChatFailure('هذه الخدمة غير متوفرة على الخادم. تحقق من تثبيت الإضافة وتحديثها.');
    }
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw const ChatFailure('رفض أودو طلب الملف أو انتهت الجلسة.');
    }
    await _receiveCookies(response.cookies);
    if (response.contentLength > limit) {
      final subscription = response.listen((_) {});
      await subscription.cancel();
      throw const ChatFailure('حجم استجابة الخادم يتجاوز الحد المسموح.');
    }
    return boundedFile(response, limit: limit);
  }

  Future<PendingAttachment> _upload(int channel, String name, Uint8List bytes) async {
    final page = await _fileRequest('GET', '/odoo');
    final csrf = csrfFromPage(utf8.decode(await _fileResponse(await page.close(), 2 * 1024 * 1024)));
    final req = await _fileRequest('POST', '/mail/attachment/upload');
    final boundary = 'matjari' + List.generate(24, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
    req.headers.set(HttpHeaders.contentTypeHeader, 'multipart/form-data; boundary=$boundary');
    final parts = BytesBuilder(copy: false);
    void field(String key, String value) {
      parts.add(utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="$key"\r\n\r\n$value\r\n'));
    }
    field('csrf_token', csrf);
    field('thread_model', 'discuss.channel');
    field('thread_id', channel.toString());
    field('is_pending', 'true');
    parts.add(utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="ufile"; filename="' + safeFileName(name) + '"\r\nContent-Type: application/octet-stream\r\n\r\n'));
    parts.add(bytes);
    parts.add(utf8.encode('\r\n--$boundary--\r\n'));
    final payload = parts.takeBytes();
    req.contentLength = payload.length;
    req.add(payload);
    final response = await req.close();
    return parsePendingAttachment(jsonDecode(utf8.decode(await _fileResponse(response, 1024 * 1024))));
  }

  @override
  Future<void> sendFile(int channel, String name, Uint8List bytes, {String caption = '', int? replyTo}) async {
    if (bytes.isEmpty || bytes.length > maxChatFileBytes || caption.length > 10000) {
      throw const ChatFailure('اختر ملفاً حتى 8 ميجابايت ونصاً صالحاً.');
    }
    await _checkMember(channel);
    if (replyTo != null) await _checkMessage(channel, replyTo);
    final pending = await _upload(channel, name, bytes).timeout(const Duration(seconds: 60));
    // Never retry posting or delete a pending attachment after an ambiguous result.
    await _checkMember(channel);
    final escaped = const HtmlEscape().convert(caption.trim()).replaceAll('\n', '<br>');
    final result = await _rpc('/mail/message/post', {
      'thread_model': 'discuss.channel', 'thread_id': channel,
      'post_data': {
        'body': escaped.isEmpty ? '' : '<p>$escaped</p>',
        'message_type': 'comment', 'subtype_xmlid': 'mail.mt_comment',
        'attachment_ids': [pending.id], 'attachment_tokens': [pending.token],
        if (replyTo != null) 'parent_id': replyTo,
      }
    });
    if (result is! Map || result['message_id'] is! int) {
      throw const ChatFailure('لم يصل تأكيد إرسال الملف. راجع المحادثة قبل إعادة الإرسال.');
    }
  }

  @override
  Future<Uint8List> downloadFile(int channel, ChatAttachment file) async {
    await _checkMember(channel);
    final rows = await _read('ir.attachment', [
      ['id', '=', file.id], ['res_model', '=', 'discuss.channel'], ['res_id', '=', channel],
      ['type', '=', 'binary'],
    ], ['file_size', 'mimetype'], limit: 1);
    if (rows.length != 1 || rows.single['file_size'] is! int ||
        (rows.single['file_size'] as int) > maxChatFileBytes) {
      throw const ChatFailure('الملف غير متاح أو يتجاوز 8 ميجابايت.');
    }
    final req = await _fileRequest('GET', '/web/content/' + file.id.toString() + '?download=true');
    final response = await req.close().timeout(const Duration(seconds: 30));
    final bytes = await _fileResponse(response, maxChatFileBytes).timeout(const Duration(seconds: 60));
    if (bytes.length != rows.single['file_size']) {
      throw const ChatFailure('لم يكتمل تنزيل الملف.');
    }
    await _checkMember(channel);
    return bytes;
  }

  Future<Map> projectWork(Map<String, dynamic> values) async =>
      await _rpc('/matjari_router/v1/work', values) as Map;

  Future<List<Map>> team(Map<String, dynamic> values) async {
    final result = await _rpc('/matjari_router/v1/team', values);
    return (result['rows'] as List).cast<Map>();
  }

  Future<dynamic> _rpc(String path, Map<String, dynamic> params) async {
    try {
      final limit = path == '/matjari_router/v1/compose' ? 100 : 25;
      return await _request(path, params).timeout(Duration(seconds: limit));
    } on TimeoutException {
      throw const ChatFailure('انتهت مهلة الاتصال. تحقق من الخادم؛ قد تكون العملية قد وصلت.');
    } on SocketException {
      throw const ChatFailure('تعذر الاتصال بخادم أودو.');
    } on HandshakeException {
      throw const ChatFailure('تعذر التحقق من شهادة الخادم.');
    } on FormatException {
      throw const ChatFailure('استجابة أودو غير صالحة.');
    }
  }

  Future<dynamic> _request(String path, Map<String, dynamic> params) async {
    final request = await _http.postUrl(origin.resolve(path));
    request.followRedirects = false;
    if (path.startsWith('/matjari_router/v1/wa/')) request.headers.set('X-Matjari', 'mobile');
    request.headers.contentType = ContentType.json;
    if (_session != null) request.cookies.add(Cookie('session_id', _session!));
    request.write(jsonEncode({'jsonrpc': '2.0', 'method': 'call',
      'id': ++_requestId, 'params': params}));
    final response = await request.close();
    final String raw;
    if (path.startsWith('/vouchers/v1/proof/')) {
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > maxVoucherProofEncoded + 65536) {
          throw const ChatFailure('استجابة الإثبات تجاوزت الحجم المسموح.');
        }
        bytes.add(chunk);
      }
      raw = utf8.decode(bytes.takeBytes());
    } else {
      raw = await utf8.decoder.bind(response).join();
    }
    if (response.statusCode == 404) {
      throw const ChatFailure('هذه الخدمة غير متوفرة على الخادم. تحقق من تثبيت الإضافة وتحديثها.');
    }
    if (response.statusCode != 200) {
      throw const ChatFailure('رفض الخادم الطلب أو أن مسار الخدمة غير متاح.');
    }
    final decoded = jsonDecode(raw);
    if (decoded is Map && decoded['error'] is Map && decoded['error']['code'] == 100 &&
        decoded['error']['data']?['name']?.toString().endsWith('.CheckIdentityException') != true) {
      await _expire();
      throw const SessionEnded();
    }
    if (decoded is! Map || decoded['error'] != null || !decoded.containsKey('result')) {
      throw const ChatFailure('لم يقبل أودو العملية. تحقق من الجلسة والصلاحيات.');
    }
    await _receiveCookies(response.cookies);
    return decoded['result'];
  }

  Future<void> restore(SavedSession saved, LoginStore store) async {
    if (saved.server != origin.origin || _session != null || _closed) {
      throw const SessionEnded();
    }
    _store = store;
    _session = saved.cookie;
    _expires = saved.expires;
    try {
      if (saved.expires?.isBefore(DateTime.now()) ?? false) throw const SessionEnded();
      final data = await _rpc('/web/session/get_session_info', {});
      if (data is! Map || data['uid'] != saved.uid || data['db'] != saved.database ||
          data['is_public'] == true) throw const SessionEnded();
      await _activate(saved.database, data);
      if (_session != saved.cookie || _expires != saved.expires) await _saveSession();
    } on SessionEnded {
      await _expire();
      rethrow;
    } catch (_) {
      // A disconnected phone must not lose a potentially valid session.
      close();
      rethrow;
    }
  }

  Future<void> whatsapp(String purpose, {String? database, String phone = '',
      String? code, String name = '', String current = '', String password = ''}) async {
    final db = database ?? _database;
    if (db == null) throw const ChatFailure('تحقق من قاعدة البيانات');
    final result = await _rpc('/matjari_router/v1/wa/${code == null ? "start" : "check"}', {
      'db': db, 'purpose': purpose,
      if (code == null) 'phone': phone,
      if (code != null) ...{'code': code, 'name': name, 'current': current, 'password': password},
    });
    if (result is Map && code != null && (purpose == 'login' || purpose == 'signup')) {
      await _activate(db, result);
      return;
    }
    if (code == null && result == 'sent' || code != null &&
        (result == 'linked' && purpose == 'link' || result == 'saved' && purpose == 'password')) return;
    throw ChatFailure(const <String,String>{
      'configuration':'يلزم إعداد واتساب على الخادم.',
      'delivery':'تعذر إرسال الرمز. راجع رقم الإرسال والقالب في Meta.',
      'wait':'انتظر دقيقة قبل طلب رمز جديد.',
      'invalid':'راجع الرقم أو الرمز المكوّن من ستة أرقام.',
      'expired':'انتهت الجلسة. اطلب رمزًا جديدًا.',
      'current':'تحقق من كلمة المرور الحالية، ثم اطلب رمزًا جديدًا.',
      'conflict':'الرقم مسجّل. استخدم تسجيل الدخول.',
      'unverified':'الرقم غير موثّق. إذا كنت تملك حسابًا، ادخل بكلمة المرور ثم اربط رقمك من حسابي وهويتي.',
      'mfa':'أكمل التحقق الإضافي من واجهة أودو.',
    }[result] ?? 'لم يكتمل التحقق.');
  }

  Future<void> login(String database, String login, String password) async {
    _database = null;
    workspace = null;
    _uid = null;
    _accountName = null;
    _partner = null;
    final result = await _rpc('/web/session/authenticate',
        {'db': database, 'login': login, 'password': password});
    await _activate(database, result);
  }

  Future<void> _activate(String database, dynamic result) async {
    if (result is! Map || result['uid'] is! int || result['uid'] <= 0 ||
        result['db'] != database || result['is_public'] == true || _session == null) {
      throw const ChatFailure('تعذر الدخول. قد يلزم التحقق الإضافي من واجهة أودو.');
    }
    workspace = null;
    _uid = result['uid'] as int;
    final name = result['name'];
    _accountName = name is String && name.trim().isNotEmpty ? name.trim() : null;
    final partner = result['partner_id'];
    if (partner is int) _partner = partner;
    // Resolve the user's own partner if the portal session omits it.
    if (_partner == null) {
      final records = await _read('res.users', [['id', '=', _uid]], ['partner_id'], limit: 1);
      if (records.isNotEmpty) _partner = _relationId(records.first['partner_id']);
    }
    if (_partner == null) throw const ChatFailure('لم يتم التحقق من هوية صاحب الجلسة.');
    _database = database;
    final info = result['bus_info'];
    if (info is Map && info['worker_version'] is String && info['last_id'] is int) {
      _bus?.dispose();
      _bus = OdooBus(origin, info['worker_version'] as String, info['last_id'] as int, () => _session);
    }
  }

  static int? _relationId(dynamic value) =>
      value is List && value.isNotEmpty && value.first is int ? value.first as int : null;
  static String _relationName(dynamic value) =>
      value is List && value.length > 1 ? value[1].toString() : '';

  Future<List<Map<String, dynamic>>> _read(String model, List<dynamic> domain,
      List<String> fields, {int limit = 50, int offset = 0, String order = 'id desc'}) async {
    final result = await _rpc('/web/dataset/call_kw', {
      'model': model, 'method': 'search_read', 'args': [domain],
      'kwargs': {'fields': fields, 'limit': limit, 'offset': offset, 'order': order}
    });
    if (result is! List) throw const ChatFailure('صيغة قائمة أودو غير متوقعة.');
    return result.map((r) => Map<String, dynamic>.from(r as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> _members({int? channel, int offset = 0}) async {
    if (_partner == null) throw const ChatFailure('سجل الدخول أولاً.');
    return _read('discuss.channel.member', [
      ['partner_id', '=', _partner], ['channel_id.active', '=', true],
      if (channel != null) ['channel_id', '=', channel],
    ], ['channel_id', 'message_unread_counter', 'is_favorite'], limit: channel == null ? 50 : 1,
        offset: offset, order: 'last_interest_dt desc, id desc');
  }

  Future<void> _checkMember(int channel) async {
    if (channel <= 0 || (await _members(channel: channel)).isEmpty) {
      throw const ChatFailure('هذه المحادثة لم تعد متاحة لحسابك.');
    }
  }

  // Internal colleagues only for this milestone. Merchant/customer discovery
  // needs the verified merchant-account and family relationship adapters.
  Future<int> _ownCompany() async {
    final uid = _uid;
    if (uid == null) throw const ChatFailure('سجل الدخول أولاً.');
    final rows = await _read('res.users', [['id', '=', uid]], ['share', 'company_id'], limit: 1);
    if (rows.length != 1 || rows.first['share'] != false) {
      throw const ChatFailure('إنشاء المحادثات حالياً للموظفين الداخليين فقط.');
    }
    final company = _relationId(rows.first['company_id']);
    if (company == null) throw const ChatFailure('لم يتم تحديد مؤسسة الحساب.');
    return company;
  }

  Future<List<Map<String, dynamic>>> _colleagues(int company, List<dynamic> extra) =>
    _read('res.users', [
      ['share', '=', false], ['active', '=', true], ['company_id', '=', company],
      ['id', '!=', _uid], ...extra
    ], ['name', 'partner_id'], limit: 30, order: 'name asc, id asc');

  @override
  Future<MerchantChatAccountsPage> assistantMerchants({int? before}) => merchantAccounts(before: before);

  @override
  Future<AssistantCatalog> searchAssistantCatalog(int accountId, String query) async {
    final text = query.trim();
    if (accountId <= 0 || text.isEmpty || text.length > 100) throw const ChatFailure('اختر حساباً واكتب اسم الصنف.');
    final result = await remoteCatalog(accountId, text);
    return AssistantCatalog(result.products, result.next != null);
  }

  @override
  Future<AssistantReply> askAssistant(String question) async {
    final name = balanceMerchant(question);
    if (name == null || name.length > 120) {
      return const AssistantReply('help', 'لم أتمكن من فهم الطلب محليًا. جرّب صياغة أوضح أو تأكد من تشغيل النموذج.');
    }
    final page = await assistantMerchants();
    final matches = page.rows.where((r) => simplifyArabic(r.name).contains(name)).toList();
    if (matches.isEmpty) {
      return const AssistantReply('notice', 'لم أجد الاسم في الحسابات المحمّلة. افتح كشف الحساب لاختيار التاجر من القائمة الكاملة.');
    }
    return AssistantReply('choose_account', 'اختر الحساب لقراءة الرصيد الحالي من أودو.',
      merchant: name, choices: [for(final row in matches) AssistantChoice(row.id,row.name,'نشط')]);
  }

  @override
  Future<AssistantReply> selectAssistantAccount(String merchant, int accountId) async {
    final match = simplifyArabic(merchant);
    if (match.isEmpty || accountId <= 0) throw const ChatFailure('اختر حسابًا صالحًا.');
    final page = await assistantMerchants();
    final account = page.rows.where((r) => r.id == accountId && simplifyArabic(r.name).contains(match)).firstOrNull;
    if(account == null) throw const ChatFailure('تغيّرت قائمة الحسابات. أعد اختيار التاجر.');
    final today = statementDate(DateTime.now().toUtc());
    final result = await statement(accountId,today,today);
    if(result.company != account.companyId) throw const ChatFailure('تعذر التحقق من حساب المتجر.');
    return AssistantReply('balance','صافي الرصيد الحالي من أودو',merchant:account.name,
      currency:result.currency,date:today,balance:result.current,accountId:account.id);
  }

  Future<Map> saleList({bool customers=false,String query="",int after=0}) async => await _rpc("/matjari_router/v1/sale/list",{"company":workspace?.id,"customers":customers,"query":query,"after":after}) as Map;
  Future<Map> salePreview(Map<String,dynamic> payload) async => await _rpc("/matjari_router/v1/sale/preview",payload) as Map;
  Future<Map> saleDraft(Map<String,dynamic> payload) async => await _rpc("/matjari_router/v1/sale/draft",payload) as Map;
  Future<Object?> gemini(String text,{bool shopping=false}) async {
    final result=await _rpc("/matjari_router/v1/gemini",{"text":text,"shopping":shopping});
    return result["value"];
  }
  Future<Object?> composeAssistant(String text, List<String> contextLines) async {
    if (!(const {'127.0.0.1', 'localhost', '::1'}).contains(origin.host)) return null;
    final response = await _rpc('/matjari_router/v1/compose', {
      'text': text, 'context_lines': contextLines,
    });
    return response is Map ? response['layout'] : null;
  }
  /// Only called after explicit consent for this message. No history or business records.
  Future<String?> suggestAssistantTool(String text) async {
    if(text.trim().isEmpty || text.length>500) return null;
    final result=await _rpc('/matjari_router/v1/suggest',{'text':text.trim()});
    return result is Map && result['tool'] is String ? result['tool'] as String : null;
  }

  Future<int> createInboxCustomer(int company, {required String name, required String phone,
      required String address, required String number, String? photo, int? parent}) async {
    final result = await _rpc('/matjari_router/v1/inbox/customer', {
      'company': company, 'name': name, 'phone': phone, 'address': address, 'number': number,
      if (photo != null) 'photo': photo, if (parent != null) 'parent': parent,
    });
    if (result is! Map || result['company'] != company || result['id'] is! int || result['id'] <= 0) {
      throw const ChatFailure('لم يتأكد الحفظ. حدّث القائمة قبل إعادة المحاولة.');
    }
    return result['id'] as int;
  }

  Future<String> inviteInboxCustomer(int company, String identifier) async {
    final result = await _rpc('/merchant/v1/accounts/invite', {
      'company_id': company,
      if (identifier.toUpperCase().startsWith('M-')) 'platform_number': identifier.toUpperCase()
      else 'phone': identifier,
    });
    if (result is! Map || result['company_id'] != company || result['state'] is! String) {
      throw const ChatFailure('تعذر تأكيد حالة الدعوة.');
    }
    if (result['state'] == 'active') return 'الحساب مرتبط بالفعل';
    if (result['state'] == 'pending' && result['origin'] == 'merchant') return 'الدعوة بانتظار قبول العميل';
    return 'توجد علاقة سابقة. راجع طلبات الحسابات في المتجر.';
  }

  Future<Map> inboxDirectory(String kind, {int? company, int? before, String? attention, String query = ''}) async {
    final value = await _rpc('/matjari_router/v1/inbox/list', {'kind': kind,
      if (company != null) 'company': company, if (before != null) 'before': before,
      if (attention != null) 'attention': attention, if (query.isNotEmpty) 'query': query});
    if (value is! Map || value['rows'] is! List) throw const ChatFailure('تعذر تحميل قائمة الحسابات.');
    return value;
  }

  Future<Map> inboxActions(String kind, int resource, {int? company}) async {
    final data = await _rpc('/matjari_router/v1/inbox/actions', {'kind': kind,
      'resource': resource, if (company != null) 'company': company});
    if (data is! Map || data['kind'] != kind || data['resource'] != resource ||
        data['company'] != company || data['actions'] is! List) {
      throw const ChatFailure('تعذر التحقق من إجراءات الحساب.');
    }
    return data;
  }

  ScopedInboxFinance inboxFinance(int account, int? company) => ScopedInboxFinance(this, account, company);

  Future<Map> inboxCredit(int account, int? company) async {
    final data = await _rpc('/merchant/v1/accounts/credit', {'account_id': account,
      if (company != null) 'company_id': company});
    if (data is! Map || data['configured'] is! bool || data['revision'] is! int ||
        data['currency'] is! String) throw const ChatFailure('تعذر قراءة سياسة الائتمان.');
    return data;
  }

  Future<void> inboxCreditUpdate(int account, int company, int revision, num limit, int term) async {
    final data = await _rpc('/merchant/v1/accounts/credit/configure', {
      'account_id': account, 'company_id': company, 'revision': revision,
      'enabled': true, 'limit': limit, 'payment_term_id': term});
    if (data is! Map || data['configured'] != true || data['revision'] == revision) {
      throw const ChatFailure('لم يتأكد التحديث. حدّث سياسة الائتمان.');
    }
  }

  Future<Map> inboxProfile(String kind, int resource, {int? company}) async {
    final value = await _rpc('/matjari_router/v1/inbox/profile', {'kind': kind,
      'resource': resource, if (company != null) 'company': company});
    if (value is! Map || value['name'] is! String) throw const ChatFailure('تعذر تحميل معلومات الحساب.');
    return value;
  }

  Future<void> inboxRead(String kind, int resource, int lastId, {int? company}) async {
    try {
      await _rpc('/matjari_router/v1/inbox/read', {'kind': kind, 'resource': resource,
        'last_id': lastId, if (company != null) 'company': company});
    } catch (_) { /* A failed optional receipt must not prevent reading messages. */ }
  }

  ({int id, String name, bool manager, bool invoice})? workspace;

  Future<List<({int id, String name, bool manager, bool invoice})>> workspaces() async {
    final user = _uid;
    final data = await _rpc('/matjari_router/v1/workspaces', {});
    if (user == null || user != _uid || data is! Map || data['uid'] != user ||
        data['companies'] is! List) {
      throw const ChatFailure('تعذر التحقق من جهات العمل');
    }
    return [
      for (final row in data['companies'] as List)
        (id: row['id'] as int, name: row['name'] as String,
         manager: row['manager'] == true, invoice: row['invoice'] == true)
    ];
  }

  @override
  Future<int?> merchantCompany() async {
    final chosen = workspace;
    if (_uid == null || chosen == null || !chosen.manager) return null;
    final rows = await workspaces();
    return workspace == chosen && rows.contains(chosen) ? chosen.id : null;
  }

  @override
  Future<MerchantChatAccountsPage> merchantAccounts({int? companyId, int? before}) async {
    final data = await _rpc('/merchant/v1/accounts/list', {
      'state': 'active', if (companyId != null) 'company_id': companyId,
      if (before != null) 'before_id': before
    });
    if (data is! Map || data['rows'] is! List) throw const ChatFailure('تعذر تحميل الحسابات التجارية.');
    final rows = <MerchantChatAccount>[];
    for (final row in data['rows'] as List) {
      if (row is Map && row['id'] is int && row['company_id'] is int && row['state'] == 'active' &&
          (companyId == null || row['company_id'] == companyId)) {
        final name = row[companyId == null ? 'merchant' : 'customer'];
        if (name is String) rows.add(MerchantChatAccount(row['id'] as int, row['company_id'] as int, name));
      }
    }
    return MerchantChatAccountsPage(rows, data['next_before_id'] is int ? data['next_before_id'] as int : null);
  }

  @override
  Future<List<ChatMessage>> merchantMessages(int account, {int? companyId, int? before}) async {
    final data = await _rpc('/merchant/v1/chat/messages', {
      'account_id': account, if (companyId != null) 'company_id': companyId,
      if (before != null) 'before_id': before
    });
    if (data is! Map || data['rows'] is! List) throw const ChatFailure('تعذر فتح المحادثة التجارية.');
    final messages = <ChatMessage>[
      for (final row in data['rows'] as List)
        if (row is Map && row['id'] is int && row['mine'] is bool)
          ChatMessage(row['id'] as int, row['author'].toString(), plainBody(row['body']),
            row['date'].toString(), row['mine'] as bool, 0)
    ];
    if (before == null && messages.isNotEmpty) unawaited(this.inboxRead( companyId == null ? 'merchant' : 'customer' , account,
      messages.map((m) => m.id).reduce(max), company: companyId));
    return messages;
  }

  @override
  Future<void> merchantSend(int account, String text, String requestKey, {int? companyId}) async {
    final body = text.trim();
    if (body.isEmpty || body.length > 4000 || !RegExp(r'^[a-f0-9]{32}$').hasMatch(requestKey)) {
      throw const ChatFailure('تحقق من الرسالة.');
    }
    final data = await _rpc('/merchant/v1/chat/send', {
      'account_id': account, 'text': body, 'request_key': requestKey,
      if (companyId != null) 'company_id': companyId,
    });
    if (data is! Map || data['id'] is! int || data['mine'] != true) {
      throw const ChatFailure('لم يصل تأكيد الإرسال. أعد المحاولة بنفس الرسالة.');
    }
  }

  @override
  Future<List<GroupMember>> groupMembers(int channel, {String? search, List<int> known = const []}) async {
    await _checkMember(channel);
    final data = await _rpc('/mail/store', {
      'fetch_params': [['/discuss/channel/members', {
        'channel_id': channel, if (search != null && search.isNotEmpty) 'search_term': search,
        if (known.isNotEmpty) 'known_member_ids': known,
      }]], 'context': {'uid': _uid}
    });
    return parseGroupMembers(data, channel);
  }

  Future<GroupMember> _groupActor(int channel, {bool ownerOnly = false}) async {
    await _checkMember(channel);
    final channels = await _read('discuss.channel', [['id', '=', channel]], ['channel_type'], limit: 1);
    if (channels.length != 1 || channels.single['channel_type'] != 'group') {
      throw const ChatFailure('الإدارة متاحة للمجموعات فقط.');
    }
    final own = await _members(channel: channel);
    if (own.length != 1) throw const ChatFailure('لا توجد عضوية صالحة.');
    final actorId = own.single['id'];
    final actor = await _lookupGroupMember(channel, actorId as int);
    if (actor.partnerId != _partner || (actor.role != 'owner' && (ownerOnly || actor.role != 'admin'))) {
      throw const ChatFailure('لا تملك صلاحية إدارة المجموعة.');
    }
    return actor;
  }

  Future<GroupMember> _lookupGroupMember(int channel, int id) async {
    // Verify the target in the channel; roles come from the native Store.
    final rows = await _read('discuss.channel.member',
      [['id', '=', id], ['channel_id', '=', channel]], ['partner_id'], limit: 1);
    if (rows.length != 1) throw const ChatFailure('العضو غير موجود في المجموعة.');
    final partner = _relationId(rows.single['partner_id']);
    final name = _relationName(rows.single['partner_id']);
    if (partner == null || name.isEmpty) throw const ChatFailure('إدارة الضيوف غير متاحة حالياً.');
    final members = await groupMembers(channel, search: name);
    for (final member in members) {
      if (member.id == id && member.partnerId == partner) return member;
    }
    throw const ChatFailure('تعذر التحقق من دور العضو.');
  }

  @override
  Future<void> addGroupMember(int channel, ChatContact contact) async {
    await _groupActor(channel);
    final company = await _ownCompany();
    final verified = await _colleagues(company, [['id', '=', contact.userId]]);
    if (verified.length != 1 || _relationId(verified.single['partner_id']) != contact.partnerId) {
      throw const ChatFailure('هذا المستخدم ليس زميلاً مؤهلاً.');
    }
    await _rpc('/mail/store', {'fetch_params': [['/discuss/channel/add_members', {
      'channel_id': channel, 'user_ids': [contact.userId]
    }]], 'context': {'uid': _uid}});
    final rows = await _read('discuss.channel.member', [
      ['channel_id', '=', channel], ['partner_id', '=', contact.partnerId]
    ], ['id'], limit: 1);
    if (rows.isEmpty) throw const ChatFailure('لم يتأكد انضمام العضو.');
  }

  @override
  Future<void> removeGroupMember(int channel, int member) async {
    final actor = await _groupActor(channel);
    final target = await _lookupGroupMember(channel, member);
    if (target.id == actor.id || target.role == 'owner' || (actor.role != 'owner' && target.role == 'admin')) {
      throw const ChatFailure('لا يمكن إزالة هذا العضو.');
    }
    await _rpc('/discuss/channel/remove_member', {'member_id': member});
    final rows = await _read('discuss.channel.member',
      [['id', '=', member], ['channel_id', '=', channel]], ['id'], limit: 1);
    if (rows.isNotEmpty) throw const ChatFailure('لم يتأكد حذف العضو.');
  }

  @override
  Future<void> changeGroupRole(int channel, int member, bool admin) async {
    final actor = await _groupActor(channel, ownerOnly: true);
    final target = await _lookupGroupMember(channel, member);
    if (target.id == actor.id || target.role == 'owner') throw const ChatFailure('لا يمكن تعديل دور المالك.');
    await _rpc('/discuss/channel/member/set_role', {
      'member_id': member, 'channel_role': admin ? 'admin' : false,
    });
    final updated = await _lookupGroupMember(channel, member);
    if (updated.role != (admin ? 'admin' : '')) throw const ChatFailure('لم يتأكد تغيير الدور.');
  }

  @override
  Future<void> renameGroup(int channel, String name) async {
    final value = name.trim();
    if (value.isEmpty || value.length > 100) throw const ChatFailure('أدخل اسم مجموعة صالحاً.');
    await _groupActor(channel);
    await _rpc('/web/dataset/call_kw', {
      'model': 'discuss.channel', 'method': 'channel_rename',
      'args': [[channel], value], 'kwargs': {},
    });
    final rows = await _read('discuss.channel', [['id', '=', channel]], ['name'], limit: 1);
    if (rows.length != 1 || rows.single['name'] != value) throw const ChatFailure('لم يتأكد تغيير الاسم.');
  }

  @override
  Future<List<ChatContact>> findContacts(String query) async {
    final term = query.trim();
    if (term.length < 2 || term.length > 80) return [];
    final company = await _ownCompany();
    final rows = await _colleagues(company, [['name', 'ilike', term]]);
    return [
      for (final row in rows)
        if (row['id'] is int && _relationId(row['partner_id']) != null)
          ChatContact(row['id'] as int, _relationId(row['partner_id'])!, row['name'].toString())
    ];
  }

  @override
  Future<Conversation> createConversation(List<ChatContact> contacts, {String? groupName}) async {
    final name = groupName?.trim();
    final ids = contacts.map((c) => c.userId).toSet();
    if (ids.isEmpty || ids.length != contacts.length || ids.length > 20 ||
        (name == null && ids.length != 1) ||
        (name != null && (name.isEmpty || name.length > 100))) {
      throw const ChatFailure('تحقق من الأعضاء واسم المجموعة.');
    }
    final company = await _ownCompany();
    final verified = await _colleagues(company, [['id', 'in', ids.toList()]]);
    if (verified.length != ids.length || verified.any((row) =>
        !contacts.any((c) => c.userId == row['id'] && c.partnerId == _relationId(row['partner_id'])))) {
      throw const ChatFailure('أحد الأعضاء لم يعد متاحاً.');
    }
    final result = await _rpc('/mail/store', {
      'fetch_params': [[
        name == null ? '/discuss/get_or_create_chat' : '/discuss/create_group',
        name == null ? {'partners_to': [contacts.single.partnerId]} :
          {'users_to': [_uid, ...ids], 'name': name},
        1
      ]],
      'context': {'uid': _uid}
    });
    final channel = createdChannelId(result);
    await _checkMember(channel);
    final rows = await _read('discuss.channel', [['id', '=', channel]], ['name', 'channel_type'], limit: 1);
    if (rows.length != 1) throw const ChatFailure('تم الطلب لكن تعذر فتح المحادثة. حدّث القائمة.');
    return Conversation(channel, rows.first['name'].toString(), rows.first['channel_type'].toString(), 0);
  }

  @override
  Future<List<Conversation>> conversations({int offset = 0}) async =>
    _inboxConversations(await _members(offset: offset));

  /// Search the authenticated user's channel memberships, using a stable
  /// membership-ID cursor independently of the recent-conversation list.
  Future<({List<Conversation> rows, int? next})> searchInboxNative(String query, {String? type, int? before}) async {
    if (_partner == null || query.trim().isEmpty || query.length > 100 ||
        (before != null && before <= 0) ||
        (type != null && !['chat','group','channel','om_social'].contains(type))) {
      throw const ChatFailure('بحث المحادثات غير صالح.');
    }
    final members = await _read('discuss.channel.member', [
      ['partner_id', '=', _partner], ['channel_id.active', '=', true],
      ['channel_id.name', 'ilike', query.trim()],
      if (type != null) ['channel_id.channel_type', '=', type],
      if (before != null) ['id', '<', before],
    ], ['id','channel_id','message_unread_counter','is_favorite'], limit: 51, order: 'id desc');
    var last = before;
    for (final member in members) {
      final id = member['id'];
      if (id is! int || id <= 0 || (last != null && id >= last)) {
        throw const ChatFailure('تعذر التحقق من صفحة المحادثات.');
      }
      last = id;
    }
    final page = members.take(50).toList();
    return (rows: await _inboxConversations(page), next: members.length > 50 ? page.last['id'] as int : null);
  }

  Future<List<Conversation>> _inboxConversations(List<Map<String, dynamic>> members) async {
    final ids = members.map((m) => _relationId(m['channel_id'])).whereType<int>().toList();
    if (ids.isEmpty) return [];
    final records = await _read('discuss.channel', [['id', 'in', ids]],
        ['name', 'channel_type'], limit: 50);
    final byId = {for (final row in records) row['id']: row};
    Map meta = {};
    try {
      final data = await _rpc('/matjari_router/v1/inbox/native', {'ids': ids});
      if (data is Map) meta = data;
    } catch (_) { /* Native messaging stays accessible without the optional metadata router. */ }
    String value(int? id, String field) {
      final row = meta[id.toString()];
      return row is Map && row[field] is String ? row[field] as String : '';
    }
    return [
      for (final m in members)
        if (byId.containsKey(_relationId(m['channel_id'])))
          Conversation(_relationId(m['channel_id'])!,
            byId[_relationId(m['channel_id'])]!['name'].toString(),
            byId[_relationId(m['channel_id'])]!['channel_type'].toString(),
            (m['message_unread_counter'] as num?)?.toInt() ?? 0, favorite: m['is_favorite'] == true,
            lastText: value(_relationId(m['channel_id']), 'last_text'),
            lastDate: value(_relationId(m['channel_id']), 'last_date'),
            photo: value(_relationId(m['channel_id']), 'photo'),
            lastSeen: value(_relationId(m['channel_id']), 'last_seen'),
            presence: value(_relationId(m['channel_id']), 'presence'))
    ];
  }

  ChatMessage _messageFromRow(Map<String, dynamic> row, {List<ChatReaction> reactions = const []}) =>
    ChatMessage(row['id'] as int, _relationName(row['author_id']),
      plainBody(row['body']), row['date'].toString(), _relationId(row['author_id']) == _partner,
      (row['attachment_ids'] as List?)?.length ?? 0,
      parentId: _relationId(row['parent_id']), type: row['message_type'].toString(),
      pinned: row['pinned_at'] is String, reactions: reactions);

  static const _messageFields = ['author_id', 'body', 'date', 'attachment_ids', 'parent_id',
    'message_type', 'pinned_at'];

  @override
  Future<List<ChatMessage>> messages(int channel, {int? before}) async {
    await _checkMember(channel);
    final records = await _read('mail.message', [
      ['model', '=', 'discuss.channel'], ['res_id', '=', channel],
      ['message_type', '!=', 'user_notification'],
      if (before != null) ['id', '<', before],
    ], _messageFields);
    // Reactions are exposed by Discuss Store, not the administrator-only reaction_ids field.
    final data = await _rpc('/mail/store', {
      'fetch_params': [['/discuss/channel/messages', {
        'channel_id': channel, 'fetch_params': {'limit': 50, if (before != null) 'before': before}
      }, 1]], 'context': {'uid': _uid}
    });
    final groups = parseReactionGroups(data, _partner!);
    return records.map((r) => _messageFromRow(r, reactions: groups[r['id']] ?? const [])).toList();
  }

  @override
  Future<List<ChatMessage>> pinnedMessages(int channel) async {
    await _checkMember(channel);
    final records = await _read('mail.message', [
      ['model', '=', 'discuss.channel'], ['res_id', '=', channel],
      ['pinned_at', '!=', false], ['message_type', '!=', 'user_notification'],
    ], _messageFields, order: 'pinned_at desc, id desc');
    return records.map((row) => _messageFromRow(row)).toList();
  }

  @override
  Future<void> setFavorite(int channel, bool favorite) async {
    await _checkMember(channel);
    await _rpc('/mail/store', {
      'fetch_params': [['/discuss/channel/favorite', {'channel_id': channel, 'is_favorite': favorite}]],
      'context': {'uid': _uid}
    });
    final members = await _members(channel: channel);
    if (members.length != 1 || members.single['is_favorite'] != favorite) {
      throw const ChatFailure('لم يتأكد تحديث المفضلة.');
    }
  }

  @override
  Future<void> setMessagePin(int channel, int message, bool pinned) async {
    await _checkMessage(channel, message);
    await _rpc('/web/dataset/call_kw', {
      'model': 'discuss.channel', 'method': 'set_message_pin',
      'args': [[channel]], 'kwargs': {'message_id': message, 'pinned': pinned}
    });
    final rows = await _read('mail.message', [
      ['id', '=', message], ['model', '=', 'discuss.channel'], ['res_id', '=', channel]
    ], ['pinned_at'], limit: 1);
    if (rows.length != 1 || (rows.single['pinned_at'] is String) != pinned) {
      throw const ChatFailure('لم يتأكد تثبيت الرسالة.');
    }
  }

  @override
  Future<void> react(int channel, int message, String emoji, bool add) async {
    if (!chatEmojis.contains(emoji)) throw const ChatFailure('رمز غير مدعوم.');
    final row = await _checkMessage(channel, message);
    if (row['message_type'] != 'comment') throw const ChatFailure('لا يمكن التفاعل مع هذه الرسالة.');
    final data = await _rpc('/mail/message/reaction', {
      'message_id': message, 'content': emoji, 'action': add ? 'add' : 'remove'
    });
    if (data is! Map || data['mail.message'] is! List ||
        !(data['mail.message'] as List).any((r) => r is Map && r['id'] == message)) {
      throw const ChatFailure('لم يتأكد التفاعل. حدّث المحادثة.');
    }
  }

  @override
  Future<void> send(int channel, String text, {int? replyTo}) async {
    final body = text.trim();
    if (body.isEmpty || body.length > 10000) throw const ChatFailure('أدخل رسالة لا تتجاوز 10000 حرف.');
    await _checkMember(channel);
    if (replyTo != null) await _checkMessage(channel, replyTo);
    final escaped = const HtmlEscape().convert(body).replaceAll('\n', '<br>');
    final result = await _rpc('/mail/message/post', {
      'thread_model': 'discuss.channel', 'thread_id': channel,
      'post_data': {'body': '<p>$escaped</p>', 'message_type': 'comment',
        'subtype_xmlid': 'mail.mt_comment', if (replyTo != null) 'parent_id': replyTo}
    });
    if (result is! Map || result['message_id'] is! int) {
      throw const ChatFailure('لم يصل تأكيد إرسال الرسالة. حدّث المحادثة قبل إعادة الإرسال.');
    }
  }

  Future<Map<String, dynamic>> _checkMessage(int channel, int message) async {
    await _checkMember(channel);
    final rows = await _read('mail.message', [
      ['id', '=', message], ['model', '=', 'discuss.channel'], ['res_id', '=', channel],
    ], ['author_id', 'message_type', 'attachment_ids', 'body'], limit: 1);
    if (rows.length != 1) throw const ChatFailure('الرسالة غير متاحة في هذه المحادثة.');
    return rows.single;
  }

  @override
  Future<List<ChatAttachment>> attachments(int channel, {int? before}) async {
    await _checkMember(channel);
    return parseAttachments(await _rpc('/discuss/channel/attachments', {
      'channel_id': channel, 'limit': 30, if (before != null) 'before': before,
    }));
  }

  Future<void> _changeMessage(int channel, int message, String body) async {
    final row = await _checkMessage(channel, message);
    if (_relationId(row['author_id']) != _partner || row['message_type'] != 'comment' ||
        row['attachment_ids'] is! List || (row['attachment_ids'] as List).isNotEmpty ||
        plainBody(row['body']).trim().isEmpty) {
      throw const ChatFailure('التعديل والحذف متاحان لرسائلك النصية فقط.');
    }
    final result = await _rpc('/mail/message/update_content', {
      'message_id': message, 'update_data': {'body': body},
    });
    if (result is! Map || result['mail.message'] is! List ||
        !(result['mail.message'] as List).any((r) => r is Map && r['id'] == message)) {
      throw const ChatFailure('لم يصل تأكيد تعديل الرسالة. حدّث المحادثة.');
    }
  }

  @override
  Future<void> edit(int channel, int message, String text) async {
    final body = text.trim();
    if (body.isEmpty || body.length > 10000) throw const ChatFailure('أدخل نصاً صالحاً.');
    final escaped = const HtmlEscape().convert(body).replaceAll('\n', '<br>');
    await _changeMessage(channel, message, '<p>$escaped</p>');
  }

  @override
  Future<void> remove(int channel, int message) => _changeMessage(channel, message, '');

  @override
  Future<void> markRead(int channel, int message) async {
    await _checkMember(channel);
    await _rpc('/discuss/channel/mark_as_read',
      {'channel_id': channel, 'last_message_id': message});
  }

  Future<dynamic> mobile(MobileAction action, [Map<String,dynamic> params=const {}]) =>
      _rpc(action.path, params);

  @override
  Future<void> logout() async {
    await _forget();
    try {
      if (_session != null) await _rpc('/web/session/destroy', {}).timeout(const Duration(seconds: 5));
    } finally {
      close();
    }
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _bus?.dispose();
    _bus = null;
    _session = null;
    workspace = null;
    _uid = null;
    _accountName = null;
    _partner = null;
    _database = null;
    _http.close(force: true);
  }
}

/// Fixed relationship adapter: the existing read-only financial panels can be
/// reused for a merchant without changing the personal chat finance API.
class ScopedInboxFinance implements StatementService, FinancialDocumentService {
  const ScopedInboxFinance(this.api, this.account, this.company);
  final OdooDiscuss api;
  final int account;
  final int? company;
  Map<String,dynamic> scope(int requested) {
    if (requested != account || account <= 0 || (company != null && company! <= 0)) {
      throw const ChatFailure('نطاق الحساب غير صالح.');
    }
    return {'account_id': account, if (company != null) 'company_id': company};
  }
  @override
  Future<StatementPage> statement(int requested, String start, String end, {StatementCursor? after}) async {
    if (!validStatementPeriod(start, end) || (after != null && (after.id <= 0 ||
        parseStatementDate(after.date) == null || after.date.compareTo(start) < 0 || after.date.compareTo(end) > 0))) {
      throw const ChatFailure('تحقق من الفترة.');
    }
    final raw = await api._rpc('/merchant/v1/accounts/statement', {
      ...scope(requested), 'start_date': start, 'end_date': end,
      if (after != null) 'after_date': after.date, if (after != null) 'after_id': after.id});
    final result = parseStatement(raw, start, end, after: after);
    if (company != null && result.company != company) throw const ChatFailure('تغير نطاق الشركة.');
    return result;
  }
  @override
  Future<FinancialDocumentPage> financialDocuments(int requested, {required bool payments, int? before}) async {
    if (before != null && before <= 0) throw const ChatFailure('صفحة غير صالحة.');
    final raw = await api._rpc(payments ? '/merchant/v1/accounts/payments' : '/merchant/v1/accounts/invoices',
      {...scope(requested), if (before != null) 'before_id': before});
    return parseFinancialDocuments(raw, payments: payments, before: before);
  }
  @override
  Future<NativeInvoice> financialInvoice(int requested, int invoice, {int after = 0}) async {
    if (invoice <= 0 || after < 0 || after > 2147483647) throw const ChatFailure('فاتورة غير صالحة.');
    return parseNativeInvoice(await api._rpc('/merchant/v1/accounts/invoice',
      {...scope(requested), 'invoice_id': invoice, 'after_line_id': after}), invoice, after: after);
  }
}

/// Typed paths for mobile tools. A client cannot supply a URL in a card.
enum MobileAction {
  toolsProducts('/matjari_router/v1/catalog_tools/products'), toolsBarcodeSave('/matjari_router/v1/catalog_tools/barcode/save'),
  toolsPricelists('/matjari_router/v1/catalog_tools/pricelists'), toolsPricelistCreate('/matjari_router/v1/catalog_tools/pricelist/create'),
  toolsRules('/matjari_router/v1/catalog_tools/rules'), toolsRuleSave('/matjari_router/v1/catalog_tools/rule/save'),
  toolsPricePreview('/matjari_router/v1/catalog_tools/price/preview'), toolsCustomerPricelist('/matjari_router/v1/catalog_tools/customer/pricelist'),
  toolsWarehouses('/matjari_router/v1/catalog_tools/warehouses'), toolsReorder('/matjari_router/v1/catalog_tools/reorder'),
  toolsReorderSave('/matjari_router/v1/catalog_tools/reorder/save'),
  cashAccounts('/matjari_router/v1/cash/accounts'), cashEntries('/matjari_router/v1/cash/entries'),
  cashEntry('/matjari_router/v1/cash/entry'), cashSave('/matjari_router/v1/cash/save'), cashPost('/matjari_router/v1/cash/post'),
  cashCountList('/matjari_router/v1/cash/count/list'), cashCountOpen('/matjari_router/v1/cash/count/open'),
  cashCountPreview('/matjari_router/v1/cash/count/preview'), cashCountClose('/matjari_router/v1/cash/count/close'),
  workflowSale('/matjari_router/v1/workflow/sale'), workflowSaleOptions('/matjari_router/v1/workflow/sale/options'),
  workflowSaleSave('/matjari_router/v1/workflow/sale/save'),
  workflowPurchasePreview('/matjari_router/v1/workflow/purchase/preview'), workflowPurchaseConfirm('/matjari_router/v1/workflow/purchase/confirm'),
  editAddress('/matjari_router/v1/edit/address'), editAddressSave('/matjari_router/v1/edit/address/save'),
  editPlaces('/matjari_router/v1/edit/places'), editOptions('/matjari_router/v1/edit/options'),
  editVendor('/matjari_router/v1/edit/vendor'), editVendorSave('/matjari_router/v1/edit/vendor/save'),
  editDocument('/matjari_router/v1/edit/document'), editDocumentSave('/matjari_router/v1/edit/document/save'),
  operationsCapabilities('/matjari_router/v1/operations/capabilities'),
  operationsSuppliers('/matjari_router/v1/operations/suppliers'),
  operationsDocuments('/matjari_router/v1/operations/documents'),
  operationsDetail('/matjari_router/v1/operations/detail'),
  operationsJournals('/matjari_router/v1/operations/journals'),
  operationsLedger('/matjari_router/v1/operations/ledger'),
  operationsSalesReport('/matjari_router/v1/operations/sales_report'),
  saleHistory('/matjari_router/v1/sale/history'), saleDetail('/matjari_router/v1/sale/detail'),
  today('/merchant/v1/today'), voucherTotals('/vouchers/v1/counts'), voucherQueue('/vouchers/v1/list'),
  businessVouchers('/vouchers/v1/business/list'),
  directory('/merchant/v1/directory'), request('/merchant/v1/accounts/request'),
  accounts('/merchant/v1/accounts/list'), accountDecision('/merchant/v1/accounts/action'),
  projects('/matjari_router/v1/projects'), projectCreate('/matjari_router/v1/projects/create'),
  projectCancel('/matjari_router/v1/projects/cancel'), projectReview('/matjari_router/v1/projects/review'),
  projectCandidates('/matjari_router/v1/projects/candidates'), projectDecision('/matjari_router/v1/projects/decision'),
  families('/family/v1/list'), createFamily('/family/v1/create'), invite('/family/v1/invite'),
  respond('/family/v1/respond'), suspend('/family/v1/suspend'), remove('/family/v1/remove'),
  scopes('/family/v1/commerce/scopes'), grants('/family/v1/commerce/grants'),
  familyItems('/family/v1/commerce/catalog'), grant('/family/v1/commerce/grant'),
  revoke('/family/v1/commerce/revoke'), budget('/family/v1/commerce/budget'),
  setBudget('/family/v1/commerce/budget/set'),
  policies('/adaptive_credit/v1/policies'), dashboard('/adaptive_credit/v1/dashboard'),
  alerts('/adaptive_credit/v1/alerts'), products('/adaptive_credit/v1/products'),
  transfer('/adaptive_credit/v1/request'), requests('/adaptive_credit/v1/requests'),
  carriers('/merchant/v1/remote/delivery/methods'), carrier('/merchant/v1/remote/delivery/set'),
  tracking('/merchant/v1/remote/tracking'), acknowledge('/merchant/v1/remote/receipt/acknowledge'),
  returns('/merchant/v1/remote/returns'), partners('/intermerchant/v1/partners'),
  partnerStock('/intermerchant/v1/catalog'), inquiry('/intermerchant/v1/request'),
  supplierInbox('/intermerchant/v1/supplier/inbox'), supplierPrepare('/intermerchant/v1/supplier/prepare'),
  supplierAction('/intermerchant/v1/supplier/action'),
  familyPartnerBrowsing('/intermerchant/v1/family/browsing'), familyPartnerSetting('/intermerchant/v1/family/request-setting'),
  familyPartners('/intermerchant/v1/family/partners'), familyPartnerCatalog('/intermerchant/v1/family/catalog'),
  familyPartnerRequest('/intermerchant/v1/family/request'), familyPartnerRequests('/intermerchant/v1/family/requests'),
  familyPartnerWithdraw('/intermerchant/v1/family/withdraw'), familyPartnerApproval('/intermerchant/v1/family/purchase-approval'),
  familyApprovalPolicy('/family/v1/commerce/grant/approval_required'), familyApprovals('/family/v1/commerce/purchase_approvals'),
  familyApprovalDecide('/family/v1/commerce/purchase_approvals/decide'),
  familyApprovalWithdraw('/family/v1/commerce/purchase_approvals/withdraw'), familyHistory('/family/v1/commerce/history'),
  familyGrantPeriods('/family/v1/commerce/grant/periods'), familyBudgetPeriods('/family/v1/commerce/budget/periods'),
  familyPurchaseLimits('/family/v1/commerce/grant/purchase_limits'), familySinglePurchase('/family/v1/commerce/grant/single_purchase'),
  familyLimitRequests('/family/v1/commerce/limit_requests'), familyLimitSubmit('/family/v1/commerce/limit_requests/submit'),
  familyLimitDecide('/family/v1/commerce/limit_requests/decide'), familyLimitWithdraw('/family/v1/commerce/limit_requests/withdraw'),
  familyReport('/family/v1/commerce/report');

  final String path;
  const MobileAction(this.path);
}

extension MobileTools on OdooDiscuss {
  StoreSetup storeSetup(int company) => StoreSetup(company, _uid, merchantCompany, _rpc);


}

