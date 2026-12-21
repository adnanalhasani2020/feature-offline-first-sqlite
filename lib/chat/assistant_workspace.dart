part of 'assistant_chat.dart';

/// The provider can only suggest a registered tool. The user opens it.
MerchantAssistantTool? assistantSuggestion(String? name, AssistantService service) {
  for(final spec in assistantTools) {
    if(spec.tool.name==name && merchantToolSupported(service,spec.tool))return spec.tool;
  }
  return null;
}

class _AssistantWelcome extends StatelessWidget {
  final AssistantService service;
  final ValueChanged<String> onExample;
  final VoidCallback browse;
  const _AssistantWelcome({required this.service,required this.onExample,required this.browse});

  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context);
    final examples=<({IconData icon,String title,String example})>[
      if(service is OdooDiscuss)
        (icon:Icons.checklist_rounded,title:'راجع مهام المتجر',example:'ملخص المتجر ثم طلبات العملاء ثم مديونيات العملاء'),
      if(merchantToolSupported(service,MerchantAssistantTool.invoices)&&merchantToolSupported(service,MerchantAssistantTool.payments))
        (icon:Icons.receipt_long_outlined,title:'راجع مشترياتك',example:'فواتيري ومدفوعاتي'),
      if(merchantToolSupported(service,MerchantAssistantTool.shopping))
        (icon:Icons.shopping_basket_outlined,title:'جهّز قائمة مشتريات',example:'أشتي ٢ كيلو سكر وثلاث حبات حليب'),
      (icon:Icons.account_balance_wallet_outlined,title:'اعرف رصيدك',example:'كم علي عند بقالة النور؟'),
      if(merchantToolSupported(service,MerchantAssistantTool.expiry))
        (icon:Icons.event_available_outlined,title:'راجع الصلاحية',example:'ما الأصناف التي قاربت على الانتهاء؟'),
    ];
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(
        borderRadius:BorderRadius.circular(24),gradient:const LinearGradient(
          begin:Alignment.topRight,end:Alignment.bottomLeft,colors:[Color(0xff103e42),Color(0xff087665)])),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Icon(Icons.forum_outlined,color:Color(0xffadf4d9),size:30),
          const SizedBox(height:14),
          Text('ما الذي تحتاجه اليوم؟',style:theme.textTheme.headlineSmall?.copyWith(color:Colors.white,fontWeight:FontWeight.bold)),
          const SizedBox(height:6),
          const Text('اكتب طلبك أو عدّل أحد الأمثلة قبل الإرسال.',style:TextStyle(color:Color(0xffdef8ef))),
        ])),
      const SizedBox(height:12),
      for(final item in examples)Card(child:ListTile(
        leading:CircleAvatar(backgroundColor:theme.colorScheme.secondaryContainer,
          child:Icon(item.icon,color:theme.colorScheme.onSecondaryContainer,size:21)),
        title:Text(item.title,style:const TextStyle(fontWeight:FontWeight.bold)),
        subtitle:Text(item.example),trailing:const Icon(Icons.north_west,size:18),
        onTap:()=>onExample(item.example))),
      const SizedBox(height:6),
      OutlinedButton.icon(onPressed:browse,icon:const Icon(Icons.grid_view_rounded),label:const Text('استعراض الأدوات')),
    ]);
  }
}

class _ToolPicker extends StatefulWidget {
  final AssistantService service;
  const _ToolPicker(this.service);
  @override State<_ToolPicker> createState()=>_ToolPickerState();
}
class _ToolPickerState extends State<_ToolPicker>{
  String query='';
  @override Widget build(BuildContext context){
    final hits=assistantTools.where((item)=>merchantToolSupported(widget.service,item.tool)&&
      [item.label,item.title,...item.aliases].any((v)=>simplifyArabic(v).contains(query))).toList();
    return SafeArea(child:Padding(padding:EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(context).bottom),
      child:FractionallySizedBox(heightFactor:.85,child:Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(16,8,16,6),child:TextField(maxLength:60,
          decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'ابحث عن أداة أو مهمة',counterText:''),
          onChanged:(value)=>setState(()=>query=simplifyArabic(value)))),
        Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
          if(hits.isEmpty)const Center(child:Text('لم نجد أداة مطابقة.')),
          for(final group in assistantGroupLabels.entries)
            if(hits.any((item)=>item.group==group.key))...[
              Padding(padding:const EdgeInsetsDirectional.fromSTEB(10,12,10,5),
                child:Text(group.value,style:Theme.of(context).textTheme.titleMedium)),
              for(final item in hits.where((item)=>item.group==group.key))
                Card(child:ListTile(leading:Icon(item.icon),title:Text(item.label),
                  trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(context,item.tool))),
            ],
        ])),
      ]))));
  }
}

class _AssistantQuestion extends StatelessWidget {
  final String value;
  final VoidCallback? edit;
  const _AssistantQuestion(this.value,this.edit);
  @override Widget build(BuildContext context)=>Align(alignment:AlignmentDirectional.centerEnd,
    child:Container(margin:const EdgeInsets.symmetric(vertical:8),padding:const EdgeInsetsDirectional.fromSTEB(14,6,4,6),
      constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.83),
      decoration:BoxDecoration(color:Theme.of(context).colorScheme.primaryContainer,
        borderRadius:const BorderRadiusDirectional.only(topStart:Radius.circular(20),topEnd:Radius.circular(20),
          bottomStart:Radius.circular(20),bottomEnd:Radius.circular(5))),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        Flexible(child:Text(value,style:TextStyle(color:Theme.of(context).colorScheme.onPrimaryContainer))),
        IconButton(tooltip:'تعديل وإعادة استخدام',onPressed:edit,icon:const Icon(Icons.edit_outlined,size:18)),
      ])));
}

class _HouseholdCard extends StatelessWidget {
  final OdooDiscuss api;
  final MerchantAssistantTool tool;
  const _HouseholdCard({required this.api,required this.tool});
  @override Widget build(BuildContext context) {
    final spec=merchantToolSpec(tool);
    final actions=switch(tool) {
      MerchantAssistantTool.family => <String,Widget Function()>{'فتح أسرتي':()=>familyPage(api)},
      MerchantAssistantTool.credit => <String,Widget Function()>{'مراجعة حدود المتاجر':()=>creditAccounts(api)},
      MerchantAssistantTool.stores => <String,Widget Function()>{
        'البحث عن متجر':()=>storeDirectory(api),'متابعة طلباتي':()=>accountRequests(api)},
      _ => const <String,Widget Function()>{},
    };
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[Icon(spec.icon,color:Theme.of(context).colorScheme.primary),
          const SizedBox(width:8),Expanded(child:Text(spec.title,style:Theme.of(context).textTheme.titleMedium))]),
        const SizedBox(height:8),
        for(final action in actions.entries)FilledButton.tonalIcon(
          onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>action.value())),
          icon:const Icon(Icons.arrow_forward),label:Text(action.key)),
      ])));
  }
}
