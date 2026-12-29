import 'package:flutter/material.dart';

import 'screen_parts.dart';

class StoreTool {
  const StoreTool(this.title, this.detail, this.icon, this.open);
  final String title;
  final String detail;
  final IconData icon;
  final VoidCallback open;
}

class ToolSection {
  const ToolSection(this.title, this.tools, {this.notice});
  final String title;
  final List<StoreTool> tools;
  final String? notice;
}

/// Filters the actions already granted to this user, entirely on the device.
class ToolDirectory extends StatefulWidget {
  const ToolDirectory({super.key, required this.sections});
  final List<ToolSection> sections;

  @override
  State<ToolDirectory> createState() => _ToolDirectoryState();
}

class _ToolDirectoryState extends State<ToolDirectory> {
  final _search = TextEditingController();
  String? _section;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ToolDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.sections.any((s) => s.title == _section && s.tools.isNotEmpty)) {
      _section = null;
    }
  }

  static String _normalize(String input) => input.toLowerCase()
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll(RegExp('[ـًٌٍَُِّْٰ]'), '')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه');

  void _clear() {
    FocusScope.of(context).unfocus();
    setState(() {
      _search.clear();
      _section = null;
    });
  }

  Widget _filter(String? section) => ChoiceChip(
    label: Text(section ?? 'الكل'),
    selected: _section == section,
    showCheckmark: false,
    onSelected: (selected) {
      FocusScope.of(context).unfocus();
      setState(() => _section = selected ? section : null);
    },
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final terms = _normalize(_search.text).trim().split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty).toList();
    final groups = <Widget>[];
    for (final section in widget.sections) {
      if (_section != null && _section != section.title) continue;
      final matches = section.tools.where((tool) {
        final text = _normalize([section.title, tool.title, tool.detail].join(' '));
        return terms.every((term) => text.contains(term));
      }).toList();
      final notice = terms.isEmpty ? section.notice : null;
      if (matches.isEmpty && notice == null) continue;
      groups.add(ScreenSection(section.title));
      if (matches.isNotEmpty) {
        groups.add(Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (final tool in matches) ...[
              if (tool != matches.first) const Divider(height: 1, indent: 12, endIndent: 12),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                leading: CircleAvatar(radius: 19, backgroundColor: colors.primaryContainer,
                  child: Icon(tool.icon, color: colors.onPrimaryContainer, size: 21)),
                title: Text(tool.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(tool.detail),
                trailing: const Icon(Icons.chevron_left, size: 20),
                onTap: () {
                  FocusScope.of(context).unfocus();
                  tool.open();
                },
              ),
            ],
          ]),
        ));
      }
      if (notice != null) groups.add(ScreenNotice(notice));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      TextField(
        controller: _search, textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'ابحث في الأدوات', prefixIcon: const Icon(Icons.search),
          suffixIcon: _search.text.isEmpty ? null : IconButton(
            tooltip: 'مسح البحث', icon: const Icon(Icons.close),
            onPressed: () => setState(_search.clear),
          ),
        ),
      ),
      const SizedBox(height: 6),
      SingleChildScrollView(scrollDirection: Axis.horizontal,
        child: Row(children: [
          _filter(null),
          for (final section in widget.sections)
            if (section.tools.isNotEmpty)
              Padding(padding: const EdgeInsetsDirectional.only(start: 6),
                child: _filter(section.title)),
        ]),
      ),
      if (groups.isEmpty)
        ScreenEmpty('لا توجد أداة تطابق البحث في هذا القسم.',
          icon: Icons.search_off, actionLabel: 'عرض كل الأدوات', onAction: _clear)
      else ...groups,
    ]);
  }
}
