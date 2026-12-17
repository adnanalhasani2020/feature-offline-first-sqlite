import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_settlement.dart';
import 'package:matjari_merchant/chat/voucher_settlement_panel.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'voucher_panel_test.dart' as fixtures;

VoucherRow receipt({int revision = 1, String cancellation = 'none'}) => parseVoucher({
  ...fixtures.row(state:'accepted',proposer:'customer',revision:revision),
  'amount':250.5,'payment_status':'linked','native_payment_number':'PAY/8',
  'cancellation_state':cancellation,'cancellation_side':cancellation == 'pending' ? 'customer' : null,
},4,2);

Map<String,dynamic> optionsData() => {
  'revision':1,'currency_id':1,'currency':'YER','available':250.5,
  'rows':[
    {'invoice_id':10,'name':'INV10','residual':100,'suggested_amount':100,'suggested_amount_text':'100'},
    {'invoice_id':9,'name':'INV9','residual':200,'suggested_amount':200,'suggested_amount_text':'200'},
  ],
};
Map<String,dynamic> planData() => {
  'revision':1,'currency_id':1,'currency':'YER','available':250.5,'allocated':250.5,'remaining':0,
  'rows':[
    {'invoice_id':10,'name':'INV10','residual':100,'amount':100,'amount_text':'100'},
    {'invoice_id':9,'name':'INV9','residual':200,'amount':150.5,'amount_text':'150.5'},
  ],
};

class Stub implements VoucherSettlementService {
  final previews = <Map<String,dynamic>>[], confirms = <Map<String,dynamic>>[];
  @override
  Future<SettlementOptions> settlementOptions(int account,int company,VoucherRow row,{int? before}) async =>
    parseSettlementOptions(optionsData(),row,before:before);
  @override
  Future<SettlementPlan> previewSettlement(int account,int company,VoucherRow row,
      SettlementOptions options,List<int> invoices) async {
    previews.add(settlementPreviewPayload(account,company,row,options,invoices));
    return parseSettlementPlan(planData(),row,invoices,1);
  }
  @override
  Future<VoucherRow> confirmSettlement(int account,int company,VoucherRow row,
      SettlementPlan plan,{required bool confirmed}) async {
    confirms.add(settlementConfirmPayload(account,company,row,plan,confirmed:confirmed));
    return receipt(revision:2);
  }
}

void main() {
  test('settlement uses exact server allocation order and rejects stale or foreign requests', () {
    final row=receipt();
    final opts=parseSettlementOptions(optionsData(),row);
    final plan=parseSettlementPlan(planData(),row,[10,9],1);
    expect(canSettleVoucher(row,null),isFalse);
    expect(canSettleVoucher(receipt(cancellation:'pending'),2),isFalse);
    expect(settlementPreviewPayload(4,2,row,opts,[10,9])['invoice_ids'],[10,9]);
    expect(() => settlementPreviewPayload(4,2,row,opts,[10,10]),throwsFormatException);
    expect(() => settlementPreviewPayload(4,2,row,opts,[99]),throwsFormatException);
    expect(() => parseSettlementPlan(planData(),row,[9,10],1),throwsFormatException);
    expect(() => parseSettlementPlan(planData(),receipt(revision:2),[10,9],1),throwsFormatException);
    expect(() => settlementConfirmPayload(4,2,row,plan,confirmed:false),throwsFormatException);
    expect(() => settlementConfirmPayload(5,2,row,plan,confirmed:true),throwsFormatException);
    expect(settlementConfirmPayload(4,2,row,plan,confirmed:true),{
      'voucher_id':8,'company_id':2,'revision':1,'confirmed':true,
      'allocations':[{'invoice_id':10,'amount':'100'},{'invoice_id':9,'amount':'150.5'}],
    });
  });

  testWidgets('preview then confirm partial allocation across two invoices', (tester) async {
    final service=Stub();
    VoucherRow? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:VoucherSettlementPanel(
      service:service,account:4,company:2,row:receipt(),close:(){},settled:(r)=>result=r,
    ))));
    await tester.pumpAndSettle();
    final scroll=find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first;
    for(final name in ['INV10','INV9']) {
      final tile=find.widgetWithText(CheckboxListTile,name);
      await tester.scrollUntilVisible(tile,120,scrollable:scroll);
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(find.text('معاينة خطة التسوية'),120,scrollable:scroll);
    await tester.tap(find.text('معاينة خطة التسوية'));
    await tester.pumpAndSettle();
    expect(service.previews.single['invoice_ids'],[10,9]);
    expect(service.confirms,isEmpty);
    final table=find.byType(MatjariBusinessTable);
    await tester.scrollUntilVisible(table,120,scrollable:scroll);
    expect(find.text('150.5'),findsOneWidget);
    final button=find.widgetWithText(FilledButton,'تأكيد التسوية المحاسبية');
    await tester.scrollUntilVisible(button,120,scrollable:scroll);
    expect(tester.widget<FilledButton>(button).onPressed,isNull);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(service.confirms.single['allocations'],[
      {'invoice_id':10,'amount':'100'},{'invoice_id':9,'amount':'150.5'},
    ]);
    expect(result?.revision,2);
  });
}
