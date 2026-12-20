import 'package:flutter/material.dart';
import '../chat/mobile_tools.dart' show ToolPage, ToolState, amount;
import 'store_setup.dart';

const _titles={
  SetupKind.categories:'مجموعات الأصناف', SetupKind.units:'الوحدات والعبوات',
  SetupKind.suppliers:'الموردون', SetupKind.currencies:'العملات وأسعار الصرف',
  SetupKind.journals:'الصناديق والبنوك', SetupKind.staff:'الموظفون والصلاحيات',
  SetupKind.opening:'الأرصدة الافتتاحية', SetupKind.products:'تغيير مجموعة الصنف',
};

Widget preparationPage(StoreSetup setup, StoreProfile store, SetupKind kind,
    {SetupRecord? category}) => ToolPage(
  title:_titles[kind]!,search:'بحث بالاسم',
  load:(query,cursor)=>setup.records(kind,query,cursor??0),
  content:(state,raw){
    final page=raw as SetupRecords;
    final canAdd=page.manager&&[SetupKind.categories,SetupKind.units,SetupKind.suppliers,SetupKind.journals].contains(kind);
    Future<void> form({SetupRecord? item,SetupRecord? parent}) async {
      final currencies=kind==SetupKind.journals&&item==null?await _currencies(state,setup):null;
      if(!state.mounted||(kind==SetupKind.journals&&item==null&&currencies==null))return;
      final result=await showDialog<_Draft>(context:state.context,builder:(_)=>
        _RecordDialog(kind:kind,item:item,parent:parent,currencies:currencies??[],currency:store.currency));
      if(result==null||!state.mounted)return;
      Future<void> save() => switch(kind){
        SetupKind.categories=>setup.createCategory(result.name,parent:parent?.id),
        SetupKind.units=>setup.createUnit(result.name,reference:parent?.id,factor:result.number),
        SetupKind.suppliers=>item==null?setup.createSupplier(result.name,result.phone,result.city,result.email):
          setup.updateSupplier(item,result.name,result.phone,result.city,result.email),
        SetupKind.journals=>item==null?setup.createJournal(result.name,result.code,result.type,result.currency):
          setup.renameJournal(item,result.name),
        SetupKind.currencies=>setup.addRate(item!.id,result.date,result.number),
        SetupKind.opening=>setup.addOpeningBalance(item!,result.number),
        _=>Future<void>.error(const FormatException()),
      };
      final detail=switch(kind){
        SetupKind.units=>'الوحدة مشتركة في قاعدة أودو. ${parent==null?"وحدة أساسية جديدة":"${result.number} من ${parent.name} لكل ${result.name}"}',
        SetupKind.journals=>item==null?'سينشئ أودو اليومية وحساب السيولة دون تسجيل دفعة.':'سيُحدّث اسم اليومية فقط.',
        SetupKind.currencies=>'1 ${item!.name} = ${result.number} ${store.currency} · ${result.date}',
        SetupKind.opening=>'${item!.name} · ${result.number.abs()} ${store.currency} · ${result.number>0?"مدين":"دائن"}\nسيحدّث أودو مسودة القيد الافتتاحي ويوازنها آليًا. لا يُرحّل القيد.',
        _=>result.name,
      };
      await state.run('حفظ في أودو؟',detail,()async{await save();return 'تم التحقق من الحفظ في أودو.';});
    }
    Future<void> assign(SetupRecord item)async{
      if(category==null)return;
      await state.run('تغيير مجموعة الصنف؟','${item.name} ← ${category.name}\nقد تتغير خصائص المحاسبة وتقييم المخزون وفق إعدادات المجموعة.',
        ()async{await setup.assignCategory(item,category.id);return 'تم تحديث مجموعة الصنف.';});
    }
    Widget action(String title,IconData icon,VoidCallback tap)=>TextButton.icon(onPressed:tap,
      icon:Icon(icon,size:19),label:Text(title));
    final openingStatus=switch(page.openingState){
      'new'=>'لم ينشأ قيد افتتاحي','draft'=>'قيد افتتاحي مسودة','posted'=>'قيد مرحّل',_=>'راجع حالة القيد في أودو'};
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      _Banner(title:category?.name??store.text('name'),detail:switch(kind){
        SetupKind.categories=>'أنشئ مجموعات وفرّعها واربط الأصناف بها.',
        SetupKind.units=>'وحدات أودو ومعاملات التحويل. الوحدات مشتركة في قاعدة البيانات.',
        SetupKind.suppliers=>'موردو هذه المنشأة.',
        SetupKind.currencies=>'عملة المنشأة ${store.currency}. السعر هو قيمة وحدة أجنبية بعملة المنشأة.',
        SetupKind.journals=>'اليوميات وطرق الدفع. خصائص الربط البنكي من أودو.',
        SetupKind.staff=>'تفويض إدارة حسابات متجري لموظفي هذه المنشأة.',
        SetupKind.opening=>'بداية المحاسبة · ${page.openingDate.isEmpty?"غير محددة":page.openingDate}\n$openingStatus',
        SetupKind.products=>'اختر صنفًا لتعيين المجموعة.',
      }),
      if(kind==SetupKind.opening)const Padding(padding:EdgeInsets.all(8),
        child:Text('إضافة الأرصدة البسيطة الجديدة. أرصدة العملاء والموردين والقيود السابقة والترحيل تراجع في أودو مع المحاسب.')),
      if(kind==SetupKind.staff)const Padding(padding:EdgeInsets.all(8),
        child:Text('إنشاء المستخدمين الموثقين وصلاحيات التطبيقات العامة من إدارة أودو.')),
      if(canAdd)Padding(padding:const EdgeInsets.symmetric(vertical:10),child:FilledButton.icon(
        icon:const Icon(Icons.add),label:Text(switch(kind){
          SetupKind.categories=>'إضافة مجموعة رئيسية',SetupKind.units=>'إضافة وحدة أساسية',
          SetupKind.suppliers=>'إضافة مورد',_=>'إضافة صندوق أو بنك'}),
        onPressed:()=>form())),
      if(page.items.isEmpty)Padding(padding:const EdgeInsets.all(14),child:Text(kind==SetupKind.journals?'لا توجد يوميات مطابقة.':'لا توجد سجلات مطابقة.')),
      for(final item in page.items) _RecordCard(
        name:item.name,icon:switch(kind){
          SetupKind.categories=>Icons.folder_open_outlined,SetupKind.units=>Icons.straighten_outlined,
          SetupKind.suppliers=>Icons.local_shipping_outlined,SetupKind.currencies=>Icons.currency_exchange,
          SetupKind.journals=>item.text('type')=='cash'?Icons.payments_outlined:Icons.account_balance_outlined,
          SetupKind.staff=>Icons.person_outline,SetupKind.opening=>Icons.account_balance_wallet_outlined,
          _=>Icons.inventory_2_outlined,
        },
        detail:switch(kind){
          SetupKind.categories=>[item.text('complete_name'),item.related('company_id')==null?'مشتركة':'خاصة بالمتجر'].join(' · '),
          SetupKind.units=>item.related('relative_uom_id')==null?
            (item.flag('active')?'وحدة أساسية':'غير نشطة'):
            '${amount(item.number("relative_factor"))} من ${item.relation("relative_uom_id")} ${item.flag("active")?"":"· غير نشطة"}',
          SetupKind.suppliers=>[item.text('phone'),item.text('city'),item.text('email')].where((x)=>x.isNotEmpty).join(' · '),
          SetupKind.currencies=>[item.text('full_name'),item.flag('active')?'نشطة':'غير نشطة',
            if(item.flag('active')&&item.name!=store.currency&&item.text('rate_date').isNotEmpty)
              '1 ${item.name} = ${item.number("inverse_rate")} ${store.currency} · ${item.text("rate_date")}'].join('\n'),
          SetupKind.journals=>'${journalTypes[item.text("type")]} · ${item.text("code")} · ${item.relation("currency_id").isEmpty?store.currency:item.relation("currency_id")}\nطرق القبض ${item.ids("inbound_payment_method_line_ids").length} · الصرف ${item.ids("outbound_payment_method_line_ids").length}',
          SetupKind.staff=>[item.text('login'),item.text('role')=='group_system'?'مسؤول إعدادات':'موظف داخلي',
            page.accountManagers.contains(item.id)?'مدير حسابات متجري':'دون تفويض الحسابات',
            if(item.ids('company_ids').length>1)'عدة منشآت'].join(' · '),
          SetupKind.opening=>'${item.text("code")} · ${amount(item.number("opening_balance").abs())} ${store.currency} ${item.number("opening_balance")<0?"دائن":"مدين"}',
          SetupKind.products=>item.relation('categ_id'),
        },
        actions:[
          if(page.manager&&kind==SetupKind.categories)...[
            action('مجموعة فرعية',Icons.create_new_folder_outlined,()=>form(parent:item)),
            action('ربط أصناف',Icons.link,()=>state.open(preparationPage(setup,store,SetupKind.products,category:item))),
          ],
          if(page.manager&&kind==SetupKind.units&&item.flag('active'))
            action('إضافة عبوة مرتبطة',Icons.add_box_outlined,()=>form(parent:item)),
          if(page.manager&&[SetupKind.suppliers,SetupKind.journals].contains(kind))
            action('تعديل',Icons.edit_outlined,()=>form(item:item)),
          if(kind==SetupKind.currencies&&page.canActivate&&!item.flag('active'))
            action('تنشيط',Icons.check_circle_outline,()=>state.run('تنشيط ${item.name}؟',
              'سيتم تفعيل العملة على مستوى قاعدة أودو.',()async{await setup.activateCurrency(item.id);return 'تم تنشيط العملة.';})),
          if(kind==SetupKind.currencies&&page.manager&&item.flag('active')&&item.name!=store.currency)
            action('سعر بتاريخ جديد',Icons.currency_exchange,()=>form(item:item)),
          if(kind==SetupKind.staff&&page.manager&&item.id!=setup.user&&item.text('role')!='group_system'&&
            item.ids('company_ids').length==1&&item.related('company_id')==setup.company)
            action(page.accountManagers.contains(item.id)?'إلغاء تفويض الحسابات':'تفويض إدارة الحسابات',
              Icons.manage_accounts_outlined,()=>state.run('تحديث التفويض؟',
                '${item.name} · إدارة طلبات الحسابات والعلاقات التجارية لهذا المتجر.',()async{
                  await setup.setAccountManager(item.id,!page.accountManagers.contains(item.id));return 'تم تحديث التفويض.';})),
          if(kind==SetupKind.opening&&page.manager&&['new','draft'].contains(page.openingState)&&canAddOpening(item))
            action('رصيد افتتاحي',Icons.add_circle_outline,()=>form(item:item)),
          if(kind==SetupKind.products&&category!=null&&page.manager)
            action('تعيين المجموعة',Icons.check_circle_outline,()=>assign(item)),
        ]),
      if(page.next!=null)OutlinedButton(onPressed:()=>state.reload(cursor:page.next),child:const Text('الصفحة التالية')),
    ]);
  });

