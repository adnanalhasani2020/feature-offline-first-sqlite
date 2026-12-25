import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'workflow_editors.dart';

const saleStates={'all':'الكل','draft':'مسودة','posted':'مرحّلة','cancel':'ملغاة'};
const salePaymentStates={'not_paid':'غير مدفوعة','partial':'مدفوعة جزئيًا','in_payment':'قيد الدفع',
  'paid':'مدفوعة','reversed':'معكوسة','blocked':'محظورة','invoicing_legacy':'قديمة'};

bool _id(Object? value)=>value is int&&value>0;
bool _number(Object? value)=>value is num&&value.isFinite;

void validateSaleRow(Map row) {
  if(!_id(row['id'])||['number','customer','date','state','payment_state','currency'].any((key)=>row[key] is! String)
      ||!['draft','posted','cancel'].contains(row['state'])||
      !_number(row['total'])||!_number(row['remaining']))throw const FormatException();
}

/// Reject wrong company, duplicate IDs and cursors that cannot advance.
Map parseSaleHistory(Object? value,int company,int? before) {
  if(value is! Map||value['company_id']!=company||value['rows'] is! List||
      (value['rows'] as List).length>25)throw const FormatException();
  final rows=records(value['rows']);
  var last=before;
  for(final row in rows){
    validateSaleRow(row);
    final id=row['id'] as int;
    if(last!=null&&id>=last)throw const FormatException();
    last=id;
  }
  final next=value['next_before_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=last))throw const FormatException();
  return value;
}

Map parseSaleDetail(Object? value,int company,int invoice,int after) {
  if(value is! Map||value['company_id']!=company||value['invoice'] is! Map||
      value['lines'] is! List||(value['lines'] as List).length>50||
      !_number(value['untaxed'])||!_number(value['tax']))throw const FormatException();
  final row=value['invoice'] as Map;
  validateSaleRow(row);
  if(row['id']!=invoice)throw const FormatException();
  final lines=records(value['lines']);
  var last=after;
  for(final line in lines){
    if(!_id(line['id'])||(line['id'] as int)<=last||line['name'] is! String||line['unit'] is! String||
      ['quantity','price','discount','subtotal','total'].any((key)=>!_number(line[key])))throw const FormatException();
    last=line['id'] as int;
  }
  final next=value['next_after_id'];
  if(next!=null&&(!_id(next)||lines.isEmpty||next!=last))throw const FormatException();
  return value;
}

class SaleHistoryPage extends StatefulWidget {
  final OdooDiscuss api;
  final int company;
  const SaleHistoryPage(this.api,this.company,{super.key});
  @override
  State<SaleHistoryPage> createState()=>_SaleHistoryPageState();
}

class _SaleHistoryPageState extends State<SaleHistoryPage> {
  String status='all';
  @override
  Widget build(BuildContext context)=>ToolPage(
    key:ValueKey(status),title:'سجل فواتير البيع',search:'رقم الفاتورة أو اسم العميل',
    header:(s)=>Wrap(spacing:7,runSpacing:5,children:[
      for(final entry in saleStates.entries)ChoiceChip(label:Text(entry.value),
        selected:status==entry.key,onSelected:s.busy?null:(selected){
          if(selected&&status!=entry.key)setState(()=>status=entry.key);
        }),
    ]),
    load:(query,cursor)async{
      if(widget.api.workspace?.id!=widget.company||widget.api.workspace?.invoice!=true)throw const ChatFailure('تغيرت جهة العمل.');
      return parseSaleHistory(await widget.api.mobile(MobileAction.saleHistory,{
        'company':widget.company,'query':query,'state':status,if(cursor!=null)'before_id':cursor,
      }),widget.company,cursor);
    },
    content:(s,data)=>s.rows(records(data['rows']),(state,row)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[_SaleCard(row,
      onOpen:()=>state.open(_saleDetail(widget.api,widget.company,row['id'] as int))),
      if(row['editable']==true)OutlinedButton.icon(onPressed:()=>state.open(SaleDraftEditor(widget.api,widget.company,row['id'] as int)),icon:const Icon(Icons.edit_outlined),label:const Text('تحرير المسودة')),
      ]),
      next:data['next_before_id'],empty:'لا توجد فواتير بيع مطابقة في أودو.'),
  );
}

