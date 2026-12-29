import '../ui/tool_directory.dart';
import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'report_period_controls.dart';
import 'statement_service.dart';
import 'stock_admin_panel.dart';
import 'data_editors.dart';
import 'workflow_editors.dart';
import 'cash_operations.dart';
import 'catalog_tools_page.dart';

const _purchaseStates={'all':'الكل','draft':'طلب عرض','sent':'عرض مرسل','to approve':'بانتظار الاعتماد','purchase':'أمر شراء','done':'مكتمل','cancel':'ملغى'};
const _billStates={'all':'الكل','draft':'مسودة','posted':'مرحّلة','cancel':'ملغاة'};
const _billingStates={'no':'لا شيء للفوترة','to invoice':'بانتظار الفوترة','invoiced':'مفوترة'};
const _payments={'not_paid':'غير مدفوعة','partial':'جزئية','in_payment':'قيد الدفع','paid':'مدفوعة','reversed':'معكوسة','blocked':'محظورة','invoicing_legacy':'قديمة'};

bool _id(Object? v)=>v is int&&v>0;
bool _num(Object? v)=>v is num&&v.isFinite;
String _text(Map r,String key)=>r[key] is String?r[key] as String:throw const FormatException();
num _value(Map r,String key)=>_num(r[key])?r[key] as num:throw const FormatException();

/// Reject mismatched company and non-advancing pages before building any controls.
Map operationsPage(Object? raw,int company,int? cursor,{bool ascending=false,String? kind}) {
  if(raw is! Map||raw['company_id']!=company||(kind!=null&&raw['kind']!=kind)||
      raw['rows'] is! List||(raw['rows'] as List).length>(ascending?50:25))throw const FormatException();
  final rows=records(raw['rows']);
  int? last=cursor;
  for(final row in rows){
    if(!_id(row['id']))throw const FormatException();
    final id=row['id'] as int;
    if(last!=null&&(ascending?id<=last:id>=last))throw const FormatException();
    last=id;
  }
  final next=raw[ascending?'next_after_id':'next_before_id'];
  if(next!=null&&(!_id(next)||rows.isEmpty||next!=last))throw const FormatException();
  return raw;
}

Future<dynamic> _call(OdooDiscuss api,int company,MobileAction action,[Params params=const {}]){
  if(api.workspace?.id!=company||api.workspace?.manager!=true)throw const ChatFailure('تغيرت جهة العمل أو صلاحية الإدارة.');
  return api.mobile(action,{'company':company,...params});
}

Widget _entry(String title,String detail,IconData icon,VoidCallback onTap)=>Card(
  margin:const EdgeInsets.only(bottom:8),child:ListTile(leading:CircleAvatar(child:Icon(icon)),
    title:Text(title,style:const TextStyle(fontWeight:FontWeight.w700)),subtitle:Text(detail),
    trailing:const Icon(Icons.chevron_left),onTap:onTap));

