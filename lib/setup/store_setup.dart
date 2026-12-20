import '../chat/odoo_discuss.dart' show ChatFailure;

part 'setup_records.dart';
part 'setup_orders.dart';

const activities = {
  'grocery': 'بقالة ومواد غذائية',
  'retail': 'تجارة تجزئة',
  'wholesale': 'تجارة جملة',
  'restaurant': 'مطعم',
  'services': 'خدمات',
  'other': 'نشاط آخر',
};
const journalTypes = {
  'cash': 'صندوق نقدي', 'bank': 'بنك', 'credit': 'بطاقة ائتمان',
  'sale': 'مبيعات', 'purchase': 'مشتريات',
};
const activityKey = 'matjari_merchant_activity';
const requestsKey = 'matjari_accept_account_requests';
const locationKey = 'matjari_publish_location';
const notifyKey = 'matjari_notify_accounts';
const _profile = ['name', 'phone', 'email', 'city', 'street'];
const _switches = [requestsKey, locationKey, notifyKey];

typedef Values = Map<String, dynamic>;
typedef SetupRpc = Future<dynamic> Function(String path, Values params);

Never _invalid() => throw const ChatFailure('بيانات التجهيز غير مكتملة. حدّث الصفحة.');
bool _id(dynamic n) => n is int && n > 0 && n <= 2147483647;
String _label(dynamic value) =>
    value is String && value.trim().isNotEmpty ? value : _invalid();
String _relation(dynamic value, {int? expected}) {
  if (value is! List || value.length != 2 || !_id(value.first) ||
      (expected != null && value.first != expected)) _invalid();
  return _label(value.last);
}

class StoreProfile {
  final int company;
  final bool admin;
  final String country, currency;
  final Values values;
  StoreProfile._(this.company, this.admin, this.country, this.currency, this.values);

  factory StoreProfile.read(int company, bool admin, dynamic row) {
    if (!_id(company) || row is! Map || row['id'] != company ||
        row['active'] != true) _invalid();
    final data = <String,dynamic>{};
    for (final key in _profile) {
      final value = row[key];
      if (value != false && value is! String) _invalid();
      data[key] = value == false ? '' : value;
    }
    _label(data['name']);
    if (admin) {
      final activity = row[activityKey];
      if (activity != false && !activities.containsKey(activity)) _invalid();
      data[activityKey] = activity;
      for (final key in _switches) {
        if (row[key] is! bool) _invalid();
        data[key] = row[key];
      }
    }
    return StoreProfile._(company, admin,
        row['country_id'] == false ? '' : _relation(row['country_id']),
        _relation(row['currency_id']), Map.unmodifiable(data));
  }

  String text(String field) => values[field] as String;
  bool get listed => values[requestsKey] == true;
  String get activity => activities[values[activityKey]] ?? 'النشاط غير محدد';

  Values changes(Values draft) {
    if (!admin) throw const ChatFailure('التعديل متاح لمسؤول إعدادات أودو فقط.');
    final patch = <String,dynamic>{};
    for (final entry in draft.entries) {
      final key = entry.key;
      final value = entry.value;
      if (!values.containsKey(key)) _invalid();
      if (values[key] == value) continue;
      if (_profile.contains(key)) {
        if (value is! String || value.length > 254 || value.contains(RegExp(r'[\x00-\x1f]'))) {
          throw const ChatFailure('راجع طول الحقول واحذف فواصل الأسطر.');
        }
        final clean = value.trim();
        if (key == 'name' && clean.isEmpty) throw const ChatFailure('أدخل اسم المنشأة.');
        if (key == 'email' && clean.isNotEmpty &&
            !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(clean)) {
          throw const ChatFailure('راجع عنوان البريد الإلكتروني.');
        }
        if (clean != values[key]) patch[key] = clean.isEmpty ? false : clean;
      } else if (key == activityKey && (value == false || activities.containsKey(value)) ||
          _switches.contains(key) && value is bool) {
        patch[key] = value;
      } else {
        _invalid();
      }
    }
    return patch;
  }
}

class JournalInfo {
  final String name, code, type, currency;
  final int incoming, outgoing;
  const JournalInfo(this.name, this.code, this.type, this.currency, this.incoming, this.outgoing);
  factory JournalInfo.read(dynamic row, StoreProfile profile) {
    if (row is! Map || !_id(row['id']) || !journalTypes.containsKey(row['type'])) _invalid();
    _relation(row['company_id'], expected: profile.company);
    int count(dynamic lines) => lines is List && lines.every(_id) ? lines.length : _invalid();
    return JournalInfo(_label(row['name']), _label(row['code']), _label(row['type']),
        row['currency_id'] == false ? profile.currency : _relation(row['currency_id']),
        count(row['inbound_payment_method_line_ids']), count(row['outbound_payment_method_line_ids']));
  }
}

class WarehouseInfo {
  final int id;
  final String name, code;
  const WarehouseInfo(this.id, this.name, this.code);
}

class StoreSetup {
  final int company;
  final int? user;
  final Future<int?> Function() currentCompany;
  final SetupRpc _rpc;
  StoreSetup(this.company, this.user, this.currentCompany, this._rpc);

  Future<void> _checkCompany() async {
    if (!_id(company) || !_id(user) || await currentCompany() != company) {
      throw const ChatFailure('تغيّرت المنشأة أو الجلسة. أعد فتح حساب التاجر.');
    }
  }

