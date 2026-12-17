import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_proofs.dart';
import 'package:matjari_merchant/chat/voucher_proof_panel.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'voucher_panel_test.dart' as fixtures;

final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a+1kAAAAASUVORK5CYII=');

Map<String,dynamic> metadata() => {
  'id':1,'revision':2,'side':'customer','mime':'image/png',
  'size':png.length,'sha256':'a'*64,'date':'2026-12-17 12:00:00',
};

class Stub implements VoucherProofService {
  final calls = <Map<String,dynamic>>[];
  bool attached = false;
  @override
  Future<List<VoucherProof>> voucherProofs(int account,int? company,VoucherRow row) async =>
    parseVoucherProofs({'rows': attached ? [metadata()] : []});
  @override
  Future<Uint8List> voucherProofContent(int account,int? company,VoucherRow row,VoucherProof proof) async =>
    parseVoucherProofContent({...metadata(),'data':base64Encode(png)},proof);
  @override
  Future<VoucherRow> addVoucherProof(int account,int? company,VoucherRow row,Uint8List bytes) async {
    calls.add(voucherProofPayload(account,company,row,bytes));
    attached = true;
    return parseVoucher(fixtures.row(proposer:'customer',revision:2),account,company);
  }
}
void main() {
  test('proof responses and upload payload reject invalid type, size, scope and revision metadata', () {
    final proof = parseVoucherProof(metadata());
    final row = parseVoucher(fixtures.row(proposer:'customer'),4,null);
    expect(voucherProofMime(png),'image/png');
    expect(voucherProofMime(Uint8List(8)),isNull);
    expect(voucherProofMime(Uint8List(maxVoucherProofBytes+1)),isNull);
    expect(parseVoucherProofContent({...metadata(),'data':base64Encode(png)},proof),png);
    expect(() => parseVoucherProofContent({...metadata(),'revision':3,'data':base64Encode(png)},proof),throwsFormatException);
    expect(() => parseVoucherProofContent({...metadata(),'data':'AAAA'},proof),throwsFormatException);
    expect(() => parseVoucherProofs({'rows':[metadata(),metadata()]}),throwsFormatException);
    expect(voucherProofPayload(4,null,row,png)['revision'],1);
    expect(() => voucherProofPayload(5,null,row,png),throwsFormatException);
    expect(() => voucherProofPayload(4,2,row,png),throwsFormatException);
    expect(() => voucherProofPayload(4,null,parseVoucher(fixtures.row(state:'confirmed'),4,null),png),throwsFormatException);
  });

  testWidgets('private attachment requires explicit confirmation and refreshes revision', (tester) async {
    final service = Stub();
    final row = parseVoucher(fixtures.row(proposer:'customer'),4,null);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:VoucherProofPanel(
      service:service,account:4,company:null,row:row,close:(){},pick:() async => png,
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختيار صورة إثبات'));
    await tester.pumpAndSettle();
    expect(service.calls,isEmpty);
    await tester.scrollUntilVisible(find.text('تأكيد إرفاق الإثبات'),150,scrollable:find.descendant(of:find.byType(ListView),matching:find.byType(Scrollable)).first);
    await tester.tap(find.text('تأكيد إرفاق الإثبات'));
    await tester.pumpAndSettle();
    expect(service.calls.single['revision'],1);
    expect(service.calls.single['data'],base64Encode(png));
    expect(find.text('إثباتات السند #8 — النسخة 2'),findsOneWidget);
    expect(find.text('النسخة المرفقة: 2'),findsOneWidget);
  });
}