String _currency(Map row,String key)=>'${amount(row[key])} ${row['currency']}';

class _SaleCard extends StatelessWidget {
  final Map row;
  final VoidCallback? onOpen;
  const _SaleCard(this.row,{this.onOpen});
  @override
  Widget build(BuildContext context) {
    final scheme=Theme.of(context).colorScheme;
    final state=row['state'] as String;
    final number=row['number']=='/'?'فاتورة رقم ${row['id']}':row['number'] as String;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        Expanded(child:Text(number,style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold))),
        ScreenPill(saleStates[state]??state,color:state=='cancel'?scheme.error:state=='draft'?const Color(0xff98600b):scheme.primary),
      ]),
      Text('${row['customer']} · ${row['date']}',style:Theme.of(context).textTheme.bodySmall),
      const SizedBox(height:8),
      Row(children:[
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('الإجمالي',style:Theme.of(context).textTheme.labelMedium),
          Text(_currency(row,'total'),style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),
        ])),
        if(state=='posted')Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('المتبقي'),Text(_currency(row,'remaining'),style:TextStyle(color:scheme.primary,fontWeight:FontWeight.bold)),
        ])),
      ]),
      if(state=='posted')Align(alignment:AlignmentDirectional.centerStart,
        child:ScreenPill(salePaymentStates[row['payment_state']]??'الحالة المحاسبية غير مصنّفة')),
      if(state=='draft')const Text('مسودة غير مرحّلة، لا تعني تسجيل قبض.',style:TextStyle(fontSize:12)),
      if(onOpen!=null)Align(alignment:AlignmentDirectional.centerEnd,
        child:TextButton.icon(onPressed:onOpen,icon:const Icon(Icons.receipt_long_outlined),label:const Text('تفاصيل الفاتورة'))),
    ]);
  }
}

Widget _saleDetail(OdooDiscuss api,int company,int invoice)=>ToolPage(
  title:'تفاصيل فاتورة البيع',
  load:(_,cursor)async {
    if(api.workspace?.id!=company||api.workspace?.invoice!=true)throw const ChatFailure('تغيرت جهة العمل.');
    return parseSaleDetail(await api.mobile(MobileAction.saleDetail,{
      'company':company,'invoice_id':invoice,'after_id':cursor??0,
    }),company,invoice,cursor??0);
  },
  content:(s,data){
    final row=data['invoice'] as Map;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        _SaleCard(row),const Divider(),
        _metric('قبل الضريبة', '${amount(data['untaxed'])} ${row['currency']}'),
        _metric('الضريبة', '${amount(data['tax'])} ${row['currency']}'),
      ]))),
      if(row['editable']==true)FilledButton.icon(onPressed:()=>s.open(SaleDraftEditor(api,company,invoice)),icon:const Icon(Icons.edit_outlined),label:const Text('تحرير المسودة')),
      const ScreenSection('الأصناف'),
      s.rows(records(data['lines']),(s,line)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(line['name'] as String,style:Theme.of(s.context).textTheme.titleSmall?.copyWith(fontWeight:FontWeight.bold)),
        const SizedBox(height:5),
        _metric('الكمية','${amount(line['quantity'])} ${line['unit']}'),
        _metric('سعر الوحدة','${amount(line['price'])} ${row['currency']}'),
        if(line['discount']!=0)_metric('الخصم','${amount(line['discount'])}%'),
        _metric('الإجمالي','${amount(line['total'])} ${row['currency']}'),
      ]),next:data['next_after_id'],empty:'لا توجد أصناف في هذه الصفحة.'),
    ]);
  });

Widget _metric(String label,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[
  Expanded(child:Text(label)),Flexible(child:Text(value,textAlign:TextAlign.end,style:const TextStyle(fontWeight:FontWeight.w600))),
]));
