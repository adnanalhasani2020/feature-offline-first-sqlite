import 'package:flutter/material.dart';

/// Builds an editable message only. No RPC or financial action.
class TradeCard extends StatefulWidget {
  final bool merchant;
  final ValueChanged<String> onInsert;
  final VoidCallback onCancel;
  const TradeCard({super.key, required this.merchant, required this.onInsert,
    required this.onCancel});

  @override
  State<TradeCard> createState() => _TradeCardState();
}

class _TradeCardState extends State<TradeCard> {
  final product = TextEditingController();
  final price = TextEditingController();
  int quantity = 1;
  String unit = 'حبة';
  bool available = true;

  @override
  void dispose() {
    product.dispose();
    price.dispose();
    super.dispose();
  }

  String get draft {
    final name = product.text.trim();
    if (name.isEmpty) return '';
    if (!widget.merchant) return 'هل يتوفر $name؟ الكمية المطلوبة $quantity $unit. كم السعر الإجمالي؟';
    if (!available) return '$name غير متوفر حالياً.';
    final value = price.text.trim();
    return value.isEmpty ? '$name متوفر حالياً.'
        : '$name متوفر حالياً. سعر الوحدة ($unit) $value.';
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      Row(children: [
        Expanded(child: Text(widget.merchant ? 'رد عن صنف' : 'استفسار عن صنف',
            style: Theme.of(context).textTheme.titleMedium)),
        IconButton(onPressed: widget.onCancel, tooltip: 'إلغاء البطاقة',
            icon: const Icon(Icons.close)),
      ]),
      TextField(controller: product, maxLength: 100,
        decoration: const InputDecoration(labelText: 'اسم الصنف', border: OutlineInputBorder()),
        onChanged: (_) => setState(() {})),
      if (widget.merchant)
        Wrap(spacing: 8, children: [
          for (final option in [true, false])
            ChoiceChip(label: Text(option ? 'متوفر' : 'غير متوفر'),
              selected: available == option,
              onSelected: (_) => setState(() => available = option)),
        ])
      else
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(tooltip: 'إنقاص الكمية', icon: const Icon(Icons.remove_circle_outline),
            onPressed: quantity > 1 ? () => setState(() => quantity--) : null),
          Text('$quantity', style: Theme.of(context).textTheme.titleLarge),
          IconButton(tooltip: 'زيادة الكمية', icon: const Icon(Icons.add_circle_outline),
            onPressed: quantity < 999 ? () => setState(() => quantity++) : null),
        ]),
      if (available)
        Wrap(spacing: 6, children: [
          for (final name in ['حبة', 'كيلو', 'نصف كيلو', 'ربع كيلو', 'كيس', 'علبة', 'كرتون', 'دستة', 'لتر'])
            ChoiceChip(label: Text(name), selected: unit == name,
              onSelected: (_) => setState(() => unit = name)),
        ]),
      if (widget.merchant && available)
        TextField(controller: price, maxLength: 40,
          decoration: const InputDecoration(labelText: 'سعر الوحدة مع العملة (اختياري)',
            hintText: 'مثلاً 500 ريال يمني'),
          onChanged: (_) => setState(() {})),
      if (draft.isNotEmpty)
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(draft))),
      FilledButton.icon(icon: const Icon(Icons.edit_outlined),
        onPressed: draft.isEmpty ? null : () => widget.onInsert(draft),
        label: const Text('إضافة إلى المسودة')),
    ],
  );
}
