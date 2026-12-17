import 'dart:math';
import 'package:flutter/material.dart';
import 'dynamic_chat_card.dart';
import 'odoo_discuss.dart';

/// Account-scoped catalog and optional native quotation request.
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
  final cart = <int, AssistantProduct>{};
  final quantities = <int, int>{};
  String? requestKey, receipt;
  bool reviewing = false;
  bool get locked => busy || requestKey != null;
  bool get canOrder => widget.service is RemoteOrderService;

  void change(AssistantProduct product, int delta) {
    if (locked || reviewing) return;
    final quantity = (quantities[product.id] ?? 0) + delta;
    if (quantity > 100000 || (quantity > 0 && !cart.containsKey(product.id) && cart.length >= 50)) return;
    setState(() {
      receipt = null;
      if (quantity <= 0) {
        cart.remove(product.id);
        quantities.remove(product.id);
      } else {
        cart[product.id] = product;
        quantities[product.id] = quantity;
      }
    });
  }

  Future<void> submit() async {
    if (busy || !reviewing || quantities.isEmpty || !canOrder) return;
    final random = Random.secure();
    requestKey ??= List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final token = ++generation;
    setState(() {busy = true; error = null; receipt = null;});
    try {
      final number = await (widget.service as RemoteOrderService).submitRemoteOrder(
        widget.account, requestKey!, Map<int, int>.unmodifiable(quantities));
      if (mounted && token == generation) setState(() {
        receipt = number; requestKey = null; reviewing = false;
        cart.clear(); quantities.clear();
      });
    } catch (_) {
      if (mounted && token == generation) setState(() =>
        error = 'لم يتأكد الطلب. أعد المحاولة بنفس الطلب، أو راجع عروض الأسعار قبل إنشاء طلب آخر.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> search({int after = 0}) async {
    if (locked || reviewing) return;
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
      Expanded(child: TextButton.icon(onPressed: locked ? null : widget.close,
        icon: const Icon(Icons.chat_outlined), label: const Text('العودة للمحادثة'))),
    ]),
    Padding(padding: const EdgeInsets.all(8), child: Row(children: [
      Expanded(child: TextField(controller: query, maxLength: 100, enabled: !locked && !reviewing,
        onSubmitted: (_) => search(),
        decoration: const InputDecoration(labelText: 'اسم الصنف', counterText: ''))),
      IconButton(onPressed: locked || reviewing ? null : () => search(), tooltip: 'بحث في أصناف التاجر',
        icon: const Icon(Icons.search)),
    ])),
    const Padding(padding: EdgeInsets.all(8), child: Text(
      'الأصناف المنشورة للبيع. السعر النهائي في عرض أودو؛ الظهور لا يضمن توفر المخزون.')),
    if (busy) const LinearProgressIndicator(),
    if (error != null) Text(error!),
    Expanded(child: ListView(children: [
      if (receipt != null) Text('تم تسجيل طلب عرض السعر: $receipt'),
      if (canOrder && !reviewing && page != null)
        for (final product in page!.products)
          ListTile(title: Text(product.name), subtitle: Text(product.unit),
            trailing: IconButton(tooltip: 'إضافة ${product.name}',
              onPressed: locked ? null : () => change(product, 1),
              icon: const Icon(Icons.add_shopping_cart))),
      if (canOrder && cart.isNotEmpty) ...[
        const Text('الأصناف المختارة'),
        for (final product in cart.values)
          ListTile(title: Text(product.name),
            subtitle: Text('${quantities[product.id]} ${product.unit}'),
            trailing: Wrap(children: [
              IconButton(tooltip: 'إنقاص ${product.name}', icon: const Icon(Icons.remove),
                onPressed: locked || reviewing ? null : () => change(product, -1)),
              IconButton(tooltip: 'زيادة ${product.name}', icon: const Icon(Icons.add),
                onPressed: locked || reviewing ? null : () => change(product, 1)),
            ])),
        if (!reviewing)
          FilledButton(onPressed: locked ? null : () => setState(() => reviewing = true),
            child: const Text('مراجعة طلب عرض السعر'))
        else ...[
          const Text('طلب عرض سعر للشراء الآجل والاستلام من المتجر. يحدد أودو السعر والصلاحية. لا يتم تأكيد البيع أو تحصيل مبلغ.'),
          FilledButton(onPressed: busy ? null : submit,
            child: Text(requestKey == null ? 'إرسال طلب عرض السعر' : 'إعادة إرسال الطلب نفسه')),
          if (requestKey == null)
            TextButton(onPressed: busy ? null : () => setState(() => reviewing = false),
              child: const Text('تعديل الأصناف')),
          if (requestKey != null && !busy)
            TextButton(onPressed: widget.close, child: const Text('العودة لمراجعة عروض الأسعار قبل أي طلب جديد')),
        ],
      ],
      if (page?.products.isEmpty == true) const Text('لا توجد أصناف مطابقة.'),
      if (page != null && !reviewing)
        for (var start = 0; start < page!.products.length; start += 25)
          DynamicChatCard(document: {'version': 1, 'root': {
            'type': 'table', 'headers': ['الصنف', 'الوحدة'],
            'rows': [for (final p in page!.products.skip(start).take(25)) [p.name, p.unit]],
          }}),
      if (page?.next != null && !locked && !reviewing)
        TextButton(onPressed: () => search(after: page!.next!), child: const Text('الصفحة التالية')),
    ])),
  ]);
}
