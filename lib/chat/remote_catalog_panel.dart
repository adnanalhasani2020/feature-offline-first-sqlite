import 'package:flutter/material.dart';
import 'dynamic_chat_card.dart';
import 'odoo_discuss.dart';

/// Read-only account-scoped catalog. Prices and availability are not inferred.
class RemoteCatalogPanel extends StatefulWidget {
  final RemoteCatalogService service;
  final int account;
  final VoidCallback close;
  const RemoteCatalogPanel({super.key, required this.service,
    required this.account, required this.close});
  @override
  State<RemoteCatalogPanel> createState() => _RemoteCatalogPanelState();
}

class _RemoteCatalogPanelState extends State<RemoteCatalogPanel> {
  final query = TextEditingController();
  RemoteCatalogPage? page;
  String term = '';
  bool busy = false;
  String? error;
  int generation = 0;

  Future<void> search({int after = 0}) async {
    if (busy) return;
    final token = ++generation;
    if (after == 0) term = query.text.trim();
    setState(() {busy = true; error = null; page = null;});
    try {
      final result = await widget.service.remoteCatalog(widget.account, term, after: after);
      if (mounted && token == generation) setState(() => page = result);
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'تعذر قراءة كتالوج التاجر.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    generation++;
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Row(children: [
      Expanded(child: TextButton.icon(onPressed: widget.close,
        icon: const Icon(Icons.chat_outlined), label: const Text('العودة للمحادثة'))),
    ]),
    Padding(padding: const EdgeInsets.all(8), child: Row(children: [
      Expanded(child: TextField(controller: query, maxLength: 100, enabled: !busy,
        onSubmitted: (_) => search(),
        decoration: const InputDecoration(labelText: 'اسم الصنف', counterText: ''))),
      IconButton(onPressed: busy ? null : () => search(), tooltip: 'بحث في أصناف التاجر',
        icon: const Icon(Icons.search)),
    ])),
    const Padding(padding: EdgeInsets.all(8), child: Text(
      'الأصناف المنشورة للبيع. السعر النهائي في عرض أودو؛ الظهور لا يضمن توفر المخزون.')),
    if (busy) const LinearProgressIndicator(),
    if (error != null) Text(error!),
    Expanded(child: ListView(children: [
      if (page?.products.isEmpty == true) const Text('لا توجد أصناف مطابقة.'),
      if (page != null)
        for (var start = 0; start < page!.products.length; start += 25)
          DynamicChatCard(document: {'version': 1, 'root': {
            'type': 'table', 'headers': ['الصنف', 'الوحدة'],
            'rows': [for (final p in page!.products.skip(start).take(25)) [p.name, p.unit]],
          }}),
      if (page?.next != null && !busy)
        TextButton(onPressed: () => search(after: page!.next!), child: const Text('الصفحة التالية')),
    ])),
  ]);
}
