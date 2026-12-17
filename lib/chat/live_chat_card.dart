import 'dart:convert';
import 'package:flutter/material.dart';
import 'dynamic_chat_card.dart';

/// Trusted host supplies the loader and action handlers. The document cannot
/// specify a URL, RPC method, or executable code.
class LiveChatCard extends StatefulWidget {
  final Future<Map<String, dynamic>> Function() load;
  final Map<String, Future<void> Function(Map<String, String>)> actions;
  const LiveChatCard({super.key, required this.load, this.actions = const {}});
  @override
  State<LiveChatCard> createState() => _LiveChatCardState();
}

class _LiveChatCardState extends State<LiveChatCard> with WidgetsBindingObserver {
  Map<String, dynamic>? document;
  Map<String, String> values = {};
  bool busy = false, active = true;
  String? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    active = state == AppLifecycleState.resumed;
    if (!active) {
      generation++;
      setState(() {document = null; values = {}; busy = false; error = null;});
    } else {
      refresh();
    }
  }

  Future<void> refresh() async {
    if (!active || busy) return;
    final token = ++generation;
    setState(() {busy = true; error = null; document = null; values = {};});
    try {
      final incoming = await widget.load();
      if (!mounted || !active || token != generation) return;
      final encoded = jsonEncode(incoming);
      if (encoded.length > 200000 || incoming['version'] != 1 ||
          !DynamicChatCard.valid(incoming['root'], 0, [100])) {
        throw const FormatException();
      }
      final snapshot = jsonDecode(encoded) as Map<String, dynamic>;
      setState(() => document = snapshot);
    } catch (_) {
      if (mounted && active && token == generation) {
        setState(() => error = 'تعذر تحديث البطاقة.');
      }
    } finally {
      if (mounted && active && token == generation) setState(() => busy = false);
    }
  }

  Future<void> dispatch(String name) async {
    final handler = widget.actions[name];
    if (!active || busy || document == null || handler == null) return;
    final token = ++generation;
    final snapshot = Map<String, String>.unmodifiable(values);
    setState(() {busy = true; error = null;});
    try {
      await handler(snapshot);
    } catch (_) {
      if (mounted && active && token == generation) {
        setState(() {
          busy = false; document = null; values = {};
          error = 'لم يتأكد الإجراء. حدّث البطاقة قبل إعادة المحاولة.';
        });
      }
      return;
    }
    if (mounted && active && token == generation) {
      setState(() => busy = false);
      await refresh();
    }
  }

  @override
  void dispose() {
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(alignment: AlignmentDirectional.centerEnd, child: IconButton(
        tooltip: 'تحديث البطاقة', onPressed: busy || !active ? null : refresh,
        icon: const Icon(Icons.refresh))),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      if (document != null) DynamicChatCard(
        document: document!, values: values,
        onChanged: busy || !active ? null : (field, value) {
          setState(() => values = {...values, field: value});
        },
        actions: busy || !active ? const {} : {
          for (final name in widget.actions.keys) name: () => dispatch(name),
        },
      ),
    ],
  );
}
