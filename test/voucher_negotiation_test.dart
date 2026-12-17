import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/statement_service.dart';
import 'voucher_panel_test.dart' as fixtures;

void main() {
  test('counterproposal preserves voucher ID, revision and kind', () {
    final row = parseVoucher(fixtures.row(),4,null);
    final draft = VoucherDraft(kind:'receipt', amount:'300.50',
      date:statementDate(DateTime.now()), method:'cash',
      currency:const VoucherCurrency(1,'YER',0.5), note:'new');
    final payload = voucherCounterPayload(4,null,row,draft,'تعديل المبلغ');
    expect(payload['voucher_id'],8);
    expect(payload['revision'],1);
    expect(payload['action'],'counter');
    expect(payload['proposal'],{'currency_id':1,'amount':'300.50',
      'payment_date':draft.date,'method':'cash','reference':'','note':'new'});
    expect(() => voucherCounterPayload(4,null,row,draft,''),throwsFormatException);
    expect(() => voucherCounterPayload(5,null,row,draft,'سبب'),throwsFormatException);
    expect(() => voucherCounterPayload(4,2,row,draft,'سبب'),throwsFormatException);
    expect(canCounterVoucher(parseVoucher(fixtures.row(state:'confirmed'),4,null),null),isFalse);
  });
  test('audit history verifies snapshot account, ID, revision and cursor', () {
    final event = {'id':5,'revision':1,'side':'merchant','action':'submit',
      'reason':'','date':'2026-12-17 12:00:00','snapshot':fixtures.row()};
    final raw = {'rows':[event],'next_before_id':5};
    final page = parseVoucherHistory(raw,4,null,8);
    expect(page.rows.single.snapshot.amount,250.5);
    expect(page.next,5);
    expect(() => parseVoucherHistory(raw,4,null,9),throwsFormatException);
    expect(() => parseVoucherHistory(raw,5,null,8),throwsFormatException);
    expect(() => parseVoucherHistory(raw,4,null,8,before:5),throwsFormatException);
    expect(() => parseVoucherHistory({'rows':[ {...event,'revision':2} ]},4,null,8),throwsFormatException);
  });
}
