import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'package:matjari_a2ui/financial_metrics.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'receivables_dashboard.dart';

class ReceivablesDashboardPanel extends StatefulWidget {
  final ReceivablesDashboardService service;
  final int company;
  const ReceivablesDashboardPanel({super.key, required this.service, required this.company});
  @override
  State<ReceivablesDashboardPanel> createState() => _ReceivablesDashboardPanelState();
}
class _ReceivablesDashboardPanelState extends State<ReceivablesDashboardPanel> with WidgetsBindingObserver {
  final query = TextEditingController();
  String? state, error;
  String term = '';
  ReceivablesPage? page;
  bool busy = false, active = true;
  int generation = 0, pageNumber = 1;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (!mounted) return;
    if (!active) {
      generation++;
      setState(() {page = null; busy = false; error = null;});
    } else {load();}
  }
  Future<void> load({bool next = false}) async {
    if (busy || !active) return;
    final cursor = next ? page?.next : null;
    if (next && cursor == null) return;
    if (!next) term = query.text.trim();
    final token = ++generation;
    setState(() {page = null; busy = true; error = null;});
    try {
      final result = await widget.service.receivablesDashboard(widget.company, term, state, before: cursor);
      if (mounted && active && token == generation) setState(() {
        page = result; pageNumber = next ? pageNumber + 1 : 1;
      });
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'تعذر تحميل المديونيات. تحقق من إذن الإدارة المالية.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }
  @override
  void dispose() {generation++; WidgetsBinding.instance.removeObserver(this); query.dispose(); super.dispose();}
  @override
  Widget build(BuildContext context) {
    final data = page;
    return Column(children: [
      TextField(controller: query, maxLength: 100, enabled: !busy,
        onSubmitted: (_) => load(), decoration: InputDecoration(labelText: 'اسم العميل', counterText: '',
          suffixIcon: IconButton(onPressed: busy ? null : () => load(), tooltip: 'بحث المديونيات', icon: const Icon(Icons.search)))),
      DropdownButtonFormField<String>(value: state ?? 'all', isExpanded: true,
        decoration: const InputDecoration(labelText: 'حالة الحساب'),
        items: [const DropdownMenuItem(value: 'all', child: Text('جميع الحالات')),
          for (final entry in receivableStates.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value))],
        onChanged: busy ? null : (value) {setState(() => state = value == 'all' ? null : value); load();}),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        if (error != null) ScreenNotice(error!,error:true,actionLabel:'إعادة المحاولة',onAction:()=>load()),
        if (data != null) ...[
          Text('تاريخ القراءة: ${data.date} • صفحة $pageNumber'),
          Text(data.complete ? 'إجمالي الحسابات المطابقة والمتاحة' : 'إجماليات الحسابات المتاحة في هذه الصفحة فقط'),
          const Text('لا يشمل جميع مديونيات الشركة، وليس تقرير أرباح أو حد ائتمان.'),
          const SizedBox(height: 8),
          FinancialMetricGrid(currency: data.currency, metrics: [
            FinancialMetric('ديون العملاء', data.totals['customer_debt']!, Icons.receipt_long_outlined),
            FinancialMetric('أرصدة لصالح العملاء', data.totals['customer_credit']!, Icons.account_balance_wallet_outlined),
            FinancialMetric('مبالغ متأخرة', data.totals['overdue_receivable']!, Icons.schedule),
            FinancialMetric('صافي المستحق', data.totals['net_receivable']!, Icons.account_balance_outlined),
          ]),
          const SizedBox(height: 12),
          MatjariChartSurface(points: [
            {'label':'ديون العملاء','value':data.totals['customer_debt']!},
            {'label':'أرصدة لصالح العملاء','value':data.totals['customer_credit']!},
          ]),
          if (data.rows.isEmpty) const ScreenEmpty('لا توجد حسابات مطابقة.',icon:Icons.search_off),
          for (final row in data.rows) Card(child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(row.name), subtitle: Text(row.available
              ? '${receivableStates[row.state]} • متأخر: ${row.overdue} ${data.currency}'
              : '${receivableStates[row.state]} • الرصيد غير متاح'),
            trailing: row.available ? Text('${row.net} ${data.currency}') : const Icon(Icons.info_outline))),
          if (data.next != null) OutlinedButton(onPressed: () => load(next: true), child: const Text('الصفحة التالية')),
        ],
      ])),
    ]);
  }
}
