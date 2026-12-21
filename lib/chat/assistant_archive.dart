part of 'assistant_chat.dart';

/// Only user text, safe reply summaries, and plan labels leave the active view.
List<HistoryLine> _snapshot(List<AssistantTurn> turns){
  final result=<HistoryLine>[];
  for(final turn in turns){
    final question=turn.question,tool=turn.tool,plan=turn.plan,reply=turn.reply;
    if(question!=null){
      if(!question.startsWith('اخترت '))result.add((question:true,text:question));
      continue;
    }
    final text=tool!=null?'فتح أداة · ${merchantToolSpec(tool).label}':
      plan!=null?plan.steps.map((item)=>merchantToolSpec(item).label).join(' ← '):
      switch(reply?.kind){
        'balance'=>'تم عرض الرصيد. أعد السؤال للحصول على الرصيد الحالي.',
        'choose_account'=>'طلب اختيار حساب التاجر.',
        'help'||'notice'||'suggestion'||'saved'=>reply!.text,
        _=>'افتح الأداة لقراءة البيانات الحالية.',
      };
    if(text.isNotEmpty)result.add((question:false,text:text));
  }
  return result;
}

typedef _ArchiveResult=({SavedChat? resume,String? draft});

class _ArchivePage extends StatefulWidget {
  final AssistantHistory store;
  final List<HistoryLine> snapshot;
  final List<String> steps;
  final bool hasDraft;
  const _ArchivePage(this.store,this.snapshot,this.steps,this.hasDraft);
  @override State<_ArchivePage> createState()=>_ArchivePageState();
}

