part of 'store_setup.dart';

enum SetupKind { categories, units, suppliers, currencies, journals, staff, opening, products }

const _accountGroup = 'account.group_account_manager';
const _productGroup = 'product.group_product_manager';
const _adminGroup = 'base.group_system';
const _stockGroup = 'stock.group_stock_manager';
const _purchaseGroup = 'purchase.group_purchase_manager';
const _managerKey = 'matjari_account_manager_ids';

const _models = {
  SetupKind.categories: 'product.category',
  SetupKind.units: 'uom.uom',
  SetupKind.suppliers: 'res.partner',
  SetupKind.currencies: 'res.currency',
  SetupKind.journals: 'account.journal',
  SetupKind.staff: 'res.users',
  SetupKind.opening: 'account.account',
  SetupKind.products: 'product.template',
};
const _fields = {
  SetupKind.categories: ['company_id', 'parent_id', 'complete_name'],
  SetupKind.units: ['active', 'relative_uom_id', 'relative_factor'],
  SetupKind.suppliers: ['company_id', 'supplier_rank', 'phone', 'email', 'city'],
  SetupKind.currencies: ['active', 'full_name', 'symbol', 'rate_date', 'inverse_rate'],
  SetupKind.journals: ['company_id', 'code', 'type', 'currency_id',
    'inbound_payment_method_line_ids', 'outbound_payment_method_line_ids', 'default_account_id'],
  SetupKind.staff: ['company_ids', 'company_id', 'share', 'active', 'role', 'login'],
  SetupKind.opening: ['company_ids', 'code', 'account_type', 'currency_id', 'opening_balance'],
  SetupKind.products: ['company_id', 'categ_id', 'default_code'],
};
const _openingTypes = ['asset_cash','asset_current','asset_non_current','asset_prepayments',
  'asset_fixed','liability_current','liability_non_current','equity','equity_retained'];

int? _relId(dynamic value) {
  if (value == false || value == null) return null;
  _relation(value);
  return (value as List).first as int;
}
String _optional(dynamic value) => value == false || value == null ? '' :
    value is String ? value : _invalid();
String _requiredText(String value, {int max=150}) {
  final v = value.trim();
  if(v.isEmpty || v.length > max || v.contains(RegExp(r'[\x00-\x1f]'))) _invalid();
  return v;
}

class SetupRecord {
  final int id;
  final String name;
  final Values fields;
  SetupRecord._(this.id, this.name, this.fields);
  factory SetupRecord.read(dynamic row) {
    if(row is! Map || !_id(row['id'])) _invalid();
    return SetupRecord._(row['id'] as int,_label(row['name']),Map<String,dynamic>.unmodifiable(row));
  }
  int? related(String key)=>_relId(fields[key]);
  String relation(String key)=>fields[key]==false||fields[key]==null?'':_relation(fields[key]);
  String text(String key)=>_optional(fields[key]);
  bool flag(String key)=>fields[key]==true;
  num number(String key) {
    final n=fields[key];
    if(n is! num || !n.isFinite) _invalid();
    return n;
  }
  List<int> ids(String key) {
    final v=fields[key];
    if(v is! List || !v.every(_id)) _invalid();
    return v.cast<int>();
  }
}
class SetupRecords {
  final List<SetupRecord> items;
  final int? next;
  final bool manager, canActivate;
  final Set<int> accountManagers;
  final String openingState, openingDate;
  const SetupRecords(this.items,this.next,this.manager,
    {this.canActivate=false, this.accountManagers=const {}, this.openingState='', this.openingDate=''});
}

extension StorePreparation on StoreSetup {
  Future<bool> _can(SetupKind kind) async {
    if(kind==SetupKind.staff || kind==SetupKind.units) {
      return _group(_adminGroup);
    }
    if(kind==SetupKind.currencies)return await _group(_adminGroup)||await _group(_accountGroup);
    final group=switch(kind) {
      SetupKind.categories || SetupKind.products => _productGroup,
      SetupKind.suppliers => _purchaseGroup,
      _ => _accountGroup,
    };
    return await _group(group) || (kind==SetupKind.categories && await _group(_stockGroup));
  }

  List<dynamic> _domain(SetupKind kind)=>switch(kind) {
    SetupKind.categories => [['company_id','in',[false,company]]],
    SetupKind.suppliers => [['company_id','=',company],['supplier_rank','>',0],['active','=',true]],
    SetupKind.journals => [['company_id','=',company],['active','=',true],['type','in',journalTypes.keys.toList()]],
    SetupKind.staff => [['company_ids','in',[company]],['share','=',false],['active','=',true]],
    SetupKind.opening => [['company_ids','in',[company]],['active','=',true]],
    SetupKind.products => [['company_id','=',company],['active','=',true]],
    _ => [],
  };

