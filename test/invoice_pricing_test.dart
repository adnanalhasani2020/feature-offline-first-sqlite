import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/mobile_invoice.dart';

void main(){
  final request=<Map>[
    {'id':7,'unit':2,'qty':2,'gift':false},
    {'id':7,'unit':1,'qty':3,'gift':false},
    {'id':7,'unit':1,'qty':5,'gift':true},
  ];
  Map reply()=>{'company_id':5,'customer':9,'currency':'YER','pricelist':'عرض',
    'subtotal':202.5,'lines':[
      {...request[0],'price':90,'base_price':120},
      {...request[1],'price':7.5,'base_price':10},
      {...request[2],'price':10,'base_price':10},
    ]};
  test('accepts the exact cart with gift lines excluded from subtotal',(){
    final lines=validateInvoicePrices(reply(),5,9,'YER',request);
    expect(lines.map((r)=>r['price']),[90,7.5,10]);
  });
  test('rejects different workspace, customer, currency, order or quantity',(){
    for(final data in [
      {...reply(),'company_id':6},
      {...reply(),'customer':10},
      {...reply(),'currency':'USD'},
      {...reply(),'lines':(reply()['lines'] as List).reversed.toList()},
      {...reply(),'lines':[{...request[0],'qty':3,'price':90,'base_price':120},...(reply()['lines'] as List).skip(1)]},
    ]){
      expect(()=>validateInvoicePrices(data,5,9,'YER',request),throwsFormatException);
    }
  });
  test('rejects invalid amounts and a subtotal that includes a gift',(){
    for(final total in [252.5,double.nan,-1]){
      expect(()=>validateInvoicePrices({...reply(),'subtotal':total},5,9,'YER',request),throwsFormatException);
    }
    final data=reply();
    data['lines'][0]['price']=double.infinity;
    expect(()=>validateInvoicePrices(data,5,9,'YER',request),throwsFormatException);
  });
}
