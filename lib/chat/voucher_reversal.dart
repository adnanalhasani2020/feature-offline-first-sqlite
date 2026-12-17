import 'voucher_service.dart';

abstract class VoucherReversalService {
  Future<VoucherRow> reverseVoucher(int account,int company,VoucherRow row,
    String action,String reason,{int? reversalId,required bool confirmed});
}

List<String> voucherReversalActions(VoucherRow row,int? company) {
  if(company==null || company!=row.company || row.state!='accepted' ||
      row.cancellationState!='agreed' ||
      (row.paymentId==null && (row.nativePayment==null || row.nativePayment!.isEmpty))) return const [];
  return [
    if(row.paymentStatus=='cancelled') 'resolve',
    if(row.paymentStatus=='needs_review' || row.paymentStatus=='linked') 'link',
    if(row.paymentStatus=='linked' && row.method=='cash') 'create',
  ];
}

String reversalPath(String action) {
  switch(action) {
    case 'resolve':return '/vouchers/v1/cancel/resolve';
    case 'link':return '/vouchers/v1/reversal/link';
    case 'create':return '/vouchers/v1/reversal/create';
    default:throw const FormatException('Invalid reversal action');
  }
}

Map<String,dynamic> reversalPayload(int account,int company,VoucherRow row,
    String action,String reason,{int? reversalId,required bool confirmed}) {
  if(account<=0 || company<=0 || row.account!=account ||
      !voucherReversalActions(row,company).contains(action) || !confirmed ||
      reason.trim().isEmpty || reason.length>1000 || reason.contains('\u0000') ||
      (action=='link' ? reversalId==null || reversalId<=0 || reversalId>2147483647 : reversalId!=null)) {
    throw const FormatException('Invalid reversal confirmation');
  }
  return {'voucher_id':row.id,'revision':row.revision,'company_id':company,
    'reason':reason.trim(),if(action=='create') 'confirmed':true,
    if(action=='link') 'reversal_id':reversalId};
}

VoucherRow parseReversalResult(Object? raw,int account,int company,VoucherRow original,
    String action,{int? reversalId}) {
  final row=parseVoucher(raw,account,company);
  if(row.id!=original.id || row.revision!=original.revision+1 ||
      row.state!='cancelled' || row.cancellationState!='resolved' ||
      row.amount!=original.amount || row.currency!=original.currency ||
      (original.paymentId!=null && row.paymentId!=original.paymentId) ||
      (original.nativePayment!=null && row.nativePayment!=original.nativePayment) ||
      row.paymentStatus!=(action=='resolve'?'cancelled':'reversed')) {
    throw const FormatException('Unconfirmed reversal');
  }
  if(action!='resolve') {
    if(raw is! Map || raw['reversal_move_id'] is! int ||
        (raw['reversal_move_id'] as int)<=0 ||
        (action=='link' && raw['reversal_move_id']!=reversalId)) {
      throw const FormatException('Missing native reversal');
    }
  }
  return row;
}