  Future<dynamic> _call(String model, String method, List<dynamic> args,
      [Values options = const {}]) => _rpc('/web/dataset/call_kw', {
    'model': model, 'method': method, 'args': args,
    'kwargs': {...options, 'context': {if (options['context'] is Map) ...(options['context'] as Map),
      'allowed_company_ids': [company]}},
  });

  Future<bool> _group(String group) async {
    final result = await _call('res.users', 'has_group', [[user], group]);
    if (result is! bool) _invalid();
    return result;
  }

  Future<StoreProfile> profile() async {
    await _checkCompany();
    final admin = await _group('base.group_system');
    final rows = await _call('res.company', 'read', [[company]], {
      'fields': ['id', 'active', ..._profile, 'currency_id', 'country_id',
        if (admin) ...[activityKey, ..._switches]],
    });
    if (rows is! List || rows.length != 1) _invalid();
    return StoreProfile.read(company, admin, rows.single);
  }

  Future<void> save(StoreProfile original, Values draft) async {
    if (original.company != company) _invalid();
    final patch = original.changes(draft);
    if (patch.isEmpty) return;
    final current = await profile();
    // Recheck before submitting. Odoo's write ACLs remain authoritative.
    if (!current.admin || original.values.keys.any((k) => current.values[k] != original.values[k]) ||
        original.country != current.country || original.currency != current.currency) {
      throw const ChatFailure('تغيّرت بيانات المنشأة أو الصلاحيات. ارجع للتجهيز وحدّث البيانات.');
    }
    final result = await _call('res.company', 'write', [[company], patch]);
    if (result != true) _invalid();
    final after = await profile();
    if (!after.admin || after.changes(draft).isNotEmpty) {
      throw const ChatFailure('لم تتطابق البيانات بعد الحفظ. راجع إعدادات المنشأة.');
    }
  }

  Future<List<dynamic>> _rows(String model, List<String> fields,
      {List<dynamic> extra = const [], int after = 0}) async {
    if (after != 0 && !_id(after)) _invalid();
    final rows = await _call(model, 'search_read', [[
      ['company_id', '=', company], ['active', '=', true], ['id', '>', after], ...extra,
    ]], {'fields': ['id', 'company_id', 'name', 'code', ...fields], 'order': 'id', 'limit': 51});
    if (rows is! List || rows.length > 51) _invalid();
    var last = after;
    for (final row in rows) {
      if (row is! Map || !_id(row['id']) || (row['id'] as int) <= last) _invalid();
      last = row['id'] as int;
      _relation(row['company_id'], expected: company);
    }
    return rows;
  }

  Future<({List<JournalInfo> items, int? next})> journals(StoreProfile store, int after) async {
    if (store.company != company) _invalid();
    await _checkCompany();
    final rows = await _rows('account.journal', ['type', 'currency_id',
      'inbound_payment_method_line_ids', 'outbound_payment_method_line_ids'],
      extra: [['type', 'in', journalTypes.keys.toList()]], after: after);
    return (items: rows.take(50).map((r) => JournalInfo.read(r, store)).toList(),
      next: rows.length > 50 ? rows[49]['id'] as int : null);
  }

  Future<({List<WarehouseInfo> items, int? next, bool manager})> warehouses(int after) async {
    await _checkCompany();
    final manager = await _group('stock.group_stock_manager');
    final rows = await _rows('stock.warehouse', [], after: after);
    return (items: rows.take(50).map((r) => WarehouseInfo(r['id'] as int,
      _label(r['name']), _label(r['code']))).toList(),
      next: rows.length > 50 ? rows[49]['id'] as int : null, manager: manager);
  }

  Future<void> createWarehouse(String name, String code) async {
    name = name.trim();
    code = code.trim().toUpperCase();
    if (name.isEmpty || name.length > 100 || !validWarehouseCode(code)) _invalid();
    await _checkCompany();
    if (!await _group('stock.group_stock_manager')) {
      throw const ChatFailure('إضافة مستودع تتطلب صلاحية مدير المخزون.');
    }
    final id = await _call('stock.warehouse', 'create', [
      {'company_id': company, 'name': name, 'code': code}
    ]);
    if (!_id(id)) _invalid();
    final rows = await _rows('stock.warehouse', [], extra: [['id', '=', id]]);
    if (rows.length != 1 || rows.single['id'] != id ||
        rows.single['code'] != code || rows.single['name'] != name) _invalid();
  }
  Future<void> renameWarehouse(WarehouseInfo old,String name) async {
    name=name.trim();
    if(name.isEmpty||name.length>100) _invalid();
    await _checkCompany();
    if(!await _group('stock.group_stock_manager')) _invalid();
    final rows=await _rows('stock.warehouse',[],extra:[['id','=',old.id]]);
    if(rows.length!=1||rows.single['id']!=old.id||rows.single['name']!=old.name||rows.single['code']!=old.code) _invalid();
    if(name==old.name)return;
    if(await _call('stock.warehouse','write',[[old.id],{'name':name}])!=true) _invalid();
    final updated=await _rows('stock.warehouse',[],extra:[['id','=',old.id]]);
    if(updated.length!=1||updated.single['id']!=old.id||updated.single['name']!=name||updated.single['code']!=old.code) _invalid();
  }

}

bool validWarehouseCode(String value) =>
    RegExp(r'^[A-Za-z0-9_-]{1,5}$').hasMatch(value.trim());