Widget merchantOperations(OdooDiscuss api,int company)=>ToolPage(title:'إدارة العمليات',
  load:(_,cursor)async{
    final data=await _call(api,company,MobileAction.operationsCapabilities);
    if(data is! Map||data['company_id']!=company||
        ['purchase','bills','suppliers','ledger','cash','sales'].any((k)=>data[k] is! bool))throw const FormatException();
    return data;
  },
  content:(s,d)=>ToolDirectory(sections: [
    ToolSection('المشتريات والموردون', [
      if(d['suppliers']==true)StoreTool('دليل الموردين','الموردون المتاحون وحساباتهم',Icons.local_shipping_outlined,
        ()=>s.open(_suppliers(api,company,d['purchase']==true,d['bills']==true))),
      if(d['purchase']==true)StoreTool('أوامر الشراء','طلبات عروض الأسعار وأوامر الشراء',Icons.shopping_bag_outlined,
        ()=>s.open(PurchaseDocumentsPage(api,company,'purchase'))),
      if(d['bills']==true)StoreTool('فواتير الموردين','الفواتير والإشعارات الدائنة والمبالغ المتبقية',Icons.receipt_long_outlined,
        ()=>s.open(PurchaseDocumentsPage(api,company,'bill'))),
      StoreTool('المخزون والاستلام','إدارة المخزون والاستلام والمرتجعات',Icons.inventory_2_outlined,
        ()=>s.open(StockAdminPanel(service:api,company:company))),
    ], notice: d['purchase'] != true && d['bills'] != true && d['suppliers'] != true
        ? 'تحتاج خدمات الموردين إلى الإضافات وصلاحيات القراءة المناسبة.' : null),
    ToolSection('الأصناف والعروض', [
      StoreTool('العروض وقوائم الأسعار','الخصومات وقواعد الأسعار وتعيينها للعملاء',Icons.local_offer_outlined,()=>s.open(catalogOffers(api,company))),
      StoreTool('الباركود ورمز الصنف','مسح وتحرير الرموز واستكمال الباركود الناقص',Icons.qr_code_scanner,()=>s.open(catalogBarcodes(api,company))),
      StoreTool('حدود المخزون','الحدود الدنيا والعليا واقتراح التزويد',Icons.inventory_2_outlined,()=>s.open(catalogStockLimits(api,company))),
    ]),
    ToolSection('المحاسبة', [
      if(d['ledger']==true)...[
        StoreTool('الإيرادات','حركات الحسابات الإيرادية المرحّلة',Icons.trending_up,()=>s.open(LedgerPage(api,company,'income'))),
        StoreTool('المصروفات','حركات المصروفات وتكلفة الإيرادات',Icons.trending_down,()=>s.open(LedgerPage(api,company,'expense'))),
      ],
      if(d['cash']==true)StoreTool('الصناديق والبنوك','حركة حساب السيولة لدفاتر النقد والبنك',Icons.account_balance_outlined,
        ()=>s.open(_journals(api,company))),
    ], notice: d['ledger'] == true ? null : 'قراءة القيود المحاسبية غير متاحة لصلاحيات حسابك.'),
    if (d['sales'] == true)
      ToolSection('التقارير', [
        StoreTool('تقرير المبيعات','الفواتير المرحّلة والمرتجعات حسب العملة',Icons.bar_chart,()=>s.open(SalesOperationsReport(api,company))),
      ]),
  ]));

Widget _suppliers(OdooDiscuss api,int company,bool purchase,bool bills)=>ToolPage(
  title:'دليل الموردين',search:'اسم المورد أو رمزه',
  header:(s)=>FilledButton.icon(onPressed:s.busy?null:()=>s.open(VendorEditorPage(api,company)),icon:const Icon(Icons.person_add_alt_1),label:const Text('إضافة مورد')),
  load:(query,cursor)async=>operationsPage(await _call(api,company,MobileAction.operationsSuppliers,
    {'query':query,if(cursor!=null)'before_id':cursor}),company,cursor),
  content:(s,data)=>s.rows(records(data['rows']),(state,row){
    final id=row['id'] as int;
    final name=_text(row,'name');
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[Expanded(child:Text(name,style:Theme.of(state.context).textTheme.titleMedium)),
        if(row['shared']==true)const ScreenPill('مشترك')]),
      if(_text(row,'city').isNotEmpty)Text('المدينة: ${row['city']}'),
      if(_text(row,'phone').isNotEmpty)Text('الهاتف: ${row['phone']}'),
      Wrap(spacing:6,runSpacing:4,children:[
        OutlinedButton(onPressed:()=>state.open(VendorEditorPage(api,company,vendor:id)),child:Text(row['shared']==true?'عرض البيانات':'تحرير المورد')),
        if(purchase)OutlinedButton(onPressed:()=>state.open(PurchaseDocumentsPage(api,company,'purchase',supplier:id,supplierName:name)),child:const Text('أوامر الشراء')),
        if(bills)OutlinedButton(onPressed:()=>state.open(PurchaseDocumentsPage(api,company,'bill',supplier:id,supplierName:name)),child:const Text('الفواتير')),
      ]),
    ]);
  },next:data['next_before_id'],empty:'لا يوجد موردون مطابقون لهذا البحث.'));

