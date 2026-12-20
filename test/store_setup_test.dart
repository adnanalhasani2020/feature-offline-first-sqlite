import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart' show ChatFailure;
import 'package:matjari_merchant/setup/store_setup.dart';
import 'package:matjari_merchant/setup/store_setup_page.dart';

class Server {
  bool admin = true, stock = true, ignoreWrite = false;
  int company = 7;
  final Values row = {
    'id': 7, 'active': true, 'name': 'بقالة الاختبار', 'phone': false,
    'email': false, 'street': false, 'city': 'ريمة',
    'country_id': [1, 'اليمن'], 'currency_id': [4, 'YER'],
    activityKey: 'grocery', requestsKey: false, locationKey: false, notifyKey: false,
  };
  final writes = <Values>[];
  final warehouses = <Values>[];
  final journals = <Values>[];
  late final api = StoreSetup(7, 5, () async => company, rpc);

  Future<dynamic> rpc(String path, Values p) async {
    expect(path, '/web/dataset/call_kw');
    expect(p['kwargs']['context']['allowed_company_ids'], [7]);
    final args = p['args'] as List;
    switch ('${p["model"]}.${p["method"]}') {
      case 'res.users.has_group':
        expect(args.first, [5]);
        return args.last == 'base.group_system' ? admin : stock;
      case 'res.company.read':
        expect(args.single, [7]);
        final fields = p['kwargs']['fields'] as List;
        expect(fields.contains(requestsKey), admin);
        return [{for (final field in fields) field: row[field]}];
      case 'res.company.write':
        expect(args.first, [7]);
        final patch = args.last as Values;
        writes.add(patch);
        if (!ignoreWrite) row.addAll(patch);
        return true;
      case 'stock.warehouse.create':
        final vals = args.single as Values;
        expect(vals['company_id'], 7);
        warehouses.add({...vals, 'id': 12, 'company_id': [7,'المتجر']});
        return 12;
      case 'stock.warehouse.search_read':
      case 'account.journal.search_read':
        expect(args.single.first, ['company_id', '=', 7]);
        return p['model'] == 'stock.warehouse' ? warehouses : journals;
      default:
        fail('Unexpected RPC');
    }
  }
}

void main() {
  late Server server;
  setUp(() => server = Server());

  test('Only changed fields are written. Clearing a value sends false.', () async {
    final api = server.api;
    final profile = await api.profile();
    await api.save(profile, {...profile.values, 'phone': ' 1234 ', 'city': ''});
    expect(server.writes.single, {'phone': '1234', 'city': false});
    expect((await api.profile()).text('city'), '');
    await api.save(await api.profile(), {'phone': '1234'});
    expect(server.writes, hasLength(1));
  });

  test('No arbitrary field, non-boolean flag or unknown activity is written', () async {
    final profile = await server.api.profile();
    for (final draft in <Values>[
      {'currency_id': 1}, {'name': '  '}, {activityKey: 'invalid'},
      {requestsKey: 1}, {'email': 'wrong'}, {'company_id': 8},
    ]) {
      await expectLater(server.api.save(profile, draft), throwsA(isA<ChatFailure>()));
    }
    expect(server.writes, isEmpty);
  });

  test('Check current company, privilege and stale profile before writing', () async {
    final api = server.api;
    final profile = await api.profile();
    Future<void> denied() => expectLater(api.save(profile, {requestsKey: true}),
        throwsA(isA<ChatFailure>()));
    server.company = 8;
    await denied();
    server.company = 7;
    server.admin = false;
    await denied();
    final viewer = await api.profile();
    expect(viewer.values.containsKey(requestsKey), isFalse);
    expect(() => viewer.changes({'name': 'x'}), throwsA(isA<ChatFailure>()));
    server.admin = true;
    server.row['city'] = 'مدينة أخرى';
    await denied();
    expect(server.writes, isEmpty);
  });

  test('Unconfirmed write is not retried', () async {
    server.ignoreWrite = true;
    final api = server.api;
    await expectLater(api.save(await api.profile(), {locationKey: true}),
        throwsA(isA<ChatFailure>()));
    expect(server.writes, hasLength(1));
  });

  test('Warehouse manager, company, code and read-back are required', () async {
    final api = server.api;
    server.stock = false;
    await expectLater(api.createWarehouse('مستودع', 'WH'), throwsA(isA<ChatFailure>()));
    server.stock = true;
    await expectLater(api.createWarehouse('مستودع', 'too long'), throwsA(isA<ChatFailure>()));
    expect(server.warehouses, isEmpty);
    await api.createWarehouse('مستودع', 'wh2');
    expect((await api.warehouses(0)).items.single.code, 'WH2');
    server.warehouses.single['company_id'] = [8, 'أخرى'];
    await expectLater(api.warehouses(0), throwsA(isA<ChatFailure>()));
  });

  test('Payment methods use journal currency or company fallback and reject foreign rows', () async {
    final api = server.api;
    final store = await api.profile();
    server.journals.add({'id': 4, 'company_id': [7,'المتجر'], 'name': 'نقد',
      'type': 'cash', 'code': 'CSH', 'currency_id': false,
      'inbound_payment_method_line_ids': [1,2], 'outbound_payment_method_line_ids': [3]});
    final journal = (await api.journals(store, 0)).items.single;
    expect(journal.currency, 'YER');
    expect(journal.incoming, 2);
    expect(journal.outgoing, 1);
    server.journals.single['company_id'] = [8,'أخرى'];
    await expectLater(api.journals(store, 0), throwsA(isA<ChatFailure>()));
  });

  testWidgets('Directory stays private until explicit confirmation', (tester) async {
    final store = await server.api.profile();
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(onPressed: () => Navigator.push(context,
        MaterialPageRoute(builder: (_) => StoreEditor(setup: server.api, store: store, directory: true))),
        child: const Text('فتح'))))));
    Future<void> tap(String label) async {
      final finder = find.text(label);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    await tap('فتح');
    await tap('الظهور في دليل المتاجر');
    await tap('حفظ في أودو');
    await tap('تراجع');
    expect(server.writes, isEmpty);
    await tap('حفظ في أودو');
    await tap('تأكيد');
    expect(server.writes.single, {requestsKey: true});
    expect(find.text('فتح'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Warehouse and journal views render native records', (tester) async {
    final store = await server.api.profile();
    await server.api.createWarehouse('مستودع رئيسي', 'A1');
    await tester.pumpWidget(MaterialApp(home: warehousePage(server.api, store)));
    await tester.pumpAndSettle();
    expect(find.text('مستودع رئيسي'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(home: journalPage(server.api, store)));
    await tester.pumpAndSettle();
    expect(find.textContaining('لا توجد يوميات'), findsOneWidget);
  });
}
