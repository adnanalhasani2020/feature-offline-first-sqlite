import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_panel.dart';

Map<String, dynamic> row({String state = 'pending', String proposer = 'merchant', int revision = 1}) => {
  'id': 8, 'account_id': 4, 'company_id': 2, 'revision': revision,
  'kind': 'receipt', 'currency': 'YER', 'amount': 250.5,
  'payment_date': '2026-12-17', 'method': 'cash',
  'state': state, 'payment_status': 'unlinked', 'origin': proposer,
  'proposer_side': proposer, 'reference': '', 'note': '',
  'native_payment_number': null,
};

class Stub implements VoucherService {
  final calls = <Map<String, dynamic>>[];
  String state = 'pending';
  @override
  Future<VoucherPage> vouchers(int account, int? company, {int? before}) async =>
    parseVoucherPage({'rows':[row(state: state, revision: calls.isEmpty ? 1 : 2)]}, account, company);
  @override
  Future<void> decideVoucher(int account, int? company, VoucherRow voucher,
      String action, String reason) async {
    calls.add(voucherDecisionPayload(account, company, voucher, action, reason));
    state = 'confirmed';
  }
}

void main() {
  test('voucher scope and financial approval are never inferred by client', () {
    final voucher = parseVoucher(row(), 4, null);
    expect(voucher.actions(null), ['accept','reject']);
    expect(voucher.actions(2), ['withdraw']);
    expect(() => parseVoucher(row(), 5, null), throwsFormatException);
    expect(() => parseVoucher(row(), 4, 3), throwsFormatException);
    expect(() => voucherDecisionPayload(4, 2, voucher, 'accept', ''), throwsFormatException);
    expect(() => voucherDecisionPayload(4, null, voucher, 'reject', ''), throwsFormatException);
    expect(() => voucherDecisionPayload(4, null, voucher, 'approval/confirm', ''), throwsFormatException);
    expect(parseVoucher(row(state:'confirmed'), 4, null).actions(null), isEmpty);
  });
  testWidgets('customer consent requires explicit revision-bound confirmation', (tester) async {
    final service = Stub();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: VoucherPanel(
      service: service, account: 4, company: null, close: () {},
    ))));
    await tester.pumpAndSettle();
    expect(find.text('250.5 YER'), findsOneWidget);
    await tester.ensureVisible(find.text('الموافقة على الطلب'));
    await tester.tap(find.text('الموافقة على الطلب'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
    await tester.ensureVisible(find.text('تأكيد الإجراء'));
    await tester.tap(find.text('تأكيد الإجراء'));
    await tester.pumpAndSettle();
    expect(service.calls.single, {'voucher_id':8,'revision':1,'action':'accept','reason':''});
    expect(find.text('بانتظار المحاسب'), findsOneWidget);
    expect(find.text('غير مرتبط بدفعة محاسبية'), findsOneWidget);
    expect(find.text('الموافقة على الطلب'), findsNothing);
  });
}