class PurchaseDocumentsPage extends StatefulWidget {
  final OdooDiscuss api;
  final int company;
  final String kind;
  final int? supplier;
  final String? supplierName;
  const PurchaseDocumentsPage(this.api,this.company,this.kind,{super.key,this.supplier,this.supplierName});
  @override
  State<PurchaseDocumentsPage> createState()=>_PurchaseDocumentsPageState();
}
class _PurchaseDocumentsPageState extends State<PurchaseDocumentsPage>{
  String filter='all';
  @override
  Widget build(BuildContext context){
    final purchase=widget.kind=='purchase';
    final labels=purchase?_purchaseStates:_billStates;
    return ToolPage(key:ValueKey(filter),title:purchase?'أوامر الشراء':'فواتير الموردين',search:'رقم المستند أو المورد',
      header:(s)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(widget.supplierName!=null)ScreenSection(widget.supplierName!),
        FilledButton.icon(onPressed:s.busy?null:()=>s.open(PurchaseDraftEditor(widget.api,widget.company,widget.kind,vendor:widget.supplier,vendorName:widget.supplierName)),icon:const Icon(Icons.add),label:Text(purchase?'أمر شراء جديد':'فاتورة مورد جديدة')),
        Wrap(spacing:6,runSpacing:4,children:[for(final e in labels.entries)
          ChoiceChip(label:Text(e.value),selected:filter==e.key,onSelected:s.busy?null:(yes){
            if(yes&&e.key!=filter)setState(()=>filter=e.key);
          })]),
      ]),
      load:(query,cursor)async=>operationsPage(await _call(widget.api,widget.company,MobileAction.operationsDocuments,{
        'kind':widget.kind,'state':filter,'query':query,if(cursor!=null)'before_id':cursor,
        if(widget.supplier!=null)'supplier':widget.supplier,
      }),widget.company,cursor,kind:widget.kind),
      content:(s,d)=>s.rows(records(d['rows']),(state,row)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[_documentCard(state.context,row,purchase,
        open:()=>state.open(_purchaseDetail(widget.api,widget.company,widget.kind,row['id'] as int))),
        if(row['editable']==true)...[
          OutlinedButton.icon(onPressed:()=>state.open(PurchaseDraftEditor(widget.api,widget.company,widget.kind,document:row['id'] as int)),icon:const Icon(Icons.edit_outlined),label:const Text('تحرير المسودة')),
          FilledButton.tonalIcon(onPressed:()=>state.open(PurchaseApprovalPage(widget.api,widget.company,widget.kind,row['id'] as int)),icon:const Icon(Icons.task_alt),label:Text(purchase?'مراجعة واعتماد الشراء':'مراجعة وترحيل الفاتورة')),
        ],
        ]),
        next:d['next_before_id'],empty:'لا توجد مستندات مطابقة.'),
    );
  }
}

Widget _documentCard(BuildContext context,Map row,bool purchase,{VoidCallback? open}){
  final currency=_text(row,'currency'),state=_text(row,'state');
  final labels=purchase?_purchaseStates:_billStates;
  return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Row(children:[Expanded(child:Text(_text(row,'number')=='/'?'مستند رقم ${row['id']}':_text(row,'number'),
      style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold))),
      ScreenPill(labels[state]??state)]),
    Text('${_text(row,'supplier')} · ${_text(row,'date')}',style:Theme.of(context).textTheme.bodySmall),
    const SizedBox(height:8),
    if(!purchase&&row['move_type']=='in_refund')const ScreenPill('إشعار دائن للمورد'),
    Text('${amount(_value(row,'total'))} $currency',style:Theme.of(context).textTheme.titleLarge),
    if(purchase)Text(_billingStates[row['billing_state']]??'حالة الفوترة غير مصنفة')
    else if(state=='posted')...[
      Text('المتبقي: ${amount(_value(row,'remaining'))} $currency'),
      Text(_payments[row['payment_state']]??'حالة الدفع غير مصنفة'),
    ],
    if(open!=null)Align(alignment:AlignmentDirectional.centerEnd,child:TextButton.icon(
      onPressed:open,icon:const Icon(Icons.receipt_long_outlined),label:const Text('تفاصيل المستند'))),
  ]);
}

Widget _purchaseDetail(OdooDiscuss api,int company,String kind,int id)=>ToolPage(title:'تفاصيل المستند',
  load:(_,cursor)async{
    final result=operationsPage(await _call(api,company,MobileAction.operationsDetail,{
      'kind':kind,'document_id':id,'after_id':cursor??0,
    }),company,cursor??0,ascending:true,kind:kind);
    if(result['document'] is! Map||result['document']['id']!=id)throw const FormatException();
    return result;
  },
  content:(s,d){
    final row=d['document'] as Map,currency=_text(row,'currency');
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        _documentCard(s.context,row,kind=='purchase'),const Divider(),
        _metric('قبل الضريبة',amount(_value(row,'untaxed'))+' '+currency),
        _metric('الضريبة',amount(_value(row,'tax'))+' '+currency),
      ]))),
      if(row['editable']==true)...[
        OutlinedButton.icon(onPressed:()=>s.open(PurchaseDraftEditor(api,company,kind,document:id)),icon:const Icon(Icons.edit_outlined),label:const Text('تحرير المسودة')),
        FilledButton.tonalIcon(onPressed:()=>s.open(PurchaseApprovalPage(api,company,kind,id)),icon:const Icon(Icons.task_alt),label:Text(kind=='purchase'?'مراجعة واعتماد الشراء':'مراجعة وترحيل الفاتورة')),
      ],
      const ScreenSection('الأصناف'),
      s.rows(records(d['rows']),(state,line)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(_text(line,'name'),style:Theme.of(state.context).textTheme.titleSmall),
        _metric('الكمية','${amount(_value(line,'quantity'))} ${_text(line,'unit')}'),
        _metric('سعر الوحدة','${amount(_value(line,'price'))} $currency'),
        _metric('المجموع','${amount(_value(line,'total'))} $currency'),
      ]),next:d['next_after_id'],empty:'لا توجد بنود في هذه الصفحة.'),
    ]);
  });

