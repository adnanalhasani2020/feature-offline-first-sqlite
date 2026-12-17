import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/statement_service.dart';
import 'package:matjari_merchant/chat/statement_panel.dart';
import 'package:matjari_a2ui/business_catalog.dart';

Map<String, dynamic> response(String start, String end, {int id = 8, bool more = true}) => {
  'company_id': 2, 'currency': 'YER', 'start_date': start, 'end_date': end,
  'opening': 100, 'debit': 250, 'credit': 50, 'closing': 300,
  'current_net_receivable': 275, 'includes_legacy': false,
  'rows': [{'id': id, 'date': start, 'document': 'INV$id',
    'debit': 125.5, 'credit': 0, 'balance': 125.5, 'current_residual': 100, 'source': 'platform'}],
  'next_cursor': more ? {'after_date': start, 'after_id': id} : null,
};

class Stub implements StatementService {
  final calls = <int>[];
  @override
  Future<StatementPage> statement(int account, String start, String end,
      {StatementCursor? after}) async {
    expect(account, 4);
    calls.add(after?.id ?? 0);
    return parseStatement(response(start, end, id: after == null ? 8 : 9,
      more: after == null), start, end, after: after);
  }
}

void main() {
  test('strict dates, cursor and totals', () {
    const a = '2026-12-01', b = '2026-12-17';
    expect(validStatementPeriod(a, b), isTrue);
    expect(validStatementPeriod('2026-02-30', b), isFalse);
    expect(validStatementPeriod('2024-01-01', b), isFalse);
    final page = parseStatement(response(a,b), a,b);
    expect(page.closing, 300);
    expect(page.rows.single[2], '125.5');
    expect(page.next!.id, 8);
    expect(() => parseStatement(response(a,b), a,b, after: StatementCursor(a,8)), throwsFormatException);
    expect(() => parseStatement({...response(a,b), 'closing': double.nan}, a,b), throwsFormatException);
    expect(() => parseStatement({...response(a,b), 'next_cursor': {'after_date':a,'after_id':9}}, a,b), throwsFormatException);
  });

  testWidgets('read-only statement pages keep native period totals', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = Stub();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatementPanel(
      service: service, account: 4, close: () {},
    ))));
    expect(service.calls, isEmpty);
    await tester.tap(find.text('عرض كشف الحساب'));
    await tester.pumpAndSettle();
    expect(find.byType(MatjariBusinessTable), findsOneWidget);
    expect(find.text('INV8'), findsOneWidget);
    expect(find.text('الرصيد الختامي'), findsOneWidget);
    expect(find.text('300 YER'), findsOneWidget);
    await tester.ensureVisible(find.text('الصفحة التالية'));
    await tester.tap(find.text('الصفحة التالية'));
    await tester.pumpAndSettle();
    expect(find.text('INV9'), findsOneWidget);
    expect(find.text('INV8'), findsNothing);
    expect(find.text('الرصيد الختامي'), findsOneWidget);
    expect(find.text('300 YER'), findsOneWidget);
    expect(service.calls, [0,8]);
  });
}
