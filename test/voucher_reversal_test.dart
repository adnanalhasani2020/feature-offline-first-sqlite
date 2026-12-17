import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_reversal.dart';
import 'voucher_panel_test.dart' as fixtures;

VoucherRow original({String payment='linked',String cancellation='agreed',String method='cash'}) =>
  parseVoucher({...fixtures.row(state:'accepted',revision:2),
    'payment_status':payment,'native_payment_number':'PAY/8',
    'cancellation_state':cancellation,'cancellation_side':'customer','method':method},4,2);

void main(){
  test('reversal requires agreed cancellation, merchant scope and explicit confirmation',(){
    final row=original();
    expect(voucherReversalActions(row,null),isEmpty);
    expect(voucherReversalActions(row,3),isEmpty);
    expect(voucherReversalActions(original(cancellation:'pending'),2),isEmpty);
    expect(voucherReversalActions(original(method:'bank'),2),['link']);
    expect(voucherReversalActions(original(payment:'cancelled'),2),['resolve']);
    expect(reversalPayload(4,2,row,'create','سبب التصحيح',confirmed:true),
      {'voucher_id':8,'revision':2,'company_id':2,'reason':'سبب التصحيح','confirmed':true});
    expect(()=>reversalPayload(4,2,row,'create','سبب',confirmed:false),throwsFormatException);
    expect(()=>reversalPayload(5,2,row,'create','سبب',confirmed:true),throwsFormatException);
    expect(()=>reversalPayload(4,2,row,'link','سبب',confirmed:true),throwsFormatException);
    expect(reversalPayload(4,2,row,'link','سبب',reversalId:12,confirmed:true)['reversal_id'],12);
  });
  test('native reversal result preserves original payment and verifies reversal ID',(){
    final row=original();
    final raw={...fixtures.row(state:'cancelled',revision:3),
      'payment_status':'reversed','native_payment_number':'PAY/8',
      'cancellation_state':'resolved','cancellation_side':'customer','reversal_move_id':12};
    expect(parseReversalResult(raw,4,2,row,'link',reversalId:12).paymentStatus,'reversed');
    expect(()=>parseReversalResult(raw,4,2,row,'link',reversalId:13),throwsFormatException);
    expect(()=>parseReversalResult({...raw,'native_payment_number':'PAY/9'},4,2,row,'create'),throwsFormatException);
  });
}
