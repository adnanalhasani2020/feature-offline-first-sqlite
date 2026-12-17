import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_purchase_allocations.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'voucher_settlement_test.dart' as fixtures;

Map<String,dynamic> allocation()=>{'invoice_id':10,'name':'INV10','kind':'out_invoice',
  'payment_currency_id':1,'payment_currency':'YER','invoice_currency_id':1,
  'invoice_currency':'YER','amount':100,'invoice_amount':100};
Map<String,dynamic> familyData()=>{'family_id':7,'voucher_id':8,'status':'linked',
  'currency_id':1,'basis':'current_native_invoice_allocations','other_allocations_excluded':true,
  'rows':[{
    ...allocation(),'source':'sale','orders':[{'id':10,'reference':'SO10'},{'id':11,'reference':'SO11'}],
  }]};
void main(){
  test('family owner directory never converts membership into ownership',(){
    final owned=parseOwnedVoucherFamilies({'owned':[{'id':7,'name':'Family','archived':false}],
      'memberships':[{'family_id':9,'family':'Other family','state':'active'}]});
    expect(owned.map((f)=>f.id),[7]);
    expect(parseOwnedVoucherFamilies({'owned':[],'memberships':[{'family_id':9}]}),isEmpty);
    expect(()=>parseOwnedVoucherFamilies({'owned':[{'id':7,'name':'Family','archived':false},
      {'id':7,'name':'Duplicate','archived':false}]}),throwsFormatException);
  });
  test('family allocation matches selected voucher and family and counts invoice amount once',(){
    final row=fixtures.receipt();
    final result=parsePurchaseAllocations(familyData(),row,family:7);
    expect(result.excluded,isTrue);
    expect(result.rows,[
      ['INV10','طلب بيع','SO10','100 YER'],
      ['INV10','طلب بيع','SO11','—'],
    ]);
    expect(()=>parsePurchaseAllocations(familyData(),row,family:9),throwsFormatException);
    expect(()=>parsePurchaseAllocations({...familyData(),'voucher_id':9},row,family:7),throwsFormatException);
    expect(()=>parsePurchaseAllocations({...familyData(),'status':'reversed'},row,family:7),throwsFormatException);
    expect(()=>checkPurchaseScope(5,null,row),throwsFormatException);
    expect(()=>checkPurchaseScope(4,3,row),throwsFormatException);
    final wrongKind=VoucherRow(id:row.id,account:row.account,company:row.company,
      revision:row.revision,kind:'disbursement',currency:row.currency,date:row.date,method:row.method,
      state:row.state,paymentStatus:row.paymentStatus,origin:row.origin,proposer:row.proposer,
      reference:row.reference,note:row.note,nativePayment:row.nativePayment,amount:row.amount);
    expect(()=>checkPurchaseScope(4,2,wrongKind),throwsFormatException);
  });
  test('POS allocations require credit order references and matching invoice currency',(){
    final raw={'status':'linked','currency_id':1,'basis':'current_native_invoice_allocations',
      'other_allocations_excluded':false,'rows':[{
        ...allocation(),'pos_order_id':5,'pos_reference':'POS/005',
      }]};
    expect(parsePurchaseAllocations(raw,fixtures.receipt()).rows.single,
      ['INV10','نقطة بيع','POS/005','100 YER']);
    expect(()=>parsePurchaseAllocations({...raw,'rows':[allocation()]},fixtures.receipt()),throwsFormatException);
    expect(()=>parsePurchaseAllocations({...raw,'rows':[{
      ...allocation(),'pos_order_id':5,'pos_reference':'POS/005','invoice_currency':'USD',
    }]},fixtures.receipt()),throwsFormatException);
  });
}
