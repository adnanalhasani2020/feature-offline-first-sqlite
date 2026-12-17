import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_submit_panel.dart';
import 'package:matjari_merchant/chat/statement_service.dart';

class SubmissionStub implements VoucherSubmissionService {
  final payloads = <Map<String, dynamic>>[];
  @override
  Future<VoucherCurrencies> voucherCurrencies(int account, int? company) async {
    expect(account, 4);
    return parseVoucherCurrencies({
      'company_currency_id':1, 'rows':[{'id':1,'code':'YER','rounding':0.5}],
    });
  }
  @override
  Future<VoucherRow> submitVoucher(int account, int? company, String key, VoucherDraft draft) async {
    payloads.add(voucherSubmitPayload(account, company, key, draft));
    if (payloads.length == 1) throw StateError('response lost');
    return parseVoucher({
      'id':8,'account_id':4,'company_id':2,'revision':1,'kind':draft.kind,
      'currency':'YER','amount':250.5,'payment_date':draft.date,'method':draft.method,
      'state':'pending','payment_status':'unlinked','origin':'customer',
      'proposer_side':'customer','reference':'','note':'','native_payment_number':null,
    },account,company);
  }
}

void main() {
  test('currency precision uses exact decimal steps and Arabic digits', () {
    expect(normalizeVoucherAmount('٢٥٠٫٥', 0.5), '250.5');
    expect(normalizeVoucherAmount('250.25', 0.5), isNull);
    expect(normalizeVoucherAmount('0', 0.01), isNull);
    expect(normalizeVoucherAmount('999999999999.999999', 0.000001), isNull);
    expect(normalizeVoucherAmount('NaN', 0.01), isNull);
    final draft = VoucherDraft(kind:'receipt', amount:'250.50',
      date:statementDate(DateTime.now()), method:'cash',
      currency: const VoucherCurrency(1,'YER',0.5));
    final data = voucherSubmitPayload(4,null,'a'*32,draft);
    expect(data['amount'], '250.50');
    expect(data['currency_id'],1);
    expect(data.containsKey('company_id'),isFalse);
    expect(() => voucherSubmitPayload(4,null,'bad',draft), throwsFormatException);
  });

  testWidgets('explicit review and retry preserve exact request', (tester) async {
    final service = SubmissionStub();
    VoucherRow? submitted;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:VoucherSubmitPanel(
      service: service, account:4, company:null, close:(){},
      submitted:(row) => submitted = row,
    ))));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextFormField,'المبلغ');
    await tester.enterText(field,'٢٥٠٫٥');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.scrollUntilVisible(find.text('مراجعة طلب السند'), 180, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('مراجعة طلب السند'));
    await tester.pumpAndSettle();
    expect(service.payloads,isEmpty);
    expect(find.text('250.5 YER'),findsOneWidget);
    await tester.ensureVisible(find.text('تأكيد تسجيل الطلب'));
    await tester.tap(find.text('تأكيد تسجيل الطلب'));
    await tester.pumpAndSettle();
    expect(service.payloads.length,1);
    expect(find.text('تعديل البيانات'),findsNothing);
    await tester.ensureVisible(find.text('إعادة إرسال الطلب نفسه'));
    await tester.tap(find.text('إعادة إرسال الطلب نفسه'));
    await tester.pumpAndSettle();
    expect(service.payloads.length,2);
    expect(service.payloads[0],service.payloads[1]);
    expect(submitted?.id,8);
  });
}