class _ArchivePageState extends State<_ArchivePage> with WidgetsBindingObserver {
  final search=TextEditingController(),title=TextEditingController();
  List<SavedChat>? chats;
  SavedChat? detail;
  bool saving=false,busy=false,hidden=false,confirmDelete=false,confirmResume=false,saved=false;
  String? error;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final first=widget.snapshot.where((line)=>line.question).firstOrNull?.text??'محادثتي';
    title.text=first.characters.take(48).toString();
    load();
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    title.dispose();search.dispose();
    super.dispose();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(!mounted||hidden||state==AppLifecycleState.resumed)return;
    setState(()=>hidden=true);
    final route=ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted&&route!=null&&route.isActive)Navigator.of(context).removeRoute(route);
    });
  }
  Future<void> load([void Function(List<SavedChat>)? edit])async{
    if(busy||hidden)return;
    setState((){busy=true;error=null;});
    try{
      final items=await (edit==null?widget.store.load():widget.store.change(edit));
      if(!mounted||hidden)return;
      items.sort((a,b)=>a.pinned==b.pinned?b.id.compareTo(a.id):a.pinned?-1:1);
      setState((){
        chats=items;
        if(saving){saving=false;saved=true;search.clear();}
        if(confirmDelete){detail=null;confirmDelete=false;}
      });
    }on HistoryFull{
      if(mounted)setState(()=>error='مساحة السجل ممتلئة أو المحادثة طويلة. لم تُحذف أي نسخة تلقائيًا.');
    }catch(_){
      if(mounted)setState(()=>error='تعذّر الوصول إلى الحفظ الآمن. راجع جلسة الدخول ثم أعد المحاولة.');
    }finally{if(mounted)setState(()=>busy=false);}
  }
  void back(){
    if(detail==null&&!saving){Navigator.pop(context);return;}
    setState((){detail=null;saving=false;confirmDelete=false;confirmResume=false;error=null;});
  }
  void save(){
    final name=title.text.trim();
    if(name.isEmpty||name.length>160){setState(()=>error='اكتب اسمًا قصيرًا للمحادثة.');return;}
    final chat=SavedChat(DateTime.now().millisecondsSinceEpoch,name,widget.snapshot,steps:widget.steps);
    load((items)=>items.add(chat));
  }
  void toggle(SavedChat item)=>load((items){
    final i=items.indexWhere((c)=>c.id==item.id);
    if(i>=0)items[i]=items[i].togglePin();
  });
  Widget preview(List<HistoryLine> lines,{bool editable=false})=>Column(
    crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      for(final line in lines)
        if(line.question)_AssistantQuestion(line.text,editable&&!busy&&!widget.hasDraft?
          ()=>Navigator.pop<_ArchiveResult>(context,(resume:null,draft:line.text)):null)
        else Card(child:Padding(padding:const EdgeInsets.all(14),child:Text(line.text))),
    ]);
  Widget review(SavedChat item)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text(item.title,style:Theme.of(context).textTheme.titleLarge),
    const SizedBox(height:8),
    const Text('نسخة محفوظة على جهازك. تُقرأ بيانات المتجر من جديد عند فتح الأداة.'),
    if(confirmDelete||confirmResume)...[
      const SizedBox(height:12),
      Text(confirmDelete?'حذف النسخة المحفوظة نهائيًا؟':'استبدال المحادثة والمسودة الحاليتين بالنسخة المحفوظة؟'),
      FilledButton(onPressed:busy?null:(){
        if(confirmDelete){load((items)=>items.removeWhere((c)=>c.id==item.id));return;}
        Navigator.pop<_ArchiveResult>(context,(resume:item,draft:null));
      },child:Text(confirmDelete?'تأكيد الحذف':'استبدال ومتابعة')),
      TextButton(onPressed:busy?null:()=>setState((){confirmDelete=false;confirmResume=false;}),child:const Text('إلغاء')),
    ]else Row(children:[
      Expanded(child:FilledButton.icon(icon:const Icon(Icons.forum_outlined),label:const Text('متابعة المحادثة'),
        onPressed:busy?null:(){
          if(widget.snapshot.isNotEmpty||widget.hasDraft){setState(()=>confirmResume=true);return;}
          Navigator.pop<_ArchiveResult>(context,(resume:item,draft:null));
        })),
      IconButton(tooltip:'حذف النسخة',onPressed:busy?null:()=>setState(()=>confirmDelete=true),icon:const Icon(Icons.delete_outline)),
    ]),
    if(widget.hasDraft)const Text('أفرغ مسودة الرسالة لاستخدام سؤال محفوظ.'),
    preview(item.lines,editable:!confirmResume&&!confirmDelete),
  ]);

  @override Widget build(BuildContext context){
    if(hidden)return const Scaffold(body:SizedBox.shrink());
    if(!widget.store.active())return Scaffold(appBar:AppBar(),body:const Center(child:Text('سجّل الدخول مجددًا لفتح المحفوظات.')));
    final query=simplifyArabic(search.text);
    final hits=chats?.where((chat)=>chat.matches(query)).toList()??[];
    final item=detail;
    final colors=Theme.of(context).colorScheme;
    return PopScope(canPop:item==null&&!saving,onPopInvokedWithResult:(popped,_){
      if(!popped&&!busy)back();
    },child:Scaffold(
      appBar:AppBar(leading:BackButton(onPressed:busy?(){}:back),
        title:Text(saving?'حفظ نسخة':item==null?'المحادثات المحفوظة':'عرض المحادثة')),
      body:SafeArea(child:ListView(key:ValueKey(saving?'save':item?.id.toString()??'list'),
        padding:const EdgeInsets.all(16),children:[
          if(busy)const LinearProgressIndicator(),
          if(error!=null)Text(error!,style:TextStyle(color:colors.error)),
          if(chats==null&&!busy)OutlinedButton(onPressed:()=>load(),child:const Text('إعادة المحاولة')),
          if(saving)...[
            TextField(controller:title,enabled:!busy,maxLength:64,decoration:const InputDecoration(
              labelText:'اسم المحادثة',border:OutlineInputBorder())),
            const Text('راجع النص قبل الحفظ. قد تتضمن رسائلك معلومات خاصة. لن تُحفظ الأرصدة أو المستندات المعروضة.'),
            FilledButton.icon(onPressed:busy?null:save,icon:const Icon(Icons.lock_outline),label:const Text('حفظ على الجهاز')),
            preview(widget.snapshot),
          ]else if(item!=null)review(item)
          else if(chats!=null)...[
            Card(color:colors.primaryContainer,child:Padding(padding:const EdgeInsets.all(16),
              child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                Text('على هذا الجهاز · ${chats!.length} من ${AssistantHistory.limit}',style:Theme.of(context).textTheme.titleMedium),
                const SizedBox(height:6),
                Text(saved?'حُفظت نسخة المحادثة.':'الحفظ اختياري. مسح المحادثة الحالية يُبقي النسخ المحفوظة.'),
                if(widget.snapshot.isNotEmpty&&!saved)
                  FilledButton.icon(onPressed:busy?null:()=>setState((){saving=true;error=null;}),
                    icon:const Icon(Icons.bookmark_add_outlined),label:const Text('حفظ المحادثة الحالية')),
              ]))),
            const SizedBox(height:12),
            TextField(controller:search,onChanged:(_)=>setState((){}),decoration:const InputDecoration(
              prefixIcon:Icon(Icons.search),hintText:'ابحث في العناوين والرسائل',border:OutlineInputBorder())),
            const SizedBox(height:12),
            if(hits.isEmpty)Center(child:Text(chats!.isEmpty?'لا توجد محادثات محفوظة بعد.':'لا توجد نتائج مطابقة.')),
            for(final chat in hits)Card(child:ListTile(
              leading:IconButton(tooltip:chat.pinned?'إلغاء التثبيت':'تثبيت المحادثة',
                icon:Icon(chat.pinned?Icons.push_pin:Icons.push_pin_outlined,color:chat.pinned?colors.primary:null),
                onPressed:busy?null:()=>toggle(chat)),
              title:Text(chat.title,maxLines:2,overflow:TextOverflow.ellipsis),
              subtitle:Text('${DateTime.fromMillisecondsSinceEpoch(chat.id).toString().split(' ').first} · ${chat.lines.length} رسائل'),
              trailing:const Icon(Icons.chevron_left),
              onTap:busy?null:()=>setState((){detail=chat;error=null;}))),
          ],
        ]))));
  }
}
