part of 'assistant_chat.dart';

/// The provider can only suggest a registered tool. The user opens it.
MerchantAssistantTool? assistantSuggestion(String? name, AssistantService service) {
  for(final spec in assistantTools) {
    if(spec.tool.name==name && merchantToolSupported(service,spec.tool))return spec.tool;
  }
  return null;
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
