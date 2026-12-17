import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_a2ui/financial_metrics.dart';
import 'package:matjari_merchant/chat/receivables_dashboard.dart';
import 'package:matjari_merchant/chat/assistant_chat.dart';

Map<String,dynamic> sample() => {
  'company_id': 4, 'currency': 'YER', 'date': '2026-12-17',
  'covers_all_company_receivables': false, 'complete_filtered_result': false,
  'next_before_id': null,
  'page_totals': {'gross_receivable': 100, 'unapplied_credit': 20,
    'net_receivable': 80, 'overdue_receivable': 30, 'customer_debt': 80, 'customer_credit': 0},
  'rows': [
    {'account_id': 12, 'customer': 'عميل', 'state': 'active', 'available': true,
      'gross_receivable': 100, 'unapplied_credit': 20, 'net_receivable': 80,
      'overdue_receivable': 30, 'includes_legacy': false},
    {'account_id': 10, 'customer': 'عميل آخر', 'state': 'closed', 'available': false},
  ],
};
Map<String,dynamic> overviewSample() => {
  'date':'2026-12-17','complete':true,'next_before_id':null,
  'rows':[
    {'account_id':12,'company_id':4,'merchant':'تاجر أول','state':'active',
      'currency_id':1,'currency':'YER','available':true,'gross_receivable':100,
      'unapplied_credit':0,'net_receivable':100,'overdue_receivable':30,'includes_legacy':false},
    {'account_id':10,'company_id':5,'merchant':'تاجر آخر','state':'closed',
      'currency_id':2,'currency':'USD','available':true,'gross_receivable':0,
      'unapplied_credit':20,'net_receivable':-20,'overdue_receivable':0,'includes_legacy':false},
  ],
  'page_totals':[
    {'currency_id':1,'currency':'YER','gross_receivable':100,'unapplied_credit':0,
      'net_receivable':100,'overdue_receivable':30,'merchant_debt':100,'merchant_credit':0},
    {'currency_id':2,'currency':'USD','gross_receivable':0,'unapplied_credit':20,
      'net_receivable':-20,'overdue_receivable':0,'merchant_debt':0,'merchant_credit':20},
  ],
};
void main() {
  test('personal overview keeps currencies and merchant credit separate', () {
    final data = parseCustomerOverview(overviewSample());
    expect(data.currencies.length,2);
    expect(data.rows.last.net,-20);
    expect(data.currencies.first.totals['merchant_debt'],100);
    expect(data.currencies.last.totals['merchant_credit'],20);
    expect(() => parseCustomerOverview({...overviewSample(),'page_totals':[]}),throwsFormatException);
    expect(() => parseCustomerOverview(overviewSample(),before:12),throwsFormatException);
    expect(customerOverviewPayload(),isEmpty);
    expect(merchantAssistantTool('كم علي عند كل التجار'),MerchantAssistantTool.customerOverview);
  });
  testWidgets('shared metrics fit a compact phone with signed native amounts', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Padding(
      padding: EdgeInsets.all(16), child: FinancialMetricGrid(currency: 'YER', metrics: [
        FinancialMetric('صافي المستحق', -1200, Icons.account_balance_outlined),
        FinancialMetric('المبالغ المتأخرة', 200, Icons.schedule),
      ]),
    ))));
    expect(find.text('-1200 YER'), findsOneWidget);
    expect(find.text('200 YER'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('dashboard preserves native page totals and unknown balances', () {
    final page = parseReceivablesDashboard(sample(), 4, null);
    expect(page.totals['customer_debt'], 80);
    expect(page.rows.last.net, isNull);
    expect(page.complete, isFalse);
    expect(() => parseReceivablesDashboard(sample(), 5, null), throwsFormatException);
    expect(() => parseReceivablesDashboard(sample(), 4, 'active'), throwsFormatException);
    expect(() => parseReceivablesDashboard({...sample(), 'complete_filtered_result': true}, 4, null), throwsFormatException);
    expect(() => parseReceivablesDashboard({...sample(), 'covers_all_company_receivables': true}, 4, null), throwsFormatException);
    expect(receivablesPayload(4, ' عميل ', 'active'), {'company_id':4,'query':'عميل','state':'active'});
    expect(merchantAssistantTool('مديونيات العملاء'), MerchantAssistantTool.receivables);
  });
}
