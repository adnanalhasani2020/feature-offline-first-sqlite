part of 'assistant_chat.dart';

/// Local navigation only. No free text can choose a merchant or approve a write.
class _FollowUp {
  final MerchantAssistantTool? tool;
  final String? notice;
  final bool sameAccount;
  const _FollowUp.open(this.tool,{this.sameAccount=false}):notice=null;
  const _FollowUp.notice(this.notice):tool=null,sameAccount=false;
  const _FollowUp.overview():tool=null,notice=null,sameAccount=false;
}

_FollowUp? _followUp(String input,AssistantPlan? plan,MerchantAssistantTool? current){
  final text=simplifyArabic(input);
  const missing=_FollowUp.notice('لا توجد خطوات نشطة. اكتب مهمتين مثل «فواتيري ومدفوعاتي».');
  if(const {'الخطوات','اعرض الخطوات','وين وصلت','ايش باقي','ايش باقي من الخطوات','ارجع للخطوات'}.contains(text)){
    return plan==null?missing:const _FollowUp.overview();
  }
  if(const {'التالي','التالية','الخطوة التالية','الخطوه التاليه','بعدها','واصل','كمل'}.contains(text)){
    if(plan==null)return missing;
    final next=plan.after(current);
    return next==null?const _FollowUp.overview():_FollowUp.open(next);
  }
  if(const {'السابق','السابقة','الخطوة السابقة','ارجع خطوة','ارجع خطوه'}.contains(text)){
    if(plan==null)return missing;
    final index=current==null?-1:plan.steps.indexOf(current);
    if(index<0)return const _FollowUp.overview();
    if(index==0)return const _FollowUp.notice('أنت في أول خطوة.');
    return _FollowUp.open(plan.steps[index-1]);
  }
  final step=RegExp(r'^(?:افتح |ارجع الي )?(?:الخطوة|الخطوه|خطوة|خطوه) (\d+|الاولي|الثانية|الثانيه|الثالثة|الثالثه|الرابعة|الرابعه|الاخيرة)$').firstMatch(text);
  if(step!=null){
    if(plan==null)return missing;
    final number=step.group(1)!;
    final index=switch(number){
      'الاولي'=>1,'الثانية'||'الثانيه'=>2,'الثالثة'||'الثالثه'=>3,
      'الرابعة'||'الرابعه'=>4,'الاخيرة'=>plan.steps.length,
      _=>int.tryParse(number)??0,
    };
    if(index<1||index>plan.steps.length)return _FollowUp.notice('اختر خطوة من 1 إلى ${plan.steps.length}.');
    return _FollowUp.open(plan.steps[index-1]);
  }
  final suffix=RegExp(r' (?:عند نفس التاجر|لنفس التاجر|لنفس المتجر|لنفس الحساب|عنده)$');
  final same=suffix.hasMatch(text);
  var task=text.replaceFirst(suffix,'');
  final back=RegExp(r'^(?:ارجع|رجعني|عود) (?:الي |لـ?)(.+)$').firstMatch(task);
  if(back!=null){
    task=back.group(1)!;
    if(task.startsWith('ل'))task='ا$task';
  }else if(task.startsWith('و')){
    task=task.substring(1).trim();
  }else if(!same){
    return null;
  }
  final tool=_matchTask(task);
  if(tool==null||same&&!isAccountTool(tool))return null;
  return _FollowUp.open(tool,sameAccount:same);
}

/// A hint is matched against fresh authorized rows and never opens a report.
typedef AssistantAccountHint=({int id,String name,int? company});
bool _matchesAccount(AssistantAccountHint hint,MerchantChatAccount row)=>
  hint.id==row.id&&hint.name==row.name&&(hint.company==null||hint.company==row.companyId);

class _BalanceActions extends StatelessWidget {
  final AssistantService service;
  final ValueChanged<String> open;
  const _BalanceActions(this.service,this.open);
  @override Widget build(BuildContext context)=>Wrap(spacing:6,children:[
    for(final tool in const [MerchantAssistantTool.statement,MerchantAssistantTool.invoices,MerchantAssistantTool.payments])
      if(merchantToolSupported(service,tool))ActionChip(
        avatar:Icon(merchantToolSpec(tool).icon,size:17),
        label:Text(merchantToolSpec(tool).label),
        onPressed:()=>open('${merchantToolSpec(tool).label} لنفس التاجر')),
  ]);
}
