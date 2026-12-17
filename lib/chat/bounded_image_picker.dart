import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'voucher_proofs.dart' show maxVoucherProofBytes, voucherProofMime;

Future<Uint8List?> pickBoundedImage() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom, allowedExtensions: ['jpg','jpeg','png'],
    allowMultiple: false, withData: false, withReadStream: true,
  );
  if (result == null) return null;
  final file = result.files.single;
  if (file.size <= 0 || file.size > maxVoucherProofBytes || file.readStream == null) {
    throw const FormatException('Invalid proof size');
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in file.readStream!) {
    if (bytes.length + chunk.length > maxVoucherProofBytes) {
      throw const FormatException('Invalid proof size');
    }
    bytes.add(chunk);
  }
  final value = bytes.takeBytes();
  if (value.length != file.size || voucherProofMime(value) == null) {
    throw const FormatException('Invalid proof image');
  }
  return value;
}
