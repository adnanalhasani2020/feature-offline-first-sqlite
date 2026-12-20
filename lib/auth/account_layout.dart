import 'package:flutter/material.dart';

/// The form scrolls as a unit, including when the keyboard consumes most of
/// a short display. All artwork is made of local Flutter primitives.
class AccountLayout extends StatelessWidget {
  final String title, detail;
  final List<Widget> children;
  final bool back;
  final double? progress;
  const AccountLayout({super.key, required this.title, required this.detail,
    required this.children, this.back = false, this.progress});

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 370;
    final inset = compact ? 14.0 : 22.0;
    return Scaffold(
      backgroundColor: const Color(0xfff0f5f3),
      body: SafeArea(child: Center(child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 18, vertical: 16),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 474),
          child: DecoratedBox(decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [BoxShadow(color: Color(0x100f4543), blurRadius: 28, offset: Offset(0, 10))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                child: DecoratedBox(decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
                    colors: [Color(0xff0d383c), Color(0xff07675d)])),
                  child: Stack(children: [
                    const Positioned(left: -46, top: -55, child: _Ring(180)),
                    const Positioned(left: -21, top: -30, child: _Ring(130)),
                    Padding(padding: EdgeInsets.all(inset), child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Container(padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(color: const Color(0xffd0f6df),
                              borderRadius: BorderRadius.circular(14)),
                            child: const Icon(Icons.storefront_rounded, color: Color(0xff124a43), size: 26)),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('متجري', style: TextStyle(color: Colors.white,
                            fontSize: 21, fontWeight: FontWeight.w800))),
                          if (back) const BackButton(color: Colors.white),
                        ]),
                        const SizedBox(height: 16),
                        Text(title, style: const TextStyle(color: Colors.white, fontSize: 24,
                          height: 1.35, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 5),
                        Text(detail, style: const TextStyle(color: Color(0xffdcf3ec), height: 1.6)),
                        if (progress != null) ...[
                          const SizedBox(height: 16),
                          LinearProgressIndicator(value: progress, color: const Color(0xffffcc7b),
                            backgroundColor: Colors.white24, borderRadius: BorderRadius.circular(4)),
                        ],
                      ])),
                  ]))),
              Padding(padding: EdgeInsets.all(inset), child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
            ])),
        ),
      ))),
    );
  }
}

class _Ring extends StatelessWidget {
  final double size;
  const _Ring(this.size);
  @override
  Widget build(BuildContext context) => IgnorePointer(child: Container(width: size, height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white10, width: 15))));
}

class AccountNotice extends StatelessWidget {
  final String text;
  final bool error;
  const AccountNotice(this.text, {super.key, this.error = true});
  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, child: Container(
    margin: const EdgeInsets.only(bottom: 14), padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: error ? const Color(0xffffeee8) : const Color(0xffe3f5ee),
      borderRadius: BorderRadius.circular(14)),
    child: Text(text, style: TextStyle(color: error ? const Color(0xff862e1b) : const Color(0xff105849)))));
}

class SecretField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool enabled, creating;
  final VoidCallback? submit;
  const SecretField(this.controller, {super.key, this.label = 'كلمة المرور',
    this.enabled = true, this.creating = false, this.submit});
  @override
  State<SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends State<SecretField> {
  bool visible = false;
  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller, enabled: widget.enabled, obscureText: !visible,
    autocorrect: false, enableSuggestions: false,
    textInputAction: widget.submit == null ? TextInputAction.next : TextInputAction.done,
    autofillHints: [widget.creating ? AutofillHints.newPassword : AutofillHints.password],
    decoration: InputDecoration(labelText: widget.label, prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(tooltip: visible ? 'إخفاء' : 'إظهار',
        onPressed: () => setState(() => visible = !visible),
        icon: Icon(visible ? Icons.visibility_off_outlined : Icons.visibility_outlined))),
    onSubmitted: widget.submit == null ? null : (_) => widget.submit!(),
  );
}
