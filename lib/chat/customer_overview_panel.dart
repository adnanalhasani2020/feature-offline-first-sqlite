import 'package:flutter/material.dart';
import 'package:matjari_a2ui/financial_metrics.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'receivables_dashboard.dart';

/// Read-only personal balances. The server derives the customer from the session.
class CustomerOverviewPanel extends StatefulWidget {
  final CustomerOverviewService service;
  const CustomerOverviewPanel({super.key, required this.service});
  @override
  State<CustomerOverviewPanel> createState() => _CustomerOverviewPanelState();
}
class _CustomerOverviewPanelState extends State<CustomerOverviewPanel> with WidgetsBindingObserver {
  CustomerOverviewPage? page;
  int? currency;
  bool busy = false, active = true;
  int generation = 0, pageNumber = 1;
  String? error;
  @override
  void initState() {super.initState(); WidgetsBinding.instance.addObserver(this); load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (!mounted) return;
    if (!active) {
      generation++;
      setState(() {page = null; currency = null; busy = false; error = null;});
    } else {load();}
  }
  Future<void> load({bool next = false}) async {
    if (busy || !active) return;
    final cursor = next ? page?.next : null;
    if (next && cursor == null) return;
    final token = ++generation;
    setState(() {busy = true; error = null; page = null; currency = null;});
    try {
      final result = await widget.service.customerOverview(before: cursor);
      if (mounted && active && token == generation) setState(() {
        page = result; pageNumber = next ? pageNumber + 1 : 1;
        currency = result.currencies.firstOrNull?.id;
      });
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'تعذر قراءة أرصدتك من أودو.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }
  @override
  void dispose() {generation++; WidgetsBinding.instance.removeObserver(this); super.dispose();}
  @override
  Widget build(BuildContext context) {
    final data = page;
    final group = data?.currencies.where((g) => g.id == currency).firstOrNull;
    return Column(children: [
      Row(children: [
        const Expanded(child: Text('أرصدة حساباتك التجارية')),
        IconButton(onPressed: busy ? null : () => load(), tooltip: 'تحديث أرصدتي', icon: const Icon(Icons.refresh)),
      ]),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.symmetric(vertical: 8),children: [
        if (error != null) ...[Text(error!), OutlinedButton(onPressed: () => load(), child: const Text('إعادة المحاولة'))],
        if (data != null) ...[
          Text('تاريخ القراءة: ${data.date} • صفحة $pageNumber'),
          Text(data.complete ? 'جميع الحسابات المتاحة' : 'إجماليات الحسابات المتاحة في هذه الصفحة فقط'),
          const Text('لكل تاجر حساب مستقل. لا تُجمع العملات ولا تُخصم أرصدة تاجر من ديون تاجر آخر.'),
          if (data.currencies.isNotEmpty) DropdownButtonFormField<int>(
            value: currency, isExpanded: true,
            decoration: const InputDecoration(labelText: 'عملة التقرير'),
            items: [for(final g in data.currencies) DropdownMenuItem(value:g.id,child:Text(g.currency))],
            onChanged: (value) => setState(() => currency = value)),
          if (group != null) ...[
            FinancialMetricGrid(currency: group.currency, metrics: [
              FinancialMetric('المستحق عليّ',group.totals['merchant_debt']!,Icons.receipt_long_outlined),
              FinancialMetric('رصيد لصالحي',group.totals['merchant_credit']!,Icons.account_balance_wallet_outlined),
              FinancialMetric('مستحقات متأخرة إجمالية',group.totals['overdue_receivable']!,Icons.schedule),
            ]),
            const SizedBox(height:12),
            MatjariChartSurface(key:ValueKey(group.id),points:[
              {'label':'المستحق عليّ','value':group.totals['merchant_debt']!},
              {'label':'رصيد لصالحي','value':group.totals['merchant_credit']!},
            ]),
          ],
          if(data.rows.isEmpty) const Text('لا توجد حسابات تجارية مرتبطة.'),
          for(final row in data.rows.where((r) => !r.available || currency == null || r.currencyId == currency))
            Card(child:ListTile(leading:const Icon(Icons.storefront_outlined),
              title:Text(row.merchant),
              subtitle:Text(row.available ? '${receivableStates[row.state]} • ${row.net! < 0 ? "رصيد لصالحك" : row.net! > 0 ? "مستحق عليك" : "صفر"}' : 'الرصيد غير متاح'),
              trailing:row.available ? Text('${row.net!.abs()} ${row.currency}') : const Icon(Icons.info_outline))),
          if(data.next != null) OutlinedButton(onPressed:() => load(next:true),child:const Text('الصفحة التالية')),
        ],
      ])),
    ]);
  }
}
