import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_settlement.dart';
import 'voucher_settlement_test.dart' as fixtures;

Map<String,dynamic> cross() => {
  'revision':1,'invoice_id':10,'invoice_name':'INV10',
  'payment_currency_id':1,'payment_currency':'YER',
  'invoice_currency_id':2,'invoice_currency':'USD','company_currency_id':1,
  'company_amount':'250','payment_amount':'250','invoice_amount':'1',
  'payment_before':'250.5','invoice_before':'2','payment_after':'0.5','invoice_after':'1',
  'payment_company_after':'-0.5','invoice_company_after':'250',
  'exchange_expected':false,'token':'a'*64,
};
void main(){
  test('cross-currency preview binds exact native plan, scope and confirmation',(){
    final row=fixtures.receipt();
    final page=parseCrossCurrencyPage({'revision':1,'rows':[cross()]},row);
    final plan=page.rows.single;
    expect(crossCurrencyPayload(4,2,row,plan,confirmed:true),{
      'voucher_id':8,'company_id':2,'revision':1,'invoice_id':10,'token':'a'*64,'confirmed':true,
    });
    expect(()=>crossCurrencyPayload(4,2,row,plan,confirmed:false),throwsFormatException);
    expect(()=>crossCurrencyPayload(5,2,row,plan,confirmed:true),throwsFormatException);
    expect(()=>parseCrossCurrencyPlan({...cross(),'company_currency_id':3},row),throwsFormatException);
    expect(()=>parseCrossCurrencyPlan({...cross(),'invoice_amount':'3'},row),throwsFormatException);
    expect(()=>parseCrossCurrencyPlan({...cross(),'token':'bad'},row),throwsFormatException);
    expect(()=>parseCrossCurrencyPlan(cross(),fixtures.receipt(revision:2)),throwsFormatException);
  });
  test('native allocation history keeps each currency and warns of hidden matches',(){
    final row=fixtures.receipt();
    final raw={'status':'linked','currency_id':1,'available':0.5,'other_matches_hidden':true,
      'rows':[{'invoice_id':10,'name':'INV10','kind':'out_invoice',
        'amount':250,'payment_currency_id':1,'payment_currency':'YER',
        'invoice_currency_id':2,'invoice_currency':'USD','invoice_amount':1}]};
    final history=parseAllocationHistory(raw,row);
    expect(history.rows.single,['INV10','250 YER','1 USD']);
    expect(history.available,0.5);
    expect(history.hidden,isTrue);
    expect(parseAllocationHistory({'status':'reversed','rows':[],'available':null},row).available,isNull);
    expect(()=>parseAllocationHistory({...raw,'status':'reversed'},row),throwsFormatException);
    expect(()=>parseAllocationHistory({...raw,'available':-1},row),throwsFormatException);
  });
}
