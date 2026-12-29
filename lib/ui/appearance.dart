import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A device preference, independent of credentials and the selected workspace.
class AppearanceHost extends StatefulWidget {
  const AppearanceHost({super.key, required this.builder});
  final Widget Function(ThemeMode mode) builder;

  @override
  State<AppearanceHost> createState() => _AppearanceHostState();
}

class _AppearanceHostState extends State<AppearanceHost> {
  static const _key = 'matjari.appearance.v1';
  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));
  ThemeMode _mode = ThemeMode.system;
  int _revision = 0;
  Future<void> _pending = Future.value();

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final name = await _storage.read(key: _key);
      if (!mounted || _revision != 0) return;
      final saved = ThemeMode.values.firstWhere((m) => m.name == name,
        orElse: () => ThemeMode.system);
      if (saved != _mode) setState(() => _mode = saved);
    } catch (_) {
      // The device theme remains usable if storage is temporarily locked.
    }
  }

  Future<bool> _select(ThemeMode next) async {
    final revision = ++_revision;
    setState(() => _mode = next);
    var saved = true;
    _pending = _pending.then((_) async {
      try {
        await _storage.write(key: _key, value: next.name);
      } catch (_) {
        saved = false;
      }
    });
    await _pending;
    return saved || revision != _revision;
  }

  @override
  Widget build(BuildContext context) => _Appearance(
    mode: _mode, select: _select, child: widget.builder(_mode),
  );
}

class _Appearance extends InheritedWidget {
  const _Appearance({required this.mode, required this.select, required super.child});
  final ThemeMode mode;
  final Future<bool> Function(ThemeMode) select;

  @override
  bool updateShouldNotify(_Appearance oldWidget) => oldWidget.mode != mode;
}

const _labels = {
  ThemeMode.system: 'حسب الجهاز',
  ThemeMode.light: 'فاتح',
  ThemeMode.dark: 'داكن',
};

const _icons = {
  ThemeMode.system: Icons.brightness_auto_outlined,
  ThemeMode.light: Icons.light_mode_outlined,
  ThemeMode.dark: Icons.dark_mode_outlined,
};

class AppearanceSetting extends StatelessWidget {
  const AppearanceSetting({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final current = context.dependOnInheritedWidgetOfExactType<_Appearance>();
    if (current == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    Future<void> choose() async {
      final value = await showModalBottomSheet<ThemeMode>(
        context: context, useSafeArea: true, isScrollControlled: true,
        showDragHandle: true,
        builder: (sheet) => SafeArea(top: false, child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('مظهر التطبيق', style: Theme.of(sheet).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            Text('يُحفظ اختيارك على هذا الجهاز.', style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 14),
            for (final mode in ThemeMode.values)
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Material(
                color: mode == current.mode ? scheme.primaryContainer : scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(18), clipBehavior: Clip.antiAlias,
                child: ListTile(
                  selected: mode == current.mode,
                  selectedColor: scheme.onPrimaryContainer,
                  leading: Icon(_icons[mode]),
                  title: Text(_labels[mode]!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: mode == ThemeMode.system ? const Text('يتبع إعدادات الهاتف تلقائيًا') : null,
                  trailing: mode == current.mode ? const Icon(Icons.check_circle_rounded) : null,
                  onTap: () => Navigator.pop(sheet, mode),
                ),
              )),
          ]),
        )),
      );
      if (value == null || !context.mounted) return;
      final ok = await current.select(value);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تغيّر المظهر مؤقتًا. تعذّر حفظه على الجهاز.')));
      }
    }
    if (compact) {
      return IconButton(tooltip: 'مظهر التطبيق', color: Colors.white,
        onPressed: choose, icon: Icon(_icons[current.mode]));
    }
    return Card(child: ListTile(
      leading: Icon(_icons[current.mode], color: scheme.primary),
      title: const Text('مظهر التطبيق'), subtitle: Text(_labels[current.mode]!),
      trailing: const Icon(Icons.chevron_left), onTap: choose,
    ));
  }
}
