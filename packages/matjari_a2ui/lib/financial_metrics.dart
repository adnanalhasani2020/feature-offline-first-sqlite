import 'package:flutter/material.dart';

/// Shared responsive metric cards. Values and currency come from native data.
class FinancialMetric {
  final String label;
  final num value;
  final IconData icon;
  const FinancialMetric(this.label, this.value, this.icon);
}
class FinancialMetricGrid extends StatelessWidget {
  final String currency;
  final List<FinancialMetric> metrics;
  const FinancialMetricGrid({super.key, required this.currency, required this.metrics});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = width >= 680 ? 3 : width >= 300 ? 2 : 1;
      final tileWidth = (width - 8 * (columns - 1)) / columns;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final metric in metrics)
          SizedBox(width: tileWidth, child: DecoratedBox(
            decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.colorScheme.outlineVariant)),
            child: Padding(padding: const EdgeInsets.all(12), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(metric.icon, color: theme.colorScheme.primary, size: 22),
                const SizedBox(height: 8),
                Text(metric.label, style: theme.textTheme.labelMedium),
                const SizedBox(height: 4),
                Text('${metric.value} $currency', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ],
            )),
          )),
      ]);
    });
  }
}
