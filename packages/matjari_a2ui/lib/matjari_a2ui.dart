import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:material_ui/material_ui.dart';

/// Local, typed projection of trusted Odoo values. No raw remote UI payloads
/// or arbitrary action names, and no direct RPC.
class MatjariTextCard extends StatefulWidget {
  final List<String> lines;
  final VoidCallback? onRefresh;
  final String refreshLabel;
  const MatjariTextCard({super.key, required this.lines, this.onRefresh,
    this.refreshLabel = 'تحديث العرض'});

  @override
  State<MatjariTextCard> createState() => _MatjariTextCardState();
}

class _MatjariTextCardState extends State<MatjariTextCard> {
  final processor = MessageProcessor<ComponentImplementation>(
    catalogs: [basicCatalog()],
  );
  SurfaceModel<ComponentImplementation>? surface;

  List<Map<String, dynamic>> components() => [
    {'id': 'root', 'component': 'Column',
      'children': [
        for (var i = 0; i < widget.lines.length; i++) 'line_$i',
        if (widget.onRefresh != null) 'refresh',
      ]},
    for (var i = 0; i < widget.lines.length; i++)
      {'id': 'line_$i', 'component': 'Text', 'text': widget.lines[i]},
    if (widget.onRefresh != null) ...[
      {'id': 'refresh', 'component': 'Button', 'child': 'refresh_label',
        'action': {'event': {'name': 'refresh'}}},
      {'id': 'refresh_label', 'component': 'Text', 'text': widget.refreshLabel},
    ],
  ];

  void updateComponents() => processor.processMessages([
    {'version': '1.0', 'updateComponents': {
      'surfaceId': 'summary', 'components': components(),
    }},
  ]);

  @override
  void initState() {
    super.initState();
    processor.model.onSurfaceCreated.subscribe((created) {
      if (mounted) setState(() => surface = created);
    });
    processor.model.onAction.subscribe((action) {
      if (mounted && action.name == 'refresh') widget.onRefresh?.call();
    });
    processor.processMessages([
      {'version': '1.0', 'createSurface': {
        'surfaceId': 'summary', 'catalogId': BasicCatalog.v1_0Id,
      }},
    ]);
    updateComponents();
  }

  @override
  void didUpdateWidget(covariant MatjariTextCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    updateComponents();
  }

  @override
  void dispose() {
    processor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
    surface == null ? const SizedBox.shrink() : A2uiSurface(surface: surface!);
}

class MatjariQuoteSummary extends StatelessWidget {
  final String number, total, status;
  final VoidCallback? onRefresh;
  const MatjariQuoteSummary({super.key, required this.number,
    required this.total, required this.status, this.onRefresh});

  @override
  Widget build(BuildContext context) => MatjariTextCard(
    lines: [number, status, total], onRefresh: onRefresh,
  );
}

class MatjariBalanceSummary extends StatelessWidget {
  final String merchant, label, amount, date, account;
  const MatjariBalanceSummary({super.key, required this.merchant,
    required this.label, required this.amount, required this.date,
    required this.account});

  @override
  Widget build(BuildContext context) => MatjariTextCard(lines: [
    merchant, label, amount, 'تاريخ الرصيد: $date', 'رقم الحساب: $account',
    'رصيد محاسبي من أودو؛ ليس حد ائتمان أو إذناً بالشراء.',
  ]);
}
