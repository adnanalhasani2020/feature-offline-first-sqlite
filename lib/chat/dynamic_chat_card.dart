import 'package:flutter/material.dart';

/// Versioned, bounded JSON component tree. No evaluation, URLs or RPCs.
class DynamicChatCard extends StatelessWidget {
  final Map<String, dynamic> document;
  final Map<String, VoidCallback> actions;
  const DynamicChatCard({super.key, required this.document,
    this.actions = const {}});

  static bool valid(Object? root, int depth, List<int> budget) {
    if (root is! Map || depth > 8 || --budget[0] < 0) return false;
    bool text(Object? value) => value is String && value.length <= 2000;
    switch (root['type']) {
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
        return text(root['label']) && root['action'] is String &&
            RegExp(r'^[a-z_]{1,40}$').hasMatch(root['action'] as String);
      default:
        return false;
    }
  }

  Widget render(BuildContext context, Map node) {
    switch (node['type']) {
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
        return OutlinedButton(onPressed: actions[node['action']],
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
