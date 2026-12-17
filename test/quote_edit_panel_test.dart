import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/quote_edit_panel.dart';

class EditStub implements QuoteEditService {
  final changes=<Map<String,dynamic>>[];
  @override
  Future<RemoteCatalogPage> quoteEditCatalog(int account,int company,int order,String digest,String query,{int after=0}) async {
    expect([account,company,order],[4,2,9]);
    return const RemoteCatalogPage([AssistantProduct(8,'سكر','كيلو',null),AssistantProduct(9,'أرز','كيلو',null)],null,quantityPrecision:3);
  }
  @override
  Future<Map> editQuote(int account,int company,int order,String digest,Map<String,dynamic> change) async{
    changes.add(quoteEditPayload(account,company,order,digest,change));
    return {};
  }
}

Map row()=>{'id':9,'number':'SO9','total':600,'currency':'YER','preview_digest':'a'*64,
  'quantity_precision':3,'lines':[
    {'line_id':81,'product_id':8,'name':'سكر','unit':'كيلو','quantity':2,'price_unit':300},
    {'line_id':82,'product_id':10,'name':'زيت','unit':'قنينة','quantity':1,'price_unit':250},
  ]};

void main(){
  test('edit contract rejects arbitrary writes and invalid quantity',(){
    expect(quoteEditPayload(4,2,9,'a'*64,{'action':'update','line_id':81,'quantity':0.5,'price_unit':300}),
      {'account_id':4,'company_id':2,'order_id':9,'preview_digest':'a'*64,
       'change':{'action':'update','line_id':81,'quantity':0.5,'price_unit':300}});
    expect(()=>quoteEditPayload(4,2,9,'a'*64,{'action':'remove','line_id':81,'partner_id':9}),throwsA(isA<ChatFailure>()));
    expect(()=>quoteEditPayload(4,2,9,'a'*64,{'action':'add','product_id':81,'quantity':0}),throwsA(isA<ChatFailure>()));
    expect(()=>quoteEditPayload(4,2,9,'bad',{'action':'remove','line_id':81}),throwsA(isA<ChatFailure>()));
  });
  testWidgets('merchant changes quantity and price with explicit save',(tester)async{
    final stub=EditStub();
    var saved=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:QuoteEditPanel(service:stub,
      account:4,company:2,row:row(),close:(){},saved:(){saved=true;},
    ))));
    await tester.tap(find.byTooltip('تعديل سكر'));
    await tester.pumpAndSettle();
    final fields=find.byType(TextFormField);
    await tester.enterText(fields.at(0),'٠٫٥');
    await tester.enterText(fields.at(1),'٢٥٠');
    await tester.pumpAndSettle();
    expect(stub.changes,isEmpty);
    final button=find.text('حفظ التعديل في أودو');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(stub.changes.single['change'],{'action':'update','line_id':81,'quantity':0.5,'price_unit':250});
    expect(saved,isTrue);
  });
  testWidgets('addition uses original catalog and excludes existing products',(tester)async{
    final stub=EditStub();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:QuoteEditPanel(service:stub,
      account:4,company:2,row:row(),close:(){},saved:(){},
    ))));
    final add=find.text('إضافة صنف من الكتالوج');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('سكر'),findsNothing);
    await tester.ensureVisible(find.text('أرز'));
    await tester.tap(find.text('أرز'));
    await tester.pumpAndSettle();
    final button=find.text('حفظ التعديل في أودو');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(stub.changes.single['change'],{'action':'add','product_id':9,'quantity':1});
  });
}
