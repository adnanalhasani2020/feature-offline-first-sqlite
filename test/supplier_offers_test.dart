import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/supplier_offers.dart';

const request = {'rfq_id': 12, 'payer_id': 2, 'payer': 'متجر الشريك', 'currency': 'YER',
  'lines': [{'product_id': 7, 'name': 'أرز', 'quantity': 2, 'unit': 'كيس'}]};
const draft = {'id': 15, 'rfq_id': 12, 'number': 'S00015', 'state': 'draft', 'currency': 'YER', 'total': 2000,
  'published': false, 'withdrawn': false, 'publication_revision': 0,
  'execution_consent_current': false, 'authorization_available': false};

void main() {
  test('supplier snapshots reject unrelated requests and authorization', () {
    final rfq = SupplierRequest.read(request);
    expect(SupplierOffer.read(draft, rfq).total, 2000);
    expect(() => SupplierOffer.read({...draft, 'rfq_id': 13}, rfq), throwsFormatException);
    expect(() => SupplierOffer.read({...draft, 'authorization_available': true}, rfq), throwsFormatException);
    expect(() => SupplierOffer.read({...draft, 'currency': 'USD'}, rfq), throwsFormatException);
    expect(() => SupplierOffer.read(draft, rfq, quote: 16), throwsFormatException);
    expect(() => SupplierRequest.read({...request, 'lines': []}), throwsFormatException);
    expect(() => SupplierOffer.read({...draft, 'published': true}, rfq), throwsFormatException);
  });
  testWidgets('inbox does not create a draft until the user confirms', (tester) async {
    final calls = <MobileAction>[];
    await tester.pumpWidget(MaterialApp(home: supplierInboxFor((action, params) async {
      calls.add(action);
      expect(params['company_id'], 3);
      if (action == MobileAction.supplierInbox) return {'rows': [request], 'next_after_id': null};
      expect(action, MobileAction.supplierPrepare);
      expect(params['rfq_id'], 12);
      return draft;
    }, 3)));
    await tester.pumpAndSettle();
    expect(find.text('متجر الشريك'), findsOneWidget);
    expect(calls, [MobileAction.supplierInbox]);
    await tester.tap(find.text('إعداد أو فتح مسودة العرض'));
    await tester.pumpAndSettle();
    expect(calls, [MobileAction.supplierInbox]);
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(calls, [MobileAction.supplierInbox]);
    await tester.tap(find.text('إعداد أو فتح مسودة العرض'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(calls, [MobileAction.supplierInbox, MobileAction.supplierPrepare]);
    expect(find.text('S00015'), findsOneWidget);
  });
}
