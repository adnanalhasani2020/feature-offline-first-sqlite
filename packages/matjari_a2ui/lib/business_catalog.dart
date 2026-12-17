import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:json_schema_builder/json_schema_builder.dart';
import 'package:material_ui/material_ui.dart';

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
          titlesData: const FlTitlesData(show: false),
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
        for (final point in points)
          Text('${point['label']}: ${point['value']}'),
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
  components: [matjariBarChartComponent],
);