  bool _inScope(SetupKind kind, SetupRecord row) => switch(kind) {
    SetupKind.categories => row.related('company_id')==null || row.related('company_id')==company,
    SetupKind.suppliers => row.related('company_id')==company && row.number('supplier_rank')>0,
    SetupKind.journals => row.related('company_id')==company && journalTypes.containsKey(row.text('type')),
    SetupKind.staff => row.ids('company_ids').contains(company) && row.fields['share']==false && row.flag('active'),
    SetupKind.opening => row.ids('company_ids').contains(company),
    SetupKind.products => row.related('company_id')==company,
    SetupKind.units || SetupKind.currencies => row.fields['active'] is bool,
  };

  Future<SetupRecords> records(SetupKind kind, String query, int after) async {
    await _checkCompany();
    final manager=await _can(kind);
    if((kind==SetupKind.staff || kind==SetupKind.opening) && !manager) {
      throw const ChatFailure('هذه الشاشة متاحة لمسؤول الإعدادات أو المحاسبة المختص.');
    }
    if(query.length>100 || after < 0) _invalid();
    final domain=[..._domain(kind),['id','>',after],if(query.trim().isNotEmpty)['name','ilike',query.trim()]];
    final raw=await _call(_models[kind]!,'search_read',[domain],{
      'fields':['id','name',..._fields[kind]!], 'order':'id', 'limit':51,
      if(kind==SetupKind.units||kind==SetupKind.currencies)
        'context':{'allowed_company_ids':[company],'active_test':false},
    });
    if(raw is! List || raw.length>51) _invalid();
    var last=after;
    final rows=<SetupRecord>[];
    for(final value in raw) {
      final row=SetupRecord.read(value);
      if(row.id<=last || !_inScope(kind,row)) _invalid();
      last=row.id; rows.add(row);
    }
    Set<int> managers={};
    var state='', date='';
    if(kind==SetupKind.staff) {
      final companyRow=await _companyFields([_managerKey]);
      final ids=companyRow[_managerKey];
      if(ids is! List || !ids.every(_id)) _invalid();
      managers=ids.cast<int>().toSet();
    }
    if(kind==SetupKind.opening) {
      final opening=await _opening();
      state=opening.state; date=opening.date;
    }
    return SetupRecords(rows.take(50).toList(),rows.length>50?rows[49].id:null,manager,
      canActivate:kind==SetupKind.currencies&&await _group(_adminGroup),accountManagers:managers,openingState:state,openingDate:date);
  }

  Future<Values> _companyFields(List<String> fields) async {
    final rows=await _call('res.company','read',[[company]],{'fields':['id',...fields]});
    if(rows is! List || rows.length!=1 || rows.single is! Map || rows.single['id']!=company) _invalid();
    return Map<String,dynamic>.from(rows.single as Map);
  }
  Future<SetupRecord> _record(SetupKind kind,int id) async {
    if(!_id(id)) _invalid();
    final raw=await _call(_models[kind]!,'read',[[id]],{'fields':['id','name',..._fields[kind]!]});
    if(raw is! List || raw.length!=1) _invalid();
    final row=SetupRecord.read(raw.single);
    if(row.id!=id || !_inScope(kind,row)) _invalid();
    return row;
  }

  Future<void> _require(SetupKind kind) async {
    await _checkCompany();
    if(!await _can(kind)) throw const ChatFailure('لا تملك صلاحية تعديل هذه الإعدادات.');
  }
  Future<void> _unique(SetupKind kind,List<dynamic> domain) async {
    final n=await _call(_models[kind]!,'search_count',[domain],{
      'context':{'allowed_company_ids':[company],'active_test':false}});
    if(n is! int) _invalid();
    if(n>0) throw const ChatFailure('يوجد سجل مطابق بالفعل. ابحث عنه وراجعه قبل الإضافة.');
  }
  Future<SetupRecord> _create(SetupKind kind,Values values) async {
    final id=await _call(_models[kind]!,'create',[values]);
    if(!_id(id)) _invalid();
    return _record(kind,id as int);
  }

  Future<void> createCategory(String name,{int? parent}) async {
    final clean=_requiredText(name);
    await _require(SetupKind.categories);
    if(parent!=null) await _record(SetupKind.categories,parent);
    final domain=[['company_id','in',[false,company]],['name','=ilike',clean],['parent_id','=',parent??false]];
    await _unique(SetupKind.categories,domain);
    final row=await _create(SetupKind.categories,{
      'name':clean,'company_id':company,if(parent!=null)'parent_id':parent});
    if(row.name!=clean || row.related('parent_id')!=parent || row.related('company_id')!=company) _invalid();
  }

