import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'package:matjari_a2ui/financial_metrics.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'profit_summary.dart';
import 'statement_service.dart';
import 'report_period_controls.dart';

class ProfitSummaryPanel extends StatefulWidget {
  final ProfitSummaryService service;
  final int company;
  const ProfitSummaryPanel({super.key,required this.service,required this.company});
  @override
  State<ProfitSummaryPanel> createState()=>_ProfitSummaryPanelState();
}
class _ProfitSummaryPanelState extends State<ProfitSummaryPanel> with WidgetsBindingObserver {
  late String start,end;
  ProfitSummary? report;
  bool busy=false,active=true;
  int generation=0;
  String? error;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now=DateTime.now();
    start=statementDate(DateTime(now.year,now.month,1));
    end=statementDate(now);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    active=state==AppLifecycleState.resumed;
    if(!mounted||active)return;
    generation++;
    setState((){report=null;busy=false;error=null;});
  }
  Future<void> load() async {
    if(busy||!active||!validStatementPeriod(start,end))return;
    final token=++generation;
    setState((){busy=true;report=null;error=null;});
    try{
      final result=await widget.service.profitSummary(widget.company,start,end);
      if(mounted&&active&&token==generation)setState(()=>report=result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>error='تعذر قراءة الأرباح. تحقق من صلاحية الإدارة المالية وتحديث إضافة أودو.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  Widget build(BuildContext context){
    final data=report;
    final totals=data?.totals;
    return Column(children:[
      ReportPeriodControls(start:start,end:end,busy:busy,label:'تحميل الأرباح والخسائر',
        onChanged:(from,to)=>setState((){start=from;end=to;report=null;error=null;}),onLoad:load),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ListView(padding:const EdgeInsets.symmetric(vertical:8),children:[
        const Text('ملخص تشغيلي من قيود أودو المرحّلة؛ ليس قائمة مالية قانونية أو كشف تدفقات نقدية.'),
        if(error!=null)ScreenNotice(error!,error:true,actionLabel:'إعادة المحاولة',onAction:load),
        if(data!=null&&totals!=null)...[
          const SizedBox(height:8),
          FinancialMetricGrid(currency:data.currency,metrics:[
            FinancialMetric('صافي النتيجة',totals['net_result']!,Icons.trending_up),
            FinancialMetric('مجمل الربح',totals['gross_profit']!,Icons.calculate_outlined),
            FinancialMetric('الإيرادات',totals['revenue']!,Icons.point_of_sale),
            FinancialMetric('تكلفة الإيرادات',totals['cost_of_revenue']!,Icons.inventory_2_outlined),
          ]),
          const SizedBox(height:12),
          // Negative adjustments stay signed in the table instead of an unsigned chart.
          if(totals['revenue']!>=0&&totals['cost_of_revenue']!>=0)
            MatjariChartSurface(points:[
              {'label':'الإيرادات','value':totals['revenue']!},
              {'label':'تكلفة الإيرادات','value':totals['cost_of_revenue']!},
            ]),
          MatjariTableSurface(headers:const ['البند','المبلغ'],rows:[
            ['إيرادات أخرى','${totals['other_income']} ${data.currency}'],
            ['مصروفات تشغيلية','${totals['operating_expenses']} ${data.currency}'],
            ['مصروفات أخرى','${totals['other_expenses']} ${data.currency}'],
            ['استهلاك','${totals['depreciation']} ${data.currency}'],
          ]),
          const Text('النتيجة تعتمد على اكتمال الترحيل والتصنيف المحاسبي، بما فيه التكاليف والتسويات والضرائب.'),
        ],
      ])),
    ]);
  }
}
