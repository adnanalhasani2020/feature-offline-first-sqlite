import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/quote_panel.dart';

class QuoteStub implements QuoteService {
  final digest = 'a' * 64;
  bool current = true;
  int reads = 0;
  final calls = <List<Object?>>[];
  @override
  Future<Map> quotes(int account, int? company, int? before) async {
    reads++;
    return {'rows': [
      {'id': 9, 'number': 'SO9', 'state': 'draft', 'stage': 'offered',
        'offer_current': current, 'offer_digest': digest, 'total': 600,
        'currency': 'YER', 'fulfillment': 'pickup', 'payment_method': 'credit',
        'lines': [{'name': 'سكر', 'quantity': 2, 'unit': 'كيلو', 'price_unit': 300, 'total': 600}]}
    ]};
  }

  @override
  Future<void> decideQuote(int account, int? company, int order, String action, String? digest) async {
    calls.add([account, company, order, action, digest]);
  }
}

void main() {
  late QuoteStub service;
  String? draft;
  Future<void> open(WidgetTester tester, {int? company, bool current = true}) async {
    service = QuoteStub()..current = current;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: QuotePanel(
      service: service, account: 4, company: company, close: () {},
      draft: (text) => draft = text))));
    await tester.pumpAndSettle();
  }

  testWidgets('accept only after confirmation and reload exact quote', (tester) async {
    await open(tester);
    expect(find.text('رفض الطلب'), findsNothing);
    await tester.tap(find.text('قبول العرض'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
    await tester.tap(find.text('تأكيد قبول العرض'));
    await tester.pumpAndSettle();
    expect(service.calls.single, [4, null, 9, 'accept', service.digest]);
    expect(service.reads, 2);
  });

  testWidgets('stale quote permits negotiation without a write', (tester) async {
    await open(tester, current: false);
    expect(find.text('قبول العرض'), findsNothing);
    await tester.tap(find.text('طلب تعديل الكمية برسالة'));
    expect(draft, contains('SO9'));
    expect(service.calls, isEmpty);
  });

  testWidgets('merchant rejection can be cancelled', (tester) async {
    await open(tester, company: 2);
    expect(find.text('قبول العرض'), findsNothing);
    expect(find.text('سحب الطلب'), findsNothing);
    await tester.tap(find.text('رفض الطلب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
    expect(find.text('تأكيد رفض الطلب'), findsNothing);
  });
}
