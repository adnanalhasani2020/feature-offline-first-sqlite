import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'voucher_proofs.dart';
import 'voucher_service.dart';

Future<Uint8List?> pickVoucherProof() async {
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

class VoucherProofPanel extends StatefulWidget {
  final VoucherProofService service;
  final int account;
  final int? company;
  final VoucherRow row;
  final VoidCallback close;
  final Future<Uint8List?> Function() pick;
  const VoucherProofPanel({super.key, required this.service, required this.account,
    required this.company, required this.row, required this.close, required this.pick});

  @override
  State<VoucherProofPanel> createState() => _VoucherProofPanelState();
}

class _VoucherProofPanelState extends State<VoucherProofPanel> {
  late VoucherRow current;
  List<VoucherProof>? proofs;
  Uint8List? selected;
  MemoryImage? image;
  bool busy = false, needsRefresh = false;
  String? notice;
  int generation = 0;

  @override
  void initState() {super.initState(); current = widget.row; load();}

  void clearImage() {
    image?.evict();
    image = null;
    selected = null;
  }

  Future<void> load() async {
    if (busy) return;
    final token = ++generation;
    setState(() {busy = true; clearImage(); proofs = null; notice = null;});
    try {
      final result = await widget.service.voucherProofs(widget.account, widget.company, current);
      if (mounted && token == generation) setState(() {
        proofs = result;
        if (result.any((p) => p.revision > current.revision)) needsRefresh = true;
      });
    } catch (_) {
      if (mounted && token == generation) setState(() => notice = 'تعذر تحميل إثباتات السند.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  bool get canAttach => !busy && !needsRefresh && proofs != null && proofs!.length < 3 &&
      canAttachVoucherProof(current, widget.company);

  Future<void> choose() async {
    if (!canAttach) return;
    final token = ++generation;
    setState(() {busy = true; clearImage(); notice = null;});
    try {
      final value = await widget.pick();
      if (!mounted || token != generation || value == null) return;
      if (voucherProofMime(value) == null) throw const FormatException('Invalid image');
      setState(() {selected = value; image = MemoryImage(value);});
    } catch (_) {
      if (mounted && token == generation) setState(() => notice = 'اختر صورة JPEG أو PNG لا تتجاوز 2 ميجابايت.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> view(VoucherProof proof) async {
    if (busy || !(proofs?.contains(proof) ?? false)) return;
    final token = ++generation;
    setState(() {busy = true; clearImage(); notice = null;});
    try {
      final bytes = await widget.service.voucherProofContent(widget.account, widget.company, current, proof);
      if (mounted && token == generation) setState(() => image = MemoryImage(bytes));
    } catch (_) {
      if (mounted && token == generation) setState(() => notice = 'تعذر عرض الصورة.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> attach() async {
    final bytes = selected;
    if (!canAttach || bytes == null) return;
    final token = ++generation;
    setState(() {busy = true; notice = null;});
    try {
      final result = await widget.service.addVoucherProof(widget.account, widget.company, current, bytes);
      if (!mounted || token != generation) return;
      setState(() {current = result; busy = false; clearImage();});
      await load();
      if (mounted) setState(() => notice = 'تم تسجيل الإثبات في أودو.');
    } catch (_) {
      if (mounted && token == generation) setState(() {
        clearImage(); needsRefresh = true;
        notice = 'لم يتأكد الإرفاق. ارجع إلى قائمة السندات وحدّث النسخة قبل المحاولة.';
      });
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {generation++; clearImage(); super.dispose();}

  @override
  Widget build(BuildContext context) => Column(children: [
    Row(children: [
      Expanded(child: TextButton(onPressed: busy ? null : widget.close,
        child: const Text('العودة إلى السندات'))),
      IconButton(onPressed: busy ? null : load, icon: const Icon(Icons.refresh), tooltip: 'تحديث الإثباتات'),
    ]),
    if (busy) const LinearProgressIndicator(),
    Expanded(child: ListView(padding: const EdgeInsets.all(8), children: [
      Text('إثباتات السند #${current.id} — النسخة ${current.revision}'),
      const Text('صور خاصة بالطرفين؛ ليست تأكيداً من البنك أو إثباتاً محاسبياً للترحيل.'),
      if (notice != null) Text(notice!),
      if (needsRefresh) const Text('حدّث السند من القائمة قبل إرفاق إثبات آخر.'),
      if (proofs?.isEmpty == true) const Text('لا توجد صور إثبات.'),
      for (final proof in proofs ?? const <VoucherProof>[])
        Card(child: Padding(padding: const EdgeInsets.all(8), child: MatjariTextCard(
          key: ValueKey('proof:${proof.id}'), lines: [
            'إثبات #${proof.id}', 'النسخة المرفقة: ${proof.revision}',
            proof.side == 'customer' ? 'العميل' : 'التاجر', proof.date,
            '${proof.size} بايت',
          ], refreshLabel: 'عرض الصورة #${proof.id}', onRefresh: busy ? null : () => view(proof),
        ))),
      if (canAttach && selected == null)
        OutlinedButton(onPressed: choose, child: const Text('اختيار صورة إثبات')),
      if (image != null) ...[
        Image(image: image!, fit: BoxFit.contain, height: 240,
          errorBuilder: (_, __, ___) => const Text('تعذر معاينة الصورة.')),
        if (selected != null) ...[
          const Text('راجع الصورة قبل إرسالها إلى الطرف الآخر.'),
          FilledButton(onPressed: canAttach ? attach : null, child: const Text('تأكيد إرفاق الإثبات')),
        ],
        TextButton(onPressed: busy ? null : () => setState(clearImage), child: const Text('إغلاق الصورة')),
      ],
    ])),
  ]);
}