Widget _journals(OdooDiscuss api,int company)=>ToolPage(title:'الصناديق والبنوك',
  load:(_,cursor)async=>operationsPage(await _call(api,company,MobileAction.operationsJournals,
    {if(cursor!=null)'before_id':cursor}),company,cursor),
  content:(s,d)=>s.rows(records(d['rows']),(state,row)=>_entry(_text(row,'name'),
    row['type']=='cash'?'دفتر نقدي':'دفتر بنكي',row['type']=='cash'?Icons.payments_outlined:Icons.account_balance_outlined,
    ()=>state.open(cashWorkspace(api,company,row['id'] as int,_text(row,'name'),row['type']=='cash',
      LedgerPage(api,company,'cash',journal:row['id'] as int,journalName:_text(row,'name'))))),
    next:d['next_before_id'],empty:'لا توجد دفاتر نقد أو بنك بحساب سيولة محدد.'));

class LedgerPage extends StatefulWidget {
  final OdooDiscuss api;
  final int company;
  final String kind;
  final int? journal;
  final String? journalName;
  const LedgerPage(this.api,this.company,this.kind,{super.key,this.journal,this.journalName});
  @override
  State<LedgerPage> createState()=>_LedgerPageState();
}
class _LedgerPageState extends State<LedgerPage>{
  late String start,end,appliedStart,appliedEnd;
  int generation=0;
  @override
  void initState(){
    super.initState();
    final now=DateTime.now();
    start=appliedStart=statementDate(DateTime(now.year,now.month,1));
    end=appliedEnd=statementDate(now);
  }
  String get title=>widget.journalName??(widget.kind=='income'?'الإيرادات':'المصروفات');
  @override
  Widget build(BuildContext context)=>ToolPage(key:ValueKey(generation),title:title,search:'وصف الحركة أو اسم الطرف',
    header:(s)=>ReportPeriodControls(start:start,end:end,busy:s.busy,label:'عرض الحركات',
      onChanged:(a,b)=>setState((){start=a;end=b;}),
      onLoad:()=>setState((){appliedStart=start;appliedEnd=end;generation++;})),
    load:(query,cursor)async {
      final data=operationsPage(await _call(widget.api,widget.company,MobileAction.operationsLedger,{
        'kind':widget.kind,'start':appliedStart,'end':appliedEnd,'query':query,
        if(widget.journal!=null)'journal':widget.journal,if(cursor!=null)'before_id':cursor,
      }),widget.company,cursor,kind:widget.kind);
      if(data['start']!=appliedStart||data['end']!=appliedEnd)throw const FormatException();
      return data;
    },
    content:(s,d){
      final currency=_text(d,'currency'),debit=_value(d,'debit'),credit=_value(d,'credit');
      final cash=widget.kind=='cash',income=widget.kind=='income';
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        ScreenSection('إجمالي النتائج',detail:'من ${d['start']} إلى ${d['end']} · ${d['count']} حركة'),
        if(start!=appliedStart||end!=appliedEnd)const ScreenNotice('تم تعديل الفترة؛ اضغط عرض الحركات لتحديث النتائج.'),
        Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          _metric(cash?'وارد':'مدين', '${amount(debit)} $currency'),
          _metric(cash?'صادر':'دائن', '${amount(credit)} $currency'),
          const Divider(),
          Text(cash?'صافي حركة الفترة':income?'صافي الإيراد':'صافي المصروف'),
          Text('${amount(income?credit-debit:debit-credit)} $currency',style:Theme.of(s.context).textTheme.headlineSmall),
        ]))),
        ScreenNotice(cash?'الحركات المرحّلة لهذا الدفتر وحساب السيولة فقط. صافي الفترة ليس الرصيد الختامي أو الجرد النقدي.':
          'البيانات من قيود أودو المرحّلة بعملة الشركة، وليست إثبات تحصيل أو دفع نقدي.'),
        s.rows(records(d['rows']),(state,row)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(_text(row,'name'),style:Theme.of(state.context).textTheme.titleSmall),
          Text('${_text(row,'reference')} · ${_text(row,'date')} · ${_text(row,'partner')}'),
          Text(_text(row,'account'),style:Theme.of(state.context).textTheme.bodySmall),
          _metric(cash?'وارد':'مدين','${amount(_value(row,'debit'))} $currency'),
          _metric(cash?'صادر':'دائن','${amount(_value(row,'credit'))} $currency'),
        ]),next:d['next_before_id'],empty:'لا توجد حركات مرحّلة مطابقة.'),
      ]);
    });
}