Future<List<SetupRecord>?> _currencies(ToolState state,StoreSetup setup) async {
  try{return await setup.activeCurrencies();}
  catch(_){
    if(state.mounted)ScaffoldMessenger.of(state.context).showSnackBar(const SnackBar(content:Text('تعذّر تحميل العملات النشطة.')));
    return null;
  }
}

class _Banner extends StatelessWidget{
  final String title,detail;
  const _Banner({required this.title,required this.detail});
  @override
  Widget build(BuildContext context)=>Container(
    padding:const EdgeInsets.all(16),margin:const EdgeInsets.only(top:8,bottom:8),
    decoration:BoxDecoration(borderRadius:BorderRadius.circular(18),
      gradient:const LinearGradient(colors:[Color(0xff103e42),Color(0xff09695d)])),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:Theme.of(context).textTheme.titleLarge?.copyWith(color:Colors.white,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),Text(detail,style:const TextStyle(color:Color(0xffd8eee8),height:1.5)),
    ]));
}
class _RecordCard extends StatelessWidget{
  final String name,detail;
  final IconData icon;
  final List<Widget> actions;
  const _RecordCard({required this.name,required this.detail,required this.icon,required this.actions});
  @override
  Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(
    crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        CircleAvatar(backgroundColor:const Color(0xffe4f3ed),child:Icon(icon,color:const Color(0xff146b5e))),
        const SizedBox(width:12),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(name,style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w700)),
          if(detail.isNotEmpty)Text(detail,style:Theme.of(context).textTheme.bodySmall),
        ])),
      ]),
      if(actions.isNotEmpty)...[const SizedBox(height:6),Wrap(spacing:6,runSpacing:2,children:actions)],
    ])));
}

