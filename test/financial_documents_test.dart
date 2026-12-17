import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/financial_documents.dart';
import 'package:matjari_merchant/chat/financial_documents_panel.dart';
import 'package:matjari_a2ui/business_catalog.dart';

const invoice = {'id': 8, 'number': 'INV8', 'type': 'out_invoice',
  'date': '2026-12-17', 'currency': 'YER', 'total': 500,
  'remaining': 250, 'payment_state': 'partial', 'source': 'platform',
  'untaxed': 450, 'tax': 50};
const payment = {'id': 9, 'number': 'PAY9', 'direction': 'inbound',
  'date': '2026-12-17', 'currency': 'YER', 'amount': 250,
  'state': 'paid', 'source': 'platform'};
Map detailResponse() => {...invoice, 'lines': [
  {'id': 1, 'description': 'سكر', 'quantity': 2.75, 'unit_price': 200,
    'discount': 10, 'subtotal': 450, 'total': 500},
], 'next_after_line_id': null};

class Stub implements FinancialDocumentService {
  final calls = <String>[];
  @override
  Future<FinancialDocumentPage> financialDocuments(int account,
      {required bool payments, int? before}) async {
    expect(account, 4);
    calls.add(payments ? 'payment' : 'invoice');
    return parseFinancialDocuments({'rows': [payments ? payment : invoice]},
      payments: payments, before: before);
  }
  @override
  Future<NativeInvoice> financialInvoice(int account, int id, {int after = 0}) async {
    expect(account, 4);
    calls.add('detail:$id');
    return parseNativeInvoice(detailResponse(), id, after: after);
  }
}

void main() {
  test('native documents preserve original amount, reject wrong scopes and cursors', () {
    final page = parseFinancialDocuments({'rows': [invoice]}, payments: false);
    expect(page.rows.single.remaining, 250);
    expect(parseNativeInvoice(detailResponse(), 8).lines.single[1], '2.75');
    expect(() => parseNativeInvoice(detailResponse(), 9), throwsFormatException);
    expect(() => parseFinancialDocuments({'rows': [invoice]}, payments: false, before: 8), throwsFormatException);
    expect(() => parseFinancialDocuments({'rows': [{...payment, 'state': 'draft'}]}, payments: true), throwsFormatException);
    expect(parseFinancialDocuments({'rows': [], 'next_before_id': 4}, payments: false, before: 9).next, 4);
  });
  testWidgets('customer reads invoice lines and posted payments without a write', (tester) async {
    final service = Stub();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FinancialDocumentsPanel(
      service: service, account: 4, close: () {},
    ))));
    expect(service.calls, isEmpty);
    await tester.tap(find.text('تحديث المستندات'));
    await tester.pumpAndSettle();
    expect(find.text('INV8'), findsOneWidget);
    await tester.ensureVisible(find.text('تفاصيل INV8'));
    await tester.tap(find.text('تفاصيل INV8'));
    await tester.pumpAndSettle();
    expect(find.byType(MatjariBusinessTable), findsOneWidget);
    expect(find.text('2.75'), findsOneWidget);
    expect(find.text('الضريبة: 50 YER'), findsOneWidget);
    await tester.tap(find.text('المدفوعات'));
    await tester.pumpAndSettle();
    expect(find.text('PAY9'), findsOneWidget);
    expect(find.text('INV8'), findsNothing);
    expect(find.text('تفاصيل PAY9'), findsNothing);
    expect(service.calls, ['invoice','detail:8','payment']);
  });
}
