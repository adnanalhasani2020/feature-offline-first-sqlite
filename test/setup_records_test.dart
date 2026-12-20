import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart' show ChatFailure;
import 'package:matjari_merchant/setup/store_setup.dart';
import 'package:matjari_merchant/setup/setup_records_page.dart';

class SetupServer {
  int company=7, next=20;
  bool allowed=true;
  final Map<String,List<Values>> data={
    'res.company':[{'id':7,'name':'متجر اختباري','active':true,'phone':false,'email':false,
      'street':false,'city':false,'country_id':false,'root_id':[7,'متجر'],
      'currency_id':[1,'YER'],'account_opening_move_id':false,'account_opening_date':'2026-01-01',
      activityKey:'grocery',requestsKey:false,locationKey:false,notifyKey:false,
      'matjari_account_manager_ids':<int>[]}],
    'product.category':[{'id':1,'name':'أغذية','complete_name':'أغذية','company_id':false,'parent_id':false}],
    'product.template':[{'id':2,'name':'أرز','company_id':[7,'متجر'],'categ_id':[1,'أغذية'],'default_code':'R1'}],
    'uom.uom':[{'id':3,'name':'حبة','active':true,'relative_uom_id':false,'relative_factor':1}],
    'res.partner':[],
    'account.journal':[],
    'res.currency':[
      {'id':1,'name':'YER','active':true,'full_name':'ريال','symbol':'ر','rate_date':false,'inverse_rate':1},
      {'id':2,'name':'USD','active':false,'full_name':'دولار','symbol':'USD','rate_date':false,'inverse_rate':1}],
    'res.currency.rate':[],
    'res.users':[{'id':6,'name':'موظف','login':'worker','company_ids':[7],'company_id':[7,'متجر'],
      'active':true,'share':false,'role':'regular_user'}],
    'account.account':[{'id':8,'name':'صندوق','code':'1001','account_type':'asset_cash',
      'company_ids':[7],'currency_id':false,'opening_balance':0}],
    'account.move':[],
    'account.move.line':[],
  };
  final writes=<String>[];
  late final api=StoreSetup(7,5,()async=>company,rpc);
  Future<dynamic> rpc(String path,Values p) async {
    expect(path,'/web/dataset/call_kw');
    final opts=p['kwargs'] as Map;
    expect(opts['context']['allowed_company_ids'],[7]);
    final model=p['model'] as String, method=p['method'] as String;
    final args=p['args'] as List;
    if(method=='has_group')return allowed;
    final rows=data[model]!;
    bool matches(Values row,List conditions){
      for(final c in conditions){
        final field=c[0],op=c[1],v=c[2];
        final raw=row[field]??(field=='active'?true:false);
        final value=raw is List&&raw.length==2&&raw.last is String?raw.first:raw;
        if(op=='='&&value!=v)return false;
        if(op=='>'&&(!(value is num)||value<=(v as num)))return false;
        if(op=='in'&&!(value is List?value.any((x)=>(v as List).contains(x)):(v as List).contains(value)))return false;
        if(op=='=ilike'&&value.toString().toLowerCase()!=v.toString().toLowerCase())return false;
        if(op=='ilike'&&!value.toString().contains(v.toString()))return false;
      }
      return true;
    }
    if(method=='read'||method=='search_read'||method=='search_count'){
      final result=method=='read'?rows.where((r)=>(args.first as List).contains(r['id'])):
        rows.where((r)=>matches(r,args.first as List));
      if(method=='search_count')return result.length;
      return result.take((opts['limit'] as int?)??100).map((r)=>Map<String,dynamic>.of(r)).toList();
    }
    if(method=='create'){
      writes.add('$model.create');
      final v=Values.of(args.single as Map<String,dynamic>);
      v['id']=next++;
      if(v['company_id'] is int)v['company_id']=[v['company_id'],'متجر'];
      if(v['relative_uom_id'] is int)v['relative_uom_id']=[v['relative_uom_id'],'حبة'];
      if(v['parent_id'] is int)v['parent_id']=[v['parent_id'],'أغذية'];
      if(model=='product.category')v['complete_name']=v['name'];
      if(model=='uom.uom')v['active']=true;
      if(model=='account.journal'){
        v['default_account_id']=[9,'نقد'];v['currency_id']=v['currency_id']==null?false:[v['currency_id'],'USD'];
        v['inbound_payment_method_line_ids']=[1];v['outbound_payment_method_line_ids']=[2];
      }
      if(model=='res.currency.rate')v['currency_id']=[v['currency_id'],'USD'];
      rows.add(v);return v['id'];
    }
    if(method=='write'){
      writes.add('$model.write');
      final row=rows.firstWhere((r)=>r['id']==args.first.first);
      final patch=args.last as Map;
      for(final e in patch.entries){
        if(e.key=='matjari_account_manager_ids'){
          final command=e.value.single;
          final ids=row[e.key] as List;
          if(command[0]==4){ids.add(command[1]);}else{ids.remove(command[1]);}
        }else if(e.key=='categ_id'){row[e.key]=[e.value,'مجموعة'];}
        else{row[e.key]=e.value;}
      }
      if(model=='account.account'){
        data['res.company']!.first['account_opening_move_id']=[50,'قيد'];
        data['account.move']!.add({'id':50,'company_id':[7,'متجر'],'state':'draft'});
      }
      return true;
    }
    fail('Unexpected $model.$method');
  }
}

