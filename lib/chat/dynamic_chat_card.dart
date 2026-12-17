import 'package:flutter/material.dart';

/// Versioned, bounded JSON component tree. No evaluation, URLs or RPCs.
class DynamicChatCard extends StatelessWidget {
  final Map<String, dynamic> document;
  final Map<String, VoidCallback> actions;
  final Map<String, String> values;
  final void Function(String, String)? onChanged;
  const DynamicChatCard({super.key, required this.document,
    this.actions = const {}, this.values = const {}, this.onChanged});

  static bool valid(Object? root, int depth, List<int> budget) {
    if (root is! Map || depth > 8 || --budget[0] < 0) return false;
    bool text(Object? value) => value is String && value.length <= 2000;
    bool field(Object? value) => value is String &&
        RegExp(r'^[a-z][a-z0-9_]{0,39}$').hasMatch(value);
    bool cells(Object? value, int size) => value is List &&
        value.length == size && value.every(text);
    switch (root['type']) {
      case 'when':
        return field(root['field']) && text(root['equals']) &&
            valid(root['child'], depth + 1, budget);
      case 'product_metric':
        return field(root['left']) && field(root['right']) && text(root['label']);

      case 'bound_text':
        return field(root['field']) && text(root['label']);
      case 'bar_chart':
        final points = root['points'];
        return points is List && points.isNotEmpty && points.length <= 20 &&
            points.every((point) => point is Map && text(point['label']) &&
                point['value'] is num && (point['value'] as num).isFinite &&
                (point['value'] as num) >= 0);

      case 'input':
        return field(root['field']) && text(root['label']);
      case 'select':
        final options = root['options'];
        return field(root['field']) && text(root['label']) &&
            options is List && options.isNotEmpty && options.length <= 30 &&
            options.every((option) => option is String && option.isNotEmpty &&
                option.length <= 100) && options.toSet().length == options.length;
      case 'table':
        final headers = root['headers'], rows = root['rows'];
        return headers is List && headers.isNotEmpty && headers.length <= 6 &&
            headers.every(text) && rows is List && rows.length <= 30 &&
            rows.every((row) => cells(row, headers.length));
      case 'column':
        final children = root['children'];
        return children is List && children.length <= 20 &&
            children.every((child) => valid(child, depth + 1, budget));
      case 'text':
        return text(root['text']);
      case 'metric':
        return text(root['label']) && text(root['value']);
      case 'progress':
        final value = root['value'];
        return text(root['label']) && value is num && value.isFinite &&
            value >= 0 && value <= 1;
      case 'button':
        final required = root['requires'];
        if (required != null && !(required is List && required.length <= 20 &&
            required.every(field))) return false;
        return text(root['label']) && root['action'] is String &&
            RegExp(r'^[a-z_]{1,40}$').hasMatch(root['action'] as String);
      default:
        return false;
    }
  }

  Widget render(BuildContext context, Map node) {
    switch (node['type']) {
      case 'when':
        return values[node['field']] == node['equals']
            ? render(context, node['child'] as Map) : const SizedBox.shrink();
      case 'product_metric':
        final left = double.tryParse(values[node['left']] ?? '');
        final right = double.tryParse(values[node['right']] ?? '');
        final result = left == null || right == null ? null : left * right;
        return Text('${node['label']}: ${result != null && result.isFinite ? result.toStringAsFixed(2) : "—"}');

      case 'bound_text':
        return Text('${node['label']}: ${values[node['field']] ?? ''}');
      case 'bar_chart':
        final points = (node['points'] as List).cast<Map>();
        final max = points.fold<double>(0, (highest, point) {
          final value = (point['value'] as num).toDouble();
          return value > highest ? value : highest;
        });
        return Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final point in points) ...[
              Text('${point['label']}: ${point['value']}'),
              LinearProgressIndicator(value: max == 0 ? 0 :
                (point['value'] as num).toDouble() / max),
              const SizedBox(height: 8),
            ],
          ]);

      case 'input':
        final field = node['field'] as String;
        return TextFormField(key: ValueKey('input:$field'),
          initialValue: values[field] ?? '', maxLength: 200,
          enabled: onChanged != null,
          decoration: InputDecoration(labelText: node['label'] as String),
          onChanged: onChanged == null ? null : (value) => onChanged!(field, value));
      case 'select':
        final field = node['field'] as String;
        final options = (node['options'] as List).cast<String>();
        return InputDecorator(
          decoration: InputDecoration(labelText: node['label'] as String),
          child: DropdownButton<String>(isExpanded: true,
            value: options.contains(values[field]) ? values[field] : null,
            items: [for (final option in options)
              DropdownMenuItem(value: option, child: Text(option, overflow: TextOverflow.ellipsis))],
            onChanged: onChanged == null ? null : (value) {
              if (value != null) onChanged!(field, value);
            }));
      case 'table':
        return SingleChildScrollView(scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [for (final header in node['headers'] as List)
              DataColumn(label: Text(header as String))],
            rows: [for (final row in node['rows'] as List)
              DataRow(cells: [for (final cell in row as List)
                DataCell(Text(cell as String))])],
          ));
      case 'column':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min, children: [
            for (final child in node['children'] as List)
              Padding(padding: const EdgeInsets.symmetric(vertical: 4),
                child: render(context, child as Map)),
          ]);
      case 'text':
        return Text(node['text'] as String);
      case 'metric':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(node['label'] as String),
          Text(node['value'] as String,
            style: Theme.of(context).textTheme.headlineSmall),
        ]);
      case 'progress':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(node['label'] as String),
          LinearProgressIndicator(value: (node['value'] as num).toDouble()),
        ]);
      case 'button':
        final required = (node['requires'] as List?) ?? const [];
        final ready = required.every((field) => (values[field] ?? '').trim().isNotEmpty);
        return OutlinedButton(onPressed: ready ? actions[node['action']] : null,
          child: Text(node['label'] as String));
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final root = document['root'];
    if (document['version'] != 1 || !valid(root, 0, [100])) {
      return const Card(child: Padding(padding: EdgeInsets.all(12),
        child: Text('محتوى تفاعلي غير مدعوم.')));
    }
    return Card(child: Padding(padding: const EdgeInsets.all(12),
      child: render(context, root as Map)));
  }
}