  Future<void> assignCategory(SetupRecord product,int category) async {
    await _require(SetupKind.products);
    await _record(SetupKind.categories,category);
    final current=await _record(SetupKind.products,product.id);
    if(current.related('categ_id')!=product.related('categ_id')) _invalid();
    if(current.related('categ_id')==category) return;
    if(await _call('product.template','write',[[current.id],{'categ_id':category}])!=true) _invalid();
    if((await _record(SetupKind.products,current.id)).related('categ_id')!=category) _invalid();
  }

  Future<void> createUnit(String name,{int? reference,num factor=1}) async {
    final clean=_requiredText(name);
    if(!factor.isFinite || factor<=0 || factor>1000000000 || (reference==null && factor!=1)) _invalid();
    await _require(SetupKind.units);
    if(reference!=null && !(await _record(SetupKind.units,reference)).flag('active')) _invalid();
    await _unique(SetupKind.units,[['name','=ilike',clean]]);
    final row=await _create(SetupKind.units,{'name':clean,'relative_factor':factor,
      if(reference!=null)'relative_uom_id':reference});
    if(row.name!=clean || row.related('relative_uom_id')!=reference || row.number('relative_factor')!=factor) _invalid();
  }

  Future<void> createSupplier(String name,String phone,String city,String email) async {
    final clean=_requiredText(name);
    final data=_supplierFields(phone,city,email);
    await _require(SetupKind.suppliers);
    await _unique(SetupKind.suppliers,[['company_id','=',company],['name','=ilike',clean]]);
    final row=await _create(SetupKind.suppliers,{'name':clean,'company_id':company,'supplier_rank':1,...data});
    if(row.name!=clean || data.entries.any((e)=>row.text(e.key)!=e.value)) _invalid();
  }
  Values _supplierFields(String phone,String city,String email) {
    final all={'phone':phone.trim(),'city':city.trim(),'email':email.trim()};
    if(all.values.any((v)=>v.length>150 || v.contains(RegExp(r'[\x00-\x1f]'))) ||
        (all['email']!.isNotEmpty&&!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(all['email']!))) _invalid();
    return all;
  }
  Future<void> updateSupplier(SetupRecord old,String name,String phone,String city,String email) async {
    final data={'name':_requiredText(name),..._supplierFields(phone,city,email)};
    await _require(SetupKind.suppliers);
    final current=await _record(SetupKind.suppliers,old.id);
    if(data.keys.any((k)=>current.text(k)!=old.text(k))) _invalid();
    final patch={for(final e in data.entries) if(current.text(e.key)!=e.value)e.key:e.value};
    if(patch.isEmpty)return;
    if(await _call('res.partner','write',[[old.id],patch])!=true) _invalid();
    final after=await _record(SetupKind.suppliers,old.id);
    if(patch.entries.any((e)=>after.text(e.key)!=e.value)) _invalid();
  }

  Future<void> activateCurrency(int id) async {
    await _checkCompany();
    if(!await _group(_adminGroup))throw const ChatFailure('تنشيط العملة يتطلب مسؤول الإعدادات.');
    final row=await _record(SetupKind.currencies,id);
    if(row.flag('active'))return;
    if(await _call('res.currency','write',[[id],{'active':true}])!=true) _invalid();
    if(!(await _record(SetupKind.currencies,id)).flag('active')) _invalid();
  }
  Future<void> addRate(int id,String date,num unitsPerForeign) async {
    if(!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
       DateTime.tryParse(date)?.toIso8601String().substring(0,10)!=date ||
       !unitsPerForeign.isFinite || unitsPerForeign<=0 || unitsPerForeign>1e12) _invalid();
    await _checkCompany();
    if(!await _group(_accountGroup)) throw const ChatFailure('سعر الصرف يتطلب صلاحية مدير المحاسبة.');
    final context=await _companyFields(['root_id','currency_id']);
    if(_relId(context['root_id'])!=company) {
      throw const ChatFailure('يُضبط سعر الصرف من الشركة الرئيسية في أودو.');
    }
    if(_relId(context['currency_id'])==id || !(await _record(SetupKind.currencies,id)).flag('active')) _invalid();
    final rows=await _call('res.currency.rate','search_read',[[['company_id','=',company],['currency_id','=',id],['name','=',date]]],{'fields':['id'],'limit':1});
    if(rows is! List || rows.isNotEmpty) throw const ChatFailure('يوجد سعر لهذا التاريخ؛ راجعه في أودو.');
    final created=await _call('res.currency.rate','create',[{
      'currency_id':id,'company_id':company,'name':date,'inverse_company_rate':unitsPerForeign}]);
    if(!_id(created)) _invalid();
    final check=await _call('res.currency.rate','read',[[created]],{
      'fields':['id','company_id','currency_id','name','inverse_company_rate']});
    if(check is! List || check.length!=1 || check.single['id']!=created ||
      _relId(check.single['company_id'])!=company || _relId(check.single['currency_id'])!=id ||
      check.single['name']!=date || check.single['inverse_company_rate'] is! num ||
      ((check.single['inverse_company_rate'] as num)-unitsPerForeign).abs()>unitsPerForeign*1e-8) _invalid();
  }