class SalesOperationsReport extends StatefulWidget {
  final OdooDiscuss api;
  final int company;
  const SalesOperationsReport(this.api,this.company,{super.key});
  @override
  State<SalesOperationsReport> createState()=>_SalesOperationsReportState();
}
class _SalesOperationsReportState extends State<SalesOperationsReport>{
  late String start,end,appliedStart,appliedEnd;
  int generation=0;
  @override
  void initState(){
    super.initState();
    final now=DateTime.now();
    start=appliedStart=statementDate(DateTime(now.year,now.month,1));
    end=appliedEnd=statementDate(now);
  }
  @override
  Widget build(BuildContext context)=>ToolPage(key:ValueKey(generation),title:'تقرير المبيعات',
    header:(s)=>ReportPeriodControls(start:start,end:end,busy:s.busy,label:'عرض التقرير',
      onChanged:(a,b)=>setState((){start=a;end=b;}),onLoad:()=>setState((){appliedStart=start;appliedEnd=end;generation++;})),
    load:(_,cursor)async{
      final data=await _call(widget.api,widget.company,MobileAction.operationsSalesReport,{'start':appliedStart,'end':appliedEnd});
      if(data is! Map||data['company_id']!=widget.company||data['start']!=appliedStart||data['end']!=appliedEnd||
         data['rows'] is! List)throw const FormatException();
      return data;
    },
    content:(s,d)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      ScreenSection('الفواتير المرحّلة',detail:'من ${d['start']} إلى ${d['end']}'),
      if(start!=appliedStart||end!=appliedEnd)const ScreenNotice('اضغط عرض التقرير لتطبيق الفترة الجديدة.'),
      const ScreenNotice('كل عملة مستقلة. المبالغ من الفواتير والإشعارات الدائنة المرحّلة، وليست تحصيلات نقدية أو أرباحًا.'),
      s.rows(records(d['rows']),(state,row){
        final currency=_text(row,'currency'),sales=_value(row,'sales'),refunds=_value(row,'refunds');
        return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(currency,style:Theme.of(state.context).textTheme.titleMedium),
          const SizedBox(height:6),
          Text('صافي المبيعات شامل الضريبة'),
          Text('${amount(sales-refunds)} $currency',style:Theme.of(state.context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.bold)),
          _metric('المبيعات','${amount(sales)} $currency'),
          _metric('الإشعارات الدائنة','${amount(refunds)} $currency'),
          _metric('الصافي قبل الضريبة','${amount(_value(row,'sales_untaxed')-_value(row,'refunds_untaxed'))} $currency'),
          _metric('عدد الفواتير',amount(_value(row,'invoices'))),
          _metric('عدد الإشعارات الدائنة',amount(_value(row,'refund_count'))),
          if(sales>0&&refunds>=0)...[
            const SizedBox(height:8),const Text('نسبة الإشعارات الدائنة إلى المبيعات'),
            LinearProgressIndicator(value:(refunds/sales).clamp(0.0,1.0).toDouble()),
            Text('${(refunds/sales*100).toStringAsFixed(1)}%'),
          ],
        ]);
      },empty:'لا توجد فواتير مرحّلة في هذه الفترة.'),
    ]));
}

Widget _metric(String name,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:4),
  child:Row(children:[Expanded(child:Text(name)),Flexible(child:Text(value,textAlign:TextAlign.end,
    style:const TextStyle(fontWeight:FontWeight.w700)))]));
