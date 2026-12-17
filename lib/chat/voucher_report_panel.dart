import 'package:flutter/material.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'statement_service.dart';
import 'voucher_reporting.dart';

class VoucherReportPanel extends StatefulWidget {
  final VoucherReportingService service;
  final int account;
  final int? company;
  final VoidCallback close;
  const VoucherReportPanel({super.key,required this.service,required this.account,
    required this.company,required this.close});
  @override
  State<VoucherReportPanel> createState()=>_VoucherReportPanelState();
}

class _VoucherReportPanelState extends State<VoucherReportPanel> {
  late String start,end;
  VoucherActivity? report;
  VoucherCounts? counts;
  int? currency;
  bool busy=false;
  String? error;
  int generation=0;

  @override
  void initState(){
    super.initState();
    final now=DateTime.now();
    start=statementDate(DateTime(now.year,now.month,1));
    end=statementDate(now);
  }
  Future<void> load() async {
    if(busy||!validStatementPeriod(start,end))return;
    final token=++generation;
    final from=start,to=end;
    setState((){busy=true;counts=null;report=null;currency=null;error=null;});
    try{
      final value=await widget.service.voucherActivity(widget.account,widget.company,from,to);
      if(!mounted||generation!=token)return;
      final counters=await widget.service.voucherCounts(widget.account,widget.company);
      if(mounted&&generation==token)setState((){
        report=value;counts=counters;
        currency=value.rows.isEmpty?null:value.rows.first.currencyId;
      });
    }catch(_){
      if(mounted&&generation==token)setState(()=>error='تعذر تحميل التقرير والعدادات من أودو.');
    }finally{
      if(mounted&&generation==token)setState(()=>busy=false);
    }
  }

  Future<void> pick(bool from) async {
    if(busy)return;
    final current=DateTime.parse(from?start:end);
    final result=await showDatePicker(context:context,initialDate:current,
      firstDate:DateTime(1900),lastDate:DateTime(2100,12,31));
    if(!mounted||result==null)return;
    setState((){
      if(from){start=statementDate(result);}else{end=statementDate(result);}
      generation++;report=null;counts=null;currency=null;error=null;
    });
  }
  @override
  void dispose(){generation++;super.dispose();}

  @override
  Widget build(BuildContext context){
    final data=report,counter=counts;
    final currencies={for(final row in data?.rows??const <VoucherActivityRow>[]) row.currencyId:row.currency};
    final rows=data?.rows.where((r)=>r.currencyId==currency).toList()??const <VoucherActivityRow>[];
    return Column(children:[
      TextButton(onPressed:widget.close,child:const Text('العودة إلى السندات')),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
        const Text('تقرير نشاط طلبات السندات — حسب تاريخ الدفع والحالة الحالية، وليس حسب تاريخ الاعتماد.'),
        Wrap(spacing:8,children:[
          OutlinedButton(onPressed:busy?null:()=>pick(true),child:Text('من $start')),
          OutlinedButton(onPressed:busy?null:()=>pick(false),child:Text('إلى $end')),
        ]),
        if(!validStatementPeriod(start,end))const Text('حدد فترة صحيحة لا تتجاوز 367 يوماً.'),
        FilledButton(onPressed:busy||!validStatementPeriod(start,end)?null:load,child:const Text('تحميل التقرير')),
        if(error!=null)Text(error!),
        if(counter!=null)...[
          MatjariTextCard(lines:['عدادات الحساب الحالية (جميع التواريخ)',
            'إجمالي الطلبات: ${counter.total}','بانتظار مراجعتي: ${counter.review}',
            'طلبات مؤكدة بانتظار المحاسب: ${counter.accounting}',
            'إلغاء بانتظار قراري: ${counter.cancellation}']),
          MatjariChartSurface(points:[for(final entry in voucherStates.entries)
            {'label':entry.value,'value':counter.states[entry.key]!}]),
        ],
        if(data!=null)...[
          const Text('المبالغ المطلوبة في السندات، وليست إيرادات أو مصروفات مرحّلة. لا تُجمع العملات المختلفة.'),
          if(currencies.isEmpty)const Text('لا توجد طلبات في الفترة المحددة.'),
          if(currencies.isNotEmpty)...[
            DropdownButton<int>(value:currency,isExpanded:true,items:[
              for(final entry in currencies.entries)DropdownMenuItem(value:entry.key,child:Text(entry.value)),
            ],onChanged:busy?null:(value)=>setState(()=>currency=value)),
            Text('مبالغ الطلبات — ${currencies[currency]}'),
            MatjariChartSurface(key:ValueKey('activity:$currency'),points:[
              for(final r in rows){'label':'${voucherKinds[r.kind]} — ${voucherStates[r.state]}','value':r.amount},
            ]),
            MatjariTableSurface(key:ValueKey('activity-table:$currency'),
              headers:const ['النوع','الحالة','العدد','المبلغ المطلوب'],
              rows:[for(final r in rows)[voucherKinds[r.kind]!,voucherStates[r.state]!,'${r.count}','${r.amount}']]),
          ],
        ],
      ])),
    ]);
  }
}