  Future<List<SetupRecord>> activeCurrencies() async {
    await _checkCompany();
    final raw=await _call('res.currency','search_read',[[['active','=',true]]],{
      'fields':['id','name','active'],'order':'name','limit':250});
    if(raw is! List || raw.length>=250) _invalid();
    return raw.map((r){
      final row=SetupRecord.read(r);
      if(!row.flag('active')) _invalid();
      return row;
    }).toList();
  }
  Future<void> createJournal(String name,String code,String type,int? currency) async {
    final clean=_requiredText(name);
    final prefix=code.trim().toUpperCase();
    if(!validWarehouseCode(prefix) || !['cash','bank'].contains(type)) _invalid();
    await _require(SetupKind.journals);
    if(currency!=null && !(await _record(SetupKind.currencies,currency)).flag('active')) _invalid();
    await _unique(SetupKind.journals,[['company_id','=',company],['code','=ilike',prefix]]);
    final row=await _create(SetupKind.journals,{'name':clean,'code':prefix,'type':type,'company_id':company,
      if(currency!=null)'currency_id':currency});
    if(row.name!=clean || row.text('code')!=prefix || row.text('type')!=type ||
        row.related('currency_id')!=currency || row.related('default_account_id')==null) _invalid();
  }
  Future<void> renameJournal(SetupRecord old,String name) async {
    final clean=_requiredText(name);
    await _require(SetupKind.journals);
    final current=await _record(SetupKind.journals,old.id);
    if(current.name!=old.name || current.text('type')!=old.text('type')) _invalid();
    if(current.name==clean)return;
    if(await _call('account.journal','write',[[old.id],{'name':clean}])!=true||
        (await _record(SetupKind.journals,old.id)).name!=clean) _invalid();
  }

  Future<void> setAccountManager(int id,bool enabled) async {
    await _require(SetupKind.staff);
    final employee=await _record(SetupKind.staff,id);
    if(employee.ids('company_ids').length!=1 || employee.related('company_id')!=company ||
        id==user || employee.text('role')=='group_system') _invalid();
    final result=await _call('res.company','write',[[company],{_managerKey:[[enabled?4:3,id]]}]);
    if(result!=true) _invalid();
    final row=await _companyFields([_managerKey]);
    if(row[_managerKey] is! List || (row[_managerKey] as List).contains(id)!=enabled) _invalid();
  }

  Future<({int? id,String state,String date})> _opening() async {
    final row=await _companyFields(['account_opening_move_id','account_opening_date']);
    final id=_relId(row['account_opening_move_id']);
    var state='new';
    if(id!=null){
      final moves=await _call('account.move','read',[[id]],{'fields':['id','company_id','state']});
      if(moves is! List || moves.length!=1 || moves.single['id']!=id ||
          _relId(moves.single['company_id'])!=company) _invalid();
      state=_label(moves.single['state']);
    }
    return (id:id,state:state,date:_optional(row['account_opening_date']));
  }

  Future<void> addOpeningBalance(SetupRecord account,num amount) async {
    if(!amount.isFinite || amount==0 || amount.abs()>1e12) _invalid();
    await _require(SetupKind.opening);
    final row=await _record(SetupKind.opening,account.id);
    final scope=await _companyFields(['currency_id']);
    final opening=await _opening();
    if(!['new','draft'].contains(opening.state) || opening.date.isEmpty ||
        row.number('opening_balance')!=0 || row.ids('company_ids').length!=1 ||
        !_openingTypes.contains(row.text('account_type')) ||
        (row.related('currency_id')!=null && row.related('currency_id')!=_relId(scope['currency_id']))) {
      throw const ChatFailure('راجع الرصيد في أودو؛ هذه الشاشة تدعم الأرصدة الجديدة البسيطة بعملة المنشأة فقط.');
    }
    if(opening.id!=null) {
      final lines=await _call('account.move.line','search_count',[[['move_id','=',opening.id],['account_id','=',row.id]]]);
      if(lines!=0) throw const ChatFailure('لهذا الحساب أسطر افتتاحية سابقة؛ راجعها في أودو.');
    }
    if(await _call('account.account','write',[[row.id],{'opening_balance':amount}])!=true) _invalid();
    final after=await _record(SetupKind.opening,row.id);
    if((after.number('opening_balance')-amount).abs()>1e-8 || (await _opening()).state!='draft') _invalid();
  }
}

bool canAddOpening(SetupRecord r) => _openingTypes.contains(r.text('account_type')) &&
    r.ids('company_ids').length==1 && r.number('opening_balance')==0;
