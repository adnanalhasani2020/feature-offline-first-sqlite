import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:material_ui/material_ui.dart';

/// A trusted local projection of native Odoo data. No agent or generic RPC.
/// The official A2UI runtime owns component rendering and event dispatch.
class MatjariQuoteSummary extends StatefulWidget {
  final String number, total, status;
  final VoidCallback? onRefresh;
  const MatjariQuoteSummary({super.key, required this.number,
    required this.total, required this.status, this.onRefresh});

  @override
  State<MatjariQuoteSummary> createState() => _MatjariQuoteSummaryState();
}

class _MatjariQuoteSummaryState extends State<MatjariQuoteSummary> {
  final processor = MessageProcessor<ComponentImplementation>(
    catalogs: [basicCatalog()],
  );
  SurfaceModel<ComponentImplementation>? surface;

  List<Map<String, dynamic>> components() => [
    {'id': 'root', 'component': 'Column',
      'children': ['number', 'status', 'total', if (widget.onRefresh != null) 'refresh']},
    {'id': 'number', 'component': 'Text', 'text': widget.number},
    {'id': 'status', 'component': 'Text', 'text': widget.status},
    {'id': 'total', 'component': 'Text', 'text': widget.total},
    if (widget.onRefresh != null) ...[
      {'id': 'refresh', 'component': 'Button', 'child': 'refresh_label',
        'action': {'event': {'name': 'refresh'}}},
      {'id': 'refresh_label', 'component': 'Text', 'text': 'تحديث العرض'},
    ],
  ];

  void updateComponents() => processor.processMessages([
    {'version': '1.0', 'updateComponents': {
      'surfaceId': 'quote', 'components': components(),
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
        'surfaceId': 'quote', 'catalogId': BasicCatalog.v1_0Id,
      }},
    ]);
    updateComponents();
  }

  @override
  void didUpdateWidget(covariant MatjariQuoteSummary oldWidget) {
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
