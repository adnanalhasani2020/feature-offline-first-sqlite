import 'package:flutter/material.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'statement_service.dart';
import 'package:matjari_a2ui/financial_metrics.dart';

/// Compare only the native period totals, never balances or paginated sums.
List<Map> statementMovementChart(StatementPage page) => [
  {'label': 'مدين خلال الفترة', 'value': page.debit},
  {'label': 'دائن خلال الفترة', 'value': page.credit},
];

class StatementPanel extends StatefulWidget {
  final StatementService service;
  final int account;
  final VoidCallback close;
  const StatementPanel({super.key, required this.service, required this.account, required this.close});
  @override
  State<StatementPanel> createState() => _StatementPanelState();
}

class _StatementPanelState extends State<StatementPanel> {
  late String start, end;
  StatementPage? page;
  bool busy = false;
  String? error;
  int generation = 0, pageNumber = 1;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    start = statementDate(DateTime(today.year, today.month, 1));
    end = statementDate(today);
  }

  Future<void> choose(bool first) async {
    if (busy) return;
    final value = await showDatePicker(context: context,
      initialDate: DateTime.parse(first ? start : end),
      firstDate: DateTime(1900), lastDate: DateTime(2100, 12, 31));
    if (!mounted || value == null) return;
    setState(() {
      if (first) {start = statementDate(value);} else {end = statementDate(value);}
      page = null; error = null; pageNumber = 1;
    });
  }

  Future<void> load({bool next = false}) async {
    if (busy) return;
    if (!validStatementPeriod(start, end)) {
      setState(() {page = null; error = 'اختر فترة صحيحة لا تتجاوز 367 يوماً.';});
      return;
    }
    final previous = page;
    final cursor = next ? previous?.next : null;
    if (next && cursor == null) return;
    final token = ++generation;
    setState(() {busy = true; page = null; error = null;});
    try {
      final result = await widget.service.statement(widget.account, start, end, after: cursor);
      if (!mounted || token != generation) return;
      if (next && previous != null && (previous.company != result.company || previous.currency != result.currency)) {
        throw const FormatException('Statement scope changed');
      }
      setState(() {page = result; pageNumber = next ? pageNumber + 1 : 1;});
    } catch (_) {
      if (mounted && token == generation) setState(() => error =
        'تعذر تحميل كشف الحساب. تحقق من الاتصال والصلاحيات والإضافة المالية في أودو.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {generation++; super.dispose();}

  @override
  Widget build(BuildContext context) {
    final result = page;
    return Column(children: [
      TextButton.icon(onPressed: widget.close, icon: const Icon(Icons.chat_outlined),
        label: const Text('العودة للمحادثة')),
      Wrap(spacing: 8, children: [
        OutlinedButton(onPressed: busy ? null : () => choose(true), child: Text('من $start')),
        OutlinedButton(onPressed: busy ? null : () => choose(false), child: Text('إلى $end')),
        FilledButton(onPressed: busy ? null : () => load(), child: const Text('عرض كشف الحساب')),
      ]),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.all(8), children: [
        if (error != null) Text(error!),
        if (result != null) ...[
          Text('كشف الحساب • حساب ${widget.account}', style: Theme.of(context).textTheme.titleMedium),
          Text('الفترة: $start — $end'),
          FinancialMetricGrid(currency: result.currency, metrics: [
            FinancialMetric('الرصيد الافتتاحي', result.opening, Icons.account_balance_wallet_outlined),
            FinancialMetric('مدين خلال الفترة', result.debit, Icons.arrow_upward),
            FinancialMetric('دائن خلال الفترة', result.credit, Icons.arrow_downward),
            FinancialMetric('الرصيد الختامي', result.closing, Icons.account_balance_outlined),
            FinancialMetric('صافي المستحق الحالي', result.current, Icons.receipt_long_outlined),
          ]),
          const Text('إجماليات الفترة من أودو، وليست مجموع هذه الصفحة. صافي المستحق الحالي ليس حد الائتمان.'),
          if (MatjariBarChart.valid(statementMovementChart(result))) ...[
            Text('مقارنة حركات الفترة — ${result.currency}'),
            MatjariChartSurface(points: statementMovementChart(result)),
            const Text('المدين والدائن حركات محاسبية وليسا صافي ربح أو تدفقات نقدية.'),
          ],
          if (result.includesLegacy) const Text('يتضمن حسابات سابقة مرتبطة بموافقة معتمدة.'),
          Text('صفحة $pageNumber — القيم بعملة ${result.currency}'),
          if (result.rows.isEmpty) const Text('لا توجد حركات في هذه الفترة.'),
          for (var i = 0; i < result.rows.length; i += 25)
            MatjariTableSurface(key: ValueKey('statement:$pageNumber:$i'),
              headers: const ['التاريخ','المستند','مدين','دائن','صافي الحركة','المصدر'],
              rows: result.rows.skip(i).take(25).toList()),
          const Text('البيانات مباشرة وقد تتغير عند ترحيل أو تسوية قيود محاسبية.'),
          if (result.next != null)
            OutlinedButton(onPressed: () => load(next: true), child: const Text('الصفحة التالية')),
        ],
      ])),
    ]);
  }
}
