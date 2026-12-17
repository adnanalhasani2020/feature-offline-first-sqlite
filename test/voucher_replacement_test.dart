import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_reversal.dart';
import 'package:matjari_merchant/chat/statement_service.dart';
import 'voucher_panel_test.dart' as fixtures;

Map<String,dynamic> originalData() => {
  ...fixtures.row(state:'cancelled',revision:3),
  'cancellation_state':'resolved','cancellation_side':'customer',
  'payment_status':'reversed','payment_id':9,'native_payment_number':'PAY/8',
  'reversal_move_id':12,'replacement_id':null,'replaces_id':null,
};
void main(){
  test('replacement uses original kind, exact revision, scoped retry key and linked result',(){
    final original=parseVoucher(originalData(),4,null);
    final draft=VoucherDraft(kind:'receipt',amount:'300.5',date:statementDate(DateTime.now()),
      method:'cash',currency:const VoucherCurrency(1,'YER',0.5));
    final key='a'*32;
    expect(canReplaceVoucher(original,null),isTrue);
    expect(canReplaceVoucher(original,3),isFalse);
    expect(canReplaceVoucher(parseVoucher({...originalData(),'replacement_id':14},4,null),null),isFalse);
    expect(canReplaceVoucher(parseVoucher({...originalData(),'payment_status':'needs_review'},4,null),null),isFalse);
    final payload=voucherReplacementPayload(4,null,original,key,draft);
    expect(payload,{'voucher_id':8,'revision':3,'request_key':key,'currency_id':1,
      'amount':'300.5','payment_date':draft.date,'method':'cash','reference':'','note':''});
    expect(()=>voucherReplacementPayload(5,null,original,key,draft),throwsFormatException);
    final result={...fixtures.row(proposer:'customer',revision:2),'id':14,
      'amount':300.5,'payment_date':draft.date,'replaces_id':8,'replacement_id':null,
      'cancellation_state':'none','payment_id':null};
    expect(parseReplacementResult(result,4,null,original,draft).replacesId,8);
    expect(()=>parseReplacementResult({...result,'replaces_id':7},4,null,original,draft),throwsFormatException);
    expect(()=>parseReplacementResult({...result,'amount':400},4,null,original,draft),throwsFormatException);
    expect(()=>parseVoucher({...originalData(),'replacement_id':8},4,null),throwsFormatException);
  });
  test('native reversal remains linkable when review hides payment number',(){
    final row=parseVoucher({...originalData(),'state':'accepted','revision':2,
      'cancellation_state':'agreed','payment_status':'needs_review',
      'native_payment_number':null,'reversal_move_id':null},4,2);
    expect(voucherReversalActions(row,2),['link']);
    expect(parseReversalResult(originalData(),4,2,row,'link',reversalId:12).paymentId,9);
    expect(()=>parseReversalResult({...originalData(),'payment_id':10},4,2,row,'link',reversalId:12),throwsFormatException);
  });
}