void main(){
  late SetupServer fake;
  setUp(()=>fake=SetupServer());

  test('Native category and unit creation validate scope and conversion',()async{
    final api=fake.api;
    await api.createCategory('حبوب',parent:1);
    final categories=await api.records(SetupKind.categories,'حبوب',0);
    expect(categories.items.single.related('company_id'),7);
    await api.assignCategory((await api.records(SetupKind.products,'',0)).items.single,categories.items.single.id);
    await api.createUnit('كرتون 12',reference:3,factor:12);
    final unit=(await api.records(SetupKind.units,'كرتون',0)).items.single;
    expect(unit.number('relative_factor'),12);
    await expectLater(api.createUnit('bad',reference:3,factor:0),throwsA(isA<ChatFailure>()));
    await expectLater(api.createCategory('حبوب',parent:1),throwsA(isA<ChatFailure>()));
  });

  test('Supplier edits, journal creation and rates use native records',()async{
    final api=fake.api;
    await api.createSupplier('مورد','777','صنعاء','a@example.org');
    final supplier=(await api.records(SetupKind.suppliers,'',0)).items.single;
    await api.updateSupplier(supplier,'مورد','733','ريمة','');
    expect((await api.records(SetupKind.suppliers,'',0)).items.single.text('phone'),'733');
    await api.activateCurrency(2);
    await api.createJournal('صندوق دولار','USD','cash',2);
    expect((await api.records(SetupKind.journals,'',0)).items.single.related('currency_id'),2);
    await api.addRate(2,'2026-12-20',500);
    expect(fake.data['res.currency.rate']!.single['inverse_company_rate'],500);
    await expectLater(api.addRate(2,'2026-12-20',510),throwsA(isA<ChatFailure>()));
  });

  test('Denied writes and cross-company attempts are rejected',()async{
    final api=fake.api;
    fake.allowed=false;
    await expectLater(api.createCategory('Test'),throwsA(isA<ChatFailure>()));
    await expectLater(api.createSupplier('Test','','',''),throwsA(isA<ChatFailure>()));
    fake.allowed=true;fake.company=8;
    await expectLater(api.createJournal('Test','CSH','cash',null),throwsA(isA<ChatFailure>()));
    expect(fake.writes,isEmpty);
    fake.company=7;
    fake.data['product.category']!.first['company_id']=[8,'آخر'];
    await expectLater(api.createCategory('Test',parent:1),throwsA(isA<ChatFailure>()));
    expect(fake.writes,isEmpty);
  });

  test('Merchant permission is scoped and opening balance cannot overwrite',()async{
    final api=fake.api;
    await api.setAccountManager(6,true);
    expect((await api.records(SetupKind.staff,'',0)).accountManagers,{6});
    fake.data['res.users']!.first['company_ids']=[7,8];
    await expectLater(api.setAccountManager(6,false),throwsA(isA<ChatFailure>()));
    final acc=(await api.records(SetupKind.opening,'',0)).items.single;
    await api.addOpeningBalance(acc,1500);
    expect((await api.records(SetupKind.opening,'',0)).openingState,'draft');
    await expectLater(api.addOpeningBalance(acc,1900),throwsA(isA<ChatFailure>()));
    expect(fake.data['account.account']!.first['opening_balance'],1500);
  });

  testWidgets('Setup records fit a small phone and present native record actions',(tester)async{
    tester.view.physicalSize=const Size(320,568);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store=await fake.api.profile();
    await tester.pumpWidget(MaterialApp(home:preparationPage(fake.api,store,SetupKind.categories)));
    await tester.pumpAndSettle();
    expect(find.text('أغذية'),findsOneWidget);
    expect(find.text('إضافة مجموعة رئيسية'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
