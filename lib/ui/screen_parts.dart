import 'package:flutter/material.dart';

/// Common visual states for operational pages. It never grants access or invents data.
class ScreenNotice extends StatelessWidget {
  final String message;
  final bool error;
  final String? actionLabel;
  final VoidCallback? onAction;
  const ScreenNotice(this.message, {super.key, this.error = false, this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = error ? colors.errorContainer : colors.secondaryContainer;
    final foreground = error ? colors.onErrorContainer : colors.onSecondaryContainer;
    return Semantics(liveRegion: true, child: Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(error ? Icons.error_outline : Icons.info_outline, color: foreground, size: 20),
          const SizedBox(width: 9),
          Expanded(child: Text(message, style: TextStyle(color: foreground, height: 1.4))),
        ]),
        if (actionLabel != null && onAction != null)
          Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
            onPressed: onAction, child: Text(actionLabel!))),
      ]),
    ));
  }
}

class ScreenEmpty extends StatelessWidget {
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  const ScreenEmpty(this.message, {super.key, this.icon = Icons.inbox_outlined,
    this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(margin: const EdgeInsets.symmetric(vertical: 6), child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircleAvatar(radius: 23, backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(icon, color: theme.colorScheme.onPrimaryContainer, size: 25)),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.4)),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 6),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ]),
    ));
  }
}

class ScreenSection extends StatelessWidget {
  final String title;
  final String? detail;
  const ScreenSection(this.title, {super.key, this.detail});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 7),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      if (detail != null) Text(detail!, style: Theme.of(context).textTheme.bodySmall),
    ]),
  );
}

Color screenTone(BuildContext context, Color color) {
  if (Theme.of(context).brightness == Brightness.light || color.computeLuminance() >= .42) {
    return color;
  }
  return Color.lerp(color, Colors.white, .62)!;
}

class ScreenPill extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;
  const ScreenPill(this.label, {super.key, this.color, this.icon});
  @override
  Widget build(BuildContext context) {
    final tone = color == null ? Theme.of(context).colorScheme.primary : screenTone(context, color!);
    return DecoratedBox(
      decoration: BoxDecoration(color: tone.withAlpha(26),
        borderRadius: BorderRadius.circular(20)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, color: tone, size: 14), const SizedBox(width: 4)],
          ConstrainedBox(constraints:const BoxConstraints(maxWidth:145),child:Text(label, style: TextStyle(color: tone,
            fontSize: 12, fontWeight: FontWeight.w700), maxLines:1,overflow: TextOverflow.ellipsis)),
        ])),
    );
  }
}

/// Records only successfully loaded page cursors.
class PageTrail {
  final List<int> _previous = [];
  int current = 0;
  int get number => _previous.length + 1;
  int? get previous => _previous.isEmpty ? null : _previous.last;

  void loaded(int cursor, {bool back = false}) {
    if (back) {
      if (_previous.isNotEmpty && cursor == _previous.last) {
        _previous.removeLast();
        current = cursor;
      }
    } else if (cursor == 0) {
      _previous.clear();
      current = 0;
    } else if (cursor != current) {
      _previous.add(current);
      current = cursor;
    }
  }
}

class PageControls extends StatelessWidget {
  final int number;
  final VoidCallback? previous, next;
  const PageControls({super.key, required this.number, this.previous, this.next});
  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
    TextButton.icon(onPressed: previous, icon: const Icon(Icons.chevron_right),
      label: const Text('السابق')),
    Text('صفحة $number', style: Theme.of(context).textTheme.labelMedium),
    TextButton.icon(onPressed: next, icon: const Icon(Icons.chevron_left),
      label: const Text('التالي')),
  ]);
}
