import 'package:material_ui/material_ui.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

/// Read-only native Flutter table, registered in the Matjari A2UI catalog.
class MatjariBusinessTable extends StatelessWidget {
  final List<String> headers;
  final List<List<String>> rows;
  const MatjariBusinessTable({super.key, required this.headers, required this.rows});

  static bool valid(Object? headers, Object? rows) {
    bool cell(Object? value) => value is String && value.length <= 200;
    return headers is List && headers.isNotEmpty && headers.length <= 6 &&
        headers.every(cell) && rows is List && rows.length <= 30 &&
        rows.every((row) => row is List && row.length == headers.length &&
          row.every(cell));
  }

  @override
  Widget build(BuildContext context) {
    if (!valid(headers, rows)) return const Text('بيانات الجدول غير صالحة.');
    if (rows.isEmpty) return const Text('لا توجد بيانات.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 18,
        headingRowHeight: 44,
        dataRowMinHeight: 44,
        dataRowMaxHeight: 96,
        columns: [for (final header in headers) DataColumn(
          label: Text(header, style: const TextStyle(fontWeight: FontWeight.bold)))],
        rows: [for (final row in rows) DataRow(cells: [
          for (final value in row) DataCell(ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(value, maxLines: 3, overflow: TextOverflow.ellipsis),
          )),
        ])],
      ),
    );
  }
}

final matjariBusinessTableComponent = ComponentImplementation(
  name: 'MatjariBusinessTable',
  schema: Schema.object(properties: {
    'headers': Schema.fromMap({
      'type': 'array', 'minItems': 1, 'maxItems': 6,
      'items': {'type': 'string', 'maxLength': 200},
    }),
    'rows': Schema.fromMap({
      'type': 'array', 'maxItems': 30,
      'items': {'type': 'array', 'minItems': 1, 'maxItems': 6,
        'items': {'type': 'string', 'maxLength': 200}},
    }),
  }, required: ['headers', 'rows']),
  builder: (context, node, props, buildChild) {
    final headers = props.value('headers'), rows = props.value('rows');
    if (!MatjariBusinessTable.valid(headers, rows)) {
      return const Text('بيانات الجدول غير صالحة.');
    }
    return MatjariBusinessTable(
      headers: (headers as List).cast<String>(),
      rows: [for (final row in rows as List) (row as List).cast<String>()],
    );
  },
);
