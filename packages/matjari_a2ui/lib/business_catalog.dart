import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:json_schema_builder/json_schema_builder.dart';
import 'package:material_ui/material_ui.dart';
import 'business_table.dart';
export 'business_table.dart';

/// Stable, local catalog identifier; not a network endpoint.
const matjariBusinessCatalogId = 'https://matjari.example/catalog/business/v1';

/// Reusable chart built on the upstream FL Chart package. Numeric values
/// remain visible as text; normalized heights avoid overflow for large values.
class MatjariBarChart extends StatelessWidget {
  final List<Map> points;
  const MatjariBarChart({super.key, required this.points});

  static bool valid(Object? raw) => raw is List &&
      raw.isNotEmpty && raw.length <= 20 &&
      raw.every((p) => p is Map && p['label'] is String &&
          (p['label'] as String).length <= 200 &&
          p['value'] is num && (p['value'] as num).isFinite &&
          (p['value'] as num) >= 0);

  @override
  Widget build(BuildContext context) {
    if (!valid(points)) return const Text('بيانات المخطط غير صالحة.');
    final max = points.fold<double>(0, (highest, point) {
      final value = (point['value'] as num).toDouble();
      return value > highest ? value : highest;
    });
    final color = Theme.of(context).colorScheme.primary;
    return Column(mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('المقارنة النسبية'),
        SizedBox(height: 150, child: BarChart(BarChartData(
          minY: 0, maxY: 1,
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(sideTitles: SideTitles(
              showTitles: true, reservedSize: 24, interval: 1,
              getTitlesWidget: (value, meta) => Text('${value.toInt() + 1}',
                style: const TextStyle(fontSize: 10)),
            )),
          ),
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(show: false),
          barTouchData: BarTouchData(enabled: false),
          barGroups: [
            for (var i = 0; i < points.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: max == 0 ? 0 : (points[i]['value'] as num).toDouble() / max,
                  color: color, width: 10,
                ),
              ]),
          ],
        ), duration: Duration.zero)),
        for (var i = 0; i < points.length; i++)
          Text('${i + 1}. ${points[i]['label']}: ${points[i]['value']}'),
      ]);
  }
}

/// Registered A2UI component: only a bounded series, no remote actions.
final matjariBarChartComponent = ComponentImplementation(
  name: 'MatjariBarChart',
  schema: Schema.object(properties: {
    'points': Schema.fromMap({
      'type': 'array', 'minItems': 1, 'maxItems': 20,
      'items': {
        'type': 'object',
        'properties': {
          'label': {'type': 'string', 'maxLength': 200},
          'value': {'type': 'number', 'minimum': 0},
        },
        'required': ['label', 'value'],
        'additionalProperties': false,
      },
    }),
  }, required: ['points']),
  builder: (context, node, props, buildChild) {
    final points = props.value('points');
    if (!MatjariBarChart.valid(points)) {
      return const Text('بيانات المخطط غير صالحة.');
    }
    return MatjariBarChart(points: (points as List).cast<Map>());
  },
);

final matjariBusinessCatalog = CatalogImplementation(
  id: matjariBusinessCatalogId,
  protocolVersion: A2uiProtocolVersion.v1_0,
  components: [matjariBarChartComponent, matjariBusinessTableComponent],
);

class MatjariChartSurface extends StatefulWidget {
  final List<Map> points;
  const MatjariChartSurface({super.key, required this.points});
  @override
  State<MatjariChartSurface> createState() => _MatjariChartSurfaceState();
}

class _MatjariChartSurfaceState extends State<MatjariChartSurface> {
  final processor = MessageProcessor<ComponentImplementation>(
    catalogs: [matjariBusinessCatalog],
  );
  SurfaceModel<ComponentImplementation>? surface;

  void update() {
    if (!MatjariBarChart.valid(widget.points)) return;
    processor.processMessages([
      {'version': '1.0', 'updateComponents': {
        'surfaceId': 'chart',
        'components': [
          {'id': 'root', 'component': 'MatjariBarChart',
            'points': [for (final p in widget.points)
              {'label': p['label'], 'value': p['value']}]},
        ],
      }},
    ]);
  }

  @override
  void initState() {
    super.initState();
    processor.model.onSurfaceCreated.subscribe((created) {
      if (mounted) setState(() => surface = created);
    });
    processor.processMessages([
      {'version': '1.0', 'createSurface': {
        'surfaceId': 'chart', 'catalogId': matjariBusinessCatalogId,
      }},
    ]);
    update();
  }

  @override
  void didUpdateWidget(covariant MatjariChartSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    update();
  }

  @override
  void dispose() {
    processor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !MatjariBarChart.valid(widget.points)
    ? const Text('بيانات المخطط غير صالحة.')
    : surface == null ? const SizedBox.shrink() : A2uiSurface(surface: surface!);
}

class MatjariTableSurface extends StatefulWidget {
  final List<String> headers;
  final List<List<String>> rows;
  const MatjariTableSurface({super.key, required this.headers, required this.rows});
  @override
  State<MatjariTableSurface> createState() => _MatjariTableSurfaceState();
}

class _MatjariTableSurfaceState extends State<MatjariTableSurface> {
  final processor = MessageProcessor<ComponentImplementation>(
    catalogs: [matjariBusinessCatalog],
  );
  SurfaceModel<ComponentImplementation>? surface;

  void update() {
    if (!MatjariBusinessTable.valid(widget.headers, widget.rows)) return;
    processor.processMessages([
      {'version': '1.0', 'updateComponents': {
        'surfaceId': 'table',
        'components': [
          {'id': 'root', 'component': 'MatjariBusinessTable',
            'headers': List<String>.of(widget.headers),
            'rows': [for (final row in widget.rows) List<String>.of(row)]},
        ],
      }},
    ]);
  }

  @override
  void initState() {
    super.initState();
    processor.model.onSurfaceCreated.subscribe((created) {
      if (mounted) setState(() => surface = created);
    });
    processor.processMessages([
      {'version': '1.0', 'createSurface': {
        'surfaceId': 'table', 'catalogId': matjariBusinessCatalogId,
      }},
    ]);
    update();
  }

  @override
  void didUpdateWidget(covariant MatjariTableSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    update();
  }

  @override
  void dispose() {
    processor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !MatjariBusinessTable.valid(widget.headers, widget.rows)
    ? const Text('بيانات الجدول غير صالحة.')
    : surface == null ? const SizedBox.shrink() : A2uiSurface(surface: surface!);
}
