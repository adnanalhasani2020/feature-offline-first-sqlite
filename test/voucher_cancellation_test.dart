import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_panel.dart';
import 'voucher_panel_test.dart' as fixtures;

VoucherRow record({String state = 'confirmed', String cancellation = 'none',
    String? side, int revision = 1, String payment = 'unlinked'}) => parseVoucher({
  ...fixtures.row(state:state,revision:revision),
  'cancellation_state': cancellation, 'cancellation_side':side,
  'cancellation_reason': cancellation == 'none' ? '' : 'طلب تصحيح',
  'payment_status':payment,
},4,null);

class Stub implements VoucherService, VoucherCancellationService {
  VoucherRow current = record();
  final calls = <Map<String,dynamic>>[];
  @override
  Future<VoucherPage> vouchers(int account,int? company,{int? before}) async =>
    VoucherPage([current],null);
  @override
  Future<void> decideVoucher(int account,int? company,VoucherRow row,String action,String reason) async {
    throw StateError('Unexpected decision');
  }
  @override
  Future<VoucherRow> cancelVoucher(int account,int? company,VoucherRow row,String action,String reason) async {
    calls.add(voucherCancellationPayload(account,company,row,action,reason));
    current = record(cancellation:'pending',side:'customer',revision:2);
    return current;
  }
}

void main() {
  test('bilateral cancellation restricts decisions and requires reasons', () {
    final original = record();
    expect(voucherCancellationActions(original,null),['request']);
    expect(voucherCancellationActions(record(state:'pending'),null),isEmpty);
    expect(() => voucherCancellationPayload(4,null,original,'request',''),throwsFormatException);
    expect(() => voucherCancellationPayload(5,null,original,'request','سبب'),throwsFormatException);
    final pending = record(cancellation:'pending',side:'customer',revision:2);
    expect(voucherCancellationActions(pending,null),['withdraw']);
    expect(voucherCancellationActions(pending,2),['accept','reject']);
    expect(voucherCancellationPayload(4,2,pending,'accept',''),{
      'voucher_id':8,'revision':2,'company_id':2,'reason':'','accept':true,
    });
    expect(() => voucherCancellationPayload(4,null,pending,'accept',''),throwsFormatException);
    expect(voucherCancellationPath('accept'),'/vouchers/v1/cancel/decide');
    expect(() => voucherCancellationPath('resolve'),throwsFormatException);
    expect(validCancellationResult(pending,record(state:'cancelled',cancellation:'resolved',side:'customer',revision:3),'accept'),isTrue);
    final linked = record(state:'accepted',cancellation:'pending',side:'customer',revision:2,payment:'linked');
    expect(validCancellationResult(linked,record(state:'accepted',cancellation:'agreed',side:'customer',revision:3,payment:'linked'),'accept'),isTrue);
    expect(validCancellationResult(linked,record(state:'cancelled',cancellation:'resolved',side:'customer',revision:3),'accept'),isFalse);
    expect(voucherCancellationActions(record(state:'accepted',cancellation:'agreed',side:'customer',payment:'linked'),2),isEmpty);
    expect(voucherCancellationActions(parseVoucher(fixtures.row(state:'confirmed'),4,null),null),isEmpty);
  });
  testWidgets('request cancellation only after explicit confirmation', (tester) async {
    final service = Stub();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:VoucherPanel(
      service:service,account:4,company:null,close:(){},
    ))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('طلب إلغاء السند'));
    await tester.tap(find.text('طلب إلغاء السند'));
    await tester.pumpAndSettle();
    expect(service.calls,isEmpty);
    final field = find.widgetWithText(TextFormField,'سبب الإلغاء');
    await tester.scrollUntilVisible(field,100,scrollable:find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first);
    await tester.enterText(field,'طلب تصحيح');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('تأكيد الإجراء'),100,scrollable:find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton,'تأكيد الإجراء');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(confirm).onPressed,isNotNull);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(service.calls.length,1);
    expect(service.calls.single['revision'],1);
    expect(service.calls.single['reason'],'طلب تصحيح');
    expect(find.text('إلغاء بانتظار الطرف الآخر'),findsOneWidget);
    expect(find.text('سحب طلب الإلغاء'),findsOneWidget);
    expect(find.text('الموافقة على الإلغاء'),findsNothing);
  });
}