class _Draft {
  String name='',phone='',city='',email='',code='',type='cash',date='';
  int? currency;
  num number=1;
}
class _RecordDialog extends StatefulWidget {
  final SetupKind kind;
  final SetupRecord? item,parent;
  final List<SetupRecord> currencies;
  final String currency;
  const _RecordDialog({required this.kind,this.item,this.parent,required this.currencies,required this.currency});
  @override
  State<_RecordDialog> createState()=>_RecordDialogState();
}
class _RecordDialogState extends State<_RecordDialog>{
  final keyForm=GlobalKey<FormState>();
  final draft=_Draft();
  bool credit=false;
  late DateTime date=DateTime.now();
  @override
  void initState(){
    super.initState();
    final item=widget.item;
    if(item!=null){
      draft.name=item.name;
      if(widget.kind==SetupKind.suppliers){
        draft.phone=item.text('phone');draft.city=item.text('city');draft.email=item.text('email');
      }
    }
  }
  String dateText(DateTime v)=>'${v.year.toString().padLeft(4,"0")}-${v.month.toString().padLeft(2,"0")}-${v.day.toString().padLeft(2,"0")}';
  num? numeric(String? input){
    var value=(input??'').trim().replaceAll('٫','.').replaceAll('٬','');
    for(var i=0;i<10;i++){value=value.replaceAll('٠١٢٣٤٥٦٧٨٩'[i],'$i').replaceAll('۰۱۲۳۴۵۶۷۸۹'[i],'$i');}
    final n=num.tryParse(value);
    return n!=null&&n.isFinite&&n>0?n:null;
  }
  Widget field(String label,String initial,void Function(String) change,{bool required=false,TextInputType? keyboard,int limit=150})=>
    Padding(padding:const EdgeInsets.only(bottom:12),child:TextFormField(initialValue:initial,maxLength:limit,
      keyboardType:keyboard,decoration:InputDecoration(labelText:label,counterText:''),
      validator:(v)=>required&&(v??'').trim().isEmpty?'هذا الحقل مطلوب':null,onChanged:change));
  Widget number(String label)=>Padding(padding:const EdgeInsets.only(bottom:12),child:TextFormField(
    keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:label),
    validator:(v)=>numeric(v)==null?'أدخل رقمًا موجبًا':null,onSaved:(v)=>draft.number=numeric(v)!));
  @override
  Widget build(BuildContext context){
    final kind=widget.kind;
    final special=kind==SetupKind.currencies||kind==SetupKind.opening;
    return AlertDialog(scrollable:true,title:Text(special?widget.item!.name:widget.item==null?'إضافة سجل':'تعديل السجل'),
      content:Form(key:keyForm,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(!special)field('الاسم',draft.name,(v)=>draft.name=v,required:true),
        if(widget.parent!=null)Padding(padding:const EdgeInsets.only(bottom:12),child:Text('المرجع · ${widget.parent!.name}')),
        if(kind==SetupKind.units&&widget.parent!=null)number('عدد الوحدات المرجعية في العبوة'),
        if(kind==SetupKind.suppliers)...[
          field('رقم الهاتف',draft.phone,(v)=>draft.phone=v,keyboard:TextInputType.phone),
          field('المدينة',draft.city,(v)=>draft.city=v),
          field('البريد',draft.email,(v)=>draft.email=v,keyboard:TextInputType.emailAddress),
        ],
        if(kind==SetupKind.journals&&widget.item==null)...[
          field('رمز اليومية (حتى 5 أحرف)',draft.code,(v)=>draft.code=v,required:true,limit:5),
          DropdownButtonFormField<String>(initialValue:draft.type,isExpanded:true,
            decoration:const InputDecoration(labelText:'النوع'),
            items:const [DropdownMenuItem(value:'cash',child:Text('صندوق نقدي')),DropdownMenuItem(value:'bank',child:Text('بنك'))],
            onChanged:(v)=>draft.type=v??'cash'),
          const SizedBox(height:12),
          DropdownButtonFormField<int>(initialValue:0,isExpanded:true,decoration:const InputDecoration(labelText:'العملة'),
            items:[DropdownMenuItem(value:0,child:Text('عملة المنشأة · ${widget.currency}')),
              for(final c in widget.currencies)if(c.name!=widget.currency)DropdownMenuItem(value:c.id,child:Text(c.name))],
            onChanged:(v)=>draft.currency=v==0?null:v),
        ],
        if(kind==SetupKind.currencies)...[
          OutlinedButton.icon(onPressed:()async{
            final selected=await showDatePicker(context:context,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));
            if(mounted&&selected!=null)setState(()=>date=selected);
          },icon:const Icon(Icons.event),label:Text(dateText(date))),
          const SizedBox(height:10),number('قيمة 1 ${widget.item!.name} بـ ${widget.currency}'),
        ],
        if(kind==SetupKind.opening)...[
          number('المبلغ · ${widget.currency}'),
          SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(credit?'دائن':'مدين'),value:credit,onChanged:(v)=>setState(()=>credit=v)),
        ],
      ])),actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
        FilledButton(onPressed:(){
          if(!keyForm.currentState!.validate())return;
          keyForm.currentState!.save();
          draft.date=dateText(date);
          if(kind==SetupKind.opening&&credit)draft.number=-draft.number;
          Navigator.pop(context,draft);
        },child:const Text('مراجعة')),
      ]);
  }
}
