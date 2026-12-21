part of 'assistant_chat.dart';

/// A plan tracks navigation only. It never records an order/payment as completed.
class AssistantPlan {
  final List<MerchantAssistantTool> steps;
  final Set<MerchantAssistantTool> opened = {};
  final bool external;
  AssistantPlan._(Iterable<MerchantAssistantTool> items,{this.external=false})
      : steps=List.unmodifiable(items);
  MerchantAssistantTool? after(MerchantAssistantTool? current){
    final position=current==null?-1:steps.indexOf(current);
    if(position>=0&&position+1<steps.length)return steps[position+1];
    return next;
  }
  MerchantAssistantTool? get next=>steps.where((item)=>!opened.contains(item)).firstOrNull;
}

AssistantPlan? suggestedPlan(String? input,AssistantService service) {
  if(input==null || input.length>120)return null;
  final keys=input.split(',');
  if(keys.length<2||keys.length>4)return null;
  final result=<MerchantAssistantTool>{};
  for(final key in keys){
    final tool=assistantSuggestion(key.trim(),service);
    if(tool==null||!result.add(tool))return null;
  }
  return AssistantPlan._(result,external:true);
}

MerchantAssistantTool? _matchTask(String text) {
  final normal=simplifyArabic(text);
  final direct=merchantAssistantTool(normal);
  if(direct!=null)return direct;
  final stripped=normal.replaceFirst(RegExp(r'^(?:اشتي|اريد|اعرض لي|افتح لي|وريني|هات لي|شوف لي|اعرض|افتح)\s+'),'');
  return merchantAssistantTool(stripped)??const {
    'المخزون':MerchantAssistantTool.stock,'الصلاحية':MerchantAssistantTool.expiry,
    'الفواتير':MerchantAssistantTool.invoices,'المدفوعات':MerchantAssistantTool.payments,
    'الارباح':MerchantAssistantTool.profitSummary,'ديون العملاء':MerchantAssistantTool.receivables,
    'الطلبات':MerchantAssistantTool.orders,'كشف حساب':MerchantAssistantTool.statement,
  }[stripped];
}

/// Only recognize a complete list of known tasks. Never drop an unknown clause.
AssistantPlan? localAssistantPlan(String text,AssistantService service) {
  final normal=simplifyArabic(text);
  if(normal.isEmpty||normal.length>500||merchantAssistantTool(normal)!=null)return null;
  final preset=const {
    'راجع حساباتي':['فواتيري','مدفوعاتي','كشف الحساب'],
    'راجع البضاعة':['إدارة المخزون','صلاحية المنتجات','إدارة الأصناف'],
    'راجع متجري':['ملخص المتجر','طلبات العملاء','مديونيات العملاء','الأرباح والخسائر'],
  }[normal];
  // Keep compound labels such as الأرباح والخسائر intact.
  final parts=preset??normal.replaceAll('الارباح والخسائر','صافي الارباح')
      .split(RegExp(r'\s*[,،؛]+\s*(?:ثم\s+|و\s*)?|\s+(?:ثم|وبعدها|بعدين|وبعدين)\s+|\s+و\s*'));
  if(parts.length<2||parts.length>4)return null;
  final tools=<MerchantAssistantTool>{};
  for(final part in parts){
    final tool=_matchTask(part);
    if(tool==null||!merchantToolSupported(service,tool))return null;
    tools.add(tool);
  }
  return tools.length<2?null:AssistantPlan._(tools);
}

class _PlanCard extends StatelessWidget {
  final AssistantPlan plan;
  final ValueChanged<MerchantAssistantTool>? open;
  const _PlanCard(this.plan,this.open);
  @override Widget build(BuildContext context){
    final theme=Theme.of(context);
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(plan.external?'خطوات مقترحة من النموذج':'خطوات طلبك',style:theme.textTheme.titleLarge),
        const SizedBox(height:6),
        Text('فتحت ${plan.opened.length} من ${plan.steps.length} أدوات. كل عملية تحتاج تأكيدها داخل الأداة.'),
        const SizedBox(height:6),
        Text(plan.next==null?'فتحت كل الأدوات. يمكنك الرجوع لأي خطوة.':'اكتب «التالي» أو اختر خطوة من القائمة.',
          style:theme.textTheme.bodySmall),
        const SizedBox(height:10),
        LinearProgressIndicator(value:plan.opened.length/plan.steps.length,minHeight:5,
          borderRadius:BorderRadius.circular(6)),
        const SizedBox(height:8),
        for(final item in plan.steps)ListTile(
          contentPadding:EdgeInsets.zero,leading:CircleAvatar(
            backgroundColor:theme.colorScheme.secondaryContainer,
            child:Icon(merchantToolSpec(item).icon,color:theme.colorScheme.onSecondaryContainer,size:20)),
          title:Text(merchantToolSpec(item).label),subtitle:Text(plan.opened.contains(item)?'فُتحت · عرض مجددًا':'فتح الأداة'),
          trailing:const Icon(Icons.chevron_left),onTap:open==null?null:()=>open!(item)),
      ])));
  }
}

class _PlanBar extends StatelessWidget {
  final AssistantPlan plan;
  final MerchantAssistantTool? current;
  final VoidCallback show,close;
  final ValueChanged<MerchantAssistantTool> open;
  const _PlanBar(this.plan,this.current,this.show,this.close,this.open);
  @override Widget build(BuildContext context){
    final next=plan.after(current);
    return Material(color:Theme.of(context).colorScheme.surfaceContainerLow,child:Row(children:[
      TextButton(onPressed:show,child:Text('الخطوات ${plan.opened.length}/${plan.steps.length}')),
      if(next!=null)Expanded(child:TextButton(onPressed:()=>open(next),child:Text(
        'التالي · ${merchantToolSpec(next).label}',overflow:TextOverflow.ellipsis)))
      else const Spacer(),
      IconButton(tooltip:'إخفاء شريط الخطوات',onPressed:close,icon:const Icon(Icons.close,size:19)),
    ]));
  }
}
