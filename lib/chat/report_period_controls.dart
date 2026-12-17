import 'package:flutter/material.dart';
import 'statement_service.dart';

/// Shared native date-range selector for read-only financial reports.
class ReportPeriodControls extends StatelessWidget {
  final String start, end, label;
  final bool busy;
  final void Function(String,String) onChanged;
  final VoidCallback onLoad;
  const ReportPeriodControls({super.key, required this.start, required this.end,
    required this.busy, required this.label, required this.onChanged, required this.onLoad});

  Future<void> pick(BuildContext context, bool first) async {
    if (busy) return;
    final result = await showDatePicker(context: context,
      initialDate: DateTime.parse(first ? start : end),
      firstDate: DateTime(1900), lastDate: DateTime(2100, 12, 31));
    if (!context.mounted || result == null) return;
    onChanged(first ? statementDate(result) : start, first ? end : statementDate(result));
  }

  @override
  Widget build(BuildContext context) {
    final valid = validStatementPeriod(start, end);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        OutlinedButton(onPressed: busy ? null : () => pick(context, true), child: Text('من $start')),
        OutlinedButton(onPressed: busy ? null : () => pick(context, false), child: Text('إلى $end')),
        FilledButton(onPressed: busy || !valid ? null : onLoad, child: Text(label)),
      ]),
      if (!valid) const Text('حدد فترة صحيحة لا تتجاوز 367 يوماً.'),
    ]);
  }
}
