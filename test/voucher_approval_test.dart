import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_approval.dart';
import 'package:matjari_merchant/chat/voucher_approval_panel.dart';
import 'voucher_panel_test.dart' as fixtures;

VoucherRow original({String state = 'confirmed', String cancellation = 'none'}) =>
  parseVoucher({...fixtures.row(state:state,proposer:'customer'),
    'cancellation_state':cancellation,'cancellation_side':cancellation == 'pending' ? 'customer' : null,
  },4,2);
VoucherRow recorded({int revision = 2}) => parseVoucher({
  ...fixtures.row(state:'accepted',proposer:'customer',revision:revision),
  'cancellation_state':'none','payment_status':'linked','native_payment_number':'PAY/8','payment_id':9,
},4,2);

Map<String,dynamic> options({bool enabled = true, bool truncated = false, List<Map> candidates = const []}) => {
  'posting':{'revision':1,'posting_enabled':enabled,'rows':[
    {'journal_id':3,'journal':'Cash','method_line_id':7,'method':'Manual'},
  ]},
  'candidates':{'truncated':truncated,'rows':candidates},
};

class Stub implements VoucherApprovalService {
  final calls = <Map<String,dynamic>>[];
  @override
  Future<VoucherApprovalOptions> voucherApprovalOptions(int account,int company,VoucherRow row) async =>
    parseVoucherApprovalOptions(options(),row);
  @override
  Future<VoucherRow> approveVoucher(int account,int company,VoucherRow row,
      VoucherApprovalOptions options,VoucherApprovalChoice choice,{required bool confirmed}) async {
    calls.add(voucherApprovalPayload(account,company,row,options,choice,confirmed:confirmed));
    return recorded();
  }
}

void main() {
  test('accounting approval respects permissions, cancellation, duplicates and revision', () {
    final row = original();
    final available = parseVoucherApprovalOptions(options(),row);
    expect(canReviewVoucherApproval(row,null),isFalse);
    expect(canReviewVoucherApproval(row,3),isFalse);
    expect(canReviewVoucherApproval(original(cancellation:'pending'),2),isFalse);
    expect(parseVoucherApprovalOptions(options(enabled:false),row).choices,isEmpty);
    expect(parseVoucherApprovalOptions(options(truncated:true),row).choices,isEmpty);
    final matched = parseVoucherApprovalOptions(options(candidates:[
      {'id':9,'name':'PAY/8','state':'paid','already_linked':false,'matches':true},
      {'id':10,'name':'PAY/9','state':'draft','already_linked':false,'matches':false},
    ]),row);
    expect(matched.choices.length,1);
    expect(matched.choices.single.existing,isTrue);
    expect(voucherApprovalPayload(4,2,row,matched,matched.choices.single,confirmed:true),
      {'voucher_id':8,'revision':1,'company_id':2,'confirmed':true,'payment_id':9});
    expect(() => voucherApprovalPayload(4,2,row,matched,available.choices.single,confirmed:true),throwsFormatException);
    expect(() => voucherApprovalPayload(4,2,row,available,available.choices.single,confirmed:false),throwsFormatException);
    expect(() => voucherApprovalPayload(5,2,row,available,available.choices.single,confirmed:true),throwsFormatException);
    expect(validVoucherApproval(row,recorded()),isTrue);
    expect(validVoucherApproval(original(state:'pending'),recorded(revision:3)),isTrue);
    expect(validVoucherApproval(original(state:'pending'),recorded()),isFalse);
  });
  testWidgets('accountant confirms actual payment before sending single native approval', (tester) async {
    final service = Stub();
    VoucherRow? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:VoucherApprovalPanel(
      service:service,account:4,company:2,row:original(),close:(){},approved:(v)=>result=v,
    ))));
    await tester.pumpAndSettle();
    final select = find.text('إنشاء وترحيل دفعة: Cash — Manual');
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton,'اعتماد وتسجيل السند في أودو');
    final scroll = find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(confirm,120,scrollable:scroll);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(confirm).onPressed,isNull);
    expect(service.calls,isEmpty);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(service.calls.single,{'voucher_id':8,'revision':1,'company_id':2,'confirmed':true,'method_line_id':7});
    expect(result?.nativePayment,'PAY/8');
  });
}
