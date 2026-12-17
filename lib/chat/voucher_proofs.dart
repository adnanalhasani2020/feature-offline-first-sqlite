import 'dart:convert';
import 'dart:typed_data';
import 'voucher_service.dart';

const maxVoucherProofBytes = 2 * 1024 * 1024;
const maxVoucherProofEncoded = 2796204;

abstract class VoucherProofService {
  Future<List<VoucherProof>> voucherProofs(int account, int? company, VoucherRow row);
  Future<Uint8List> voucherProofContent(int account, int? company, VoucherRow row, VoucherProof proof);
  Future<VoucherRow> addVoucherProof(int account, int? company, VoucherRow row, Uint8List bytes);
}

class VoucherProof {
  final int id, revision, size;
  final String side, mime, digest, date;
  const VoucherProof(this.id, this.revision, this.size, this.side, this.mime, this.digest, this.date);
}

Never _invalid() => throw const FormatException('Invalid voucher proof');
bool _id(Object? v) => v is int && v > 0 && v <= 2147483647;

bool canAttachVoucherProof(VoucherRow row, int? company) =>
    row.state == 'pending' && row.paymentStatus == 'unlinked' &&
    (company == null || row.company == company) &&
    row.proposer == (company == null ? 'customer' : 'merchant');

void checkProofScope(int account, int? company, VoucherRow row) {
  if (!_id(account) || row.account != account ||
      (company != null && (!_id(company) || row.company != company))) _invalid();
}

String? voucherProofMime(Uint8List bytes) {
  if (bytes.length < 8 || bytes.length > maxVoucherProofBytes) return null;
  const png = [137,80,78,71,13,10,26,10];
  if (List.generate(8, (i) => bytes[i] == png[i]).every((v) => v)) return 'image/png';
  if (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255) return 'image/jpeg';
  return null;
}

VoucherProof parseVoucherProof(Object? raw) {
  if (raw is! Map || !_id(raw['id']) || !_id(raw['revision']) ||
      raw['size'] is! int || (raw['size'] as int) <= 0 ||
      (raw['size'] as int) > maxVoucherProofBytes ||
      !['merchant','customer'].contains(raw['side']) ||
      !['image/jpeg','image/png'].contains(raw['mime']) ||
      raw['sha256'] is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(raw['sha256'] as String) ||
      raw['date'] is! String || (raw['date'] as String).length > 40) _invalid();
  return VoucherProof(raw['id'] as int, raw['revision'] as int, raw['size'] as int,
    raw['side'] as String, raw['mime'] as String, raw['sha256'] as String, raw['date'] as String);
}

List<VoucherProof> parseVoucherProofs(Object? raw) {
  if (raw is! Map || raw['rows'] is! List || (raw['rows'] as List).length > 3) _invalid();
  final ids = <int>{}, digests = <String>{};
  final rows = <VoucherProof>[];
  for (final item in raw['rows'] as List) {
    final proof = parseVoucherProof(item);
    if (!ids.add(proof.id) || !digests.add(proof.digest)) _invalid();
    rows.add(proof);
  }
  return List.unmodifiable(rows);
}

Uint8List parseVoucherProofContent(Object? raw, VoucherProof expected) {
  final proof = parseVoucherProof(raw);
  if (proof.id != expected.id || proof.digest != expected.digest ||
      proof.revision != expected.revision || proof.size != expected.size ||
      proof.side != expected.side || proof.mime != expected.mime || raw is! Map) _invalid();
  final data = raw['data'];
  if (data is! String || data.length > maxVoucherProofEncoded ||
      data.length != ((proof.size + 2) ~/ 3) * 4 ||
      !RegExp(r'^[A-Za-z0-9+/]*={0,2}$').hasMatch(data)) _invalid();
  final bytes = base64Decode(data);
  if (bytes.length != proof.size || voucherProofMime(bytes) != proof.mime ||
      base64Encode(bytes) != data) _invalid();
  return bytes;
}

Map<String,dynamic> voucherProofPayload(int account, int? company, VoucherRow row, Uint8List bytes) {
  checkProofScope(account, company, row);
  if (!canAttachVoucherProof(row, company) || voucherProofMime(bytes) == null) _invalid();
  return {'voucher_id':row.id, 'revision':row.revision,
    if (company != null) 'company_id':company, 'data':base64Encode(bytes)};
}
