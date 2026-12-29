import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';

const workInk = Color(0xff103e42);
const workMint = Color(0xffd9f5ea);

class WorkBadge extends StatelessWidget {
  final String text;
  final Color ink, background;
  const WorkBadge(this.text, {super.key, this.ink = workInk, this.background = workMint});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(10)),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text(text, style: TextStyle(color: ink, fontSize: 13, fontWeight: FontWeight.w700))),
  );
}

class WorkLine extends StatelessWidget {
  final IconData icon;
  final String text;
  const WorkLine(this.icon, this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
    ]),
  );
}

class WorkNotice extends StatelessWidget {
  final String text;
  final VoidCallback? retry;
  const WorkNotice(this.text, {super.key, this.retry});

  @override
  Widget build(BuildContext context) => retry == null
    ? ScreenEmpty(text)
    : ScreenNotice(text,error:true,actionLabel:'حاول مجددًا',onAction:retry);
}

class WorkSummary extends StatelessWidget {
  final String title, count;
  final IconData icon;
  const WorkSummary(this.title, this.count, this.icon, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [workInk, Color(0xff146958)])),
    child: Row(children: [
      Icon(icon, color: workMint, size: 28),
      const SizedBox(width: 12),
      Expanded(child: Text(title, style: const TextStyle(
        fontWeight: FontWeight.bold, color: Colors.white, fontSize: 17))),
      WorkBadge(count),
    ]),
  );
}
