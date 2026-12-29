import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'odoo_discuss.dart';
import 'remote_catalog_panel.dart' show formatOdooQuantity;

typedef Params = Map<String,dynamic>;
typedef EntryBuilder = Widget Function(ToolState state, Map row);

List<Map> records(dynamic data) {
  if (data is! List || data.any((x)=>x is! Map)) throw const FormatException();
  return data.cast<Map>();
}

Future<bool> approve(BuildContext context, String title, String body) async =>
  await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
    scrollable:true,title:Text(title),content:Text(body),actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('تراجع')),
      FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد')),
    ])) ?? false;

Future<String?> ask(BuildContext context, String title, {String hint='',bool number=false}) async {
  String value='';
  return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
    scrollable:true,title:Text(title),content:TextField(autofocus:true,maxLength:100,
      keyboardType:number?const TextInputType.numberWithOptions(decimal:true):TextInputType.text,
      decoration:InputDecoration(hintText:hint),onChanged:(s)=>value=s.trim()),
    actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),
      FilledButton(onPressed:(){if(value.isNotEmpty) Navigator.pop(ctx,value);},child:const Text('متابعة'))]));
}

class ToolPage extends StatefulWidget {
  final String title;
  final Future<dynamic> Function(String query,int? cursor) load;
  final Widget Function(ToolState state,dynamic value) content;
  final String? search;
  final VoidCallback? onLogout;
  final bool embedded;
  final Widget Function(ToolState)? header;
  const ToolPage({super.key,required this.title,required this.load,required this.content,this.search,this.onLogout,this.header,this.embedded=false});
  @override
  State<ToolPage> createState()=>ToolState();
}

class ToolState extends State<ToolPage> with WidgetsBindingObserver {
  bool active=true,busy=false,uncertain=false;
  bool _opening=false;
  int epoch=0;
  String query='';
  final searchController=TextEditingController();
  final scrollController=ScrollController();
  final List<int?> previousPages=[];
  int? currentCursor;
  String? notice;
  DateTime? updated;
  dynamic data;
  @override
  void initState(){super.initState(); WidgetsBinding.instance.addObserver(this);reload();}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);epoch++;searchController.dispose();scrollController.dispose();super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    active=state==AppLifecycleState.resumed;
    if(!active){epoch++;setState((){busy=false;data=null;});}
    else if(!_opening){refreshPage();}
  }
  Future<void> refreshPage()=>reload(cursor:currentCursor,keepPosition:true);
  Future<void> reload({int? cursor,String? term,String? message,bool previous=false,bool keepPosition=false}) async {
    if(!mounted||!active||busy)return;
    final token=++epoch;
    final offset=keepPosition&&scrollController.hasClients?scrollController.offset:0.0;
    if(term!=null)query=term;
    final target=previous&&previousPages.isNotEmpty?previousPages.last:cursor;
    final reset=term!=null||(!previous&&cursor==null&&!keepPosition);
    if(reset){previousPages.clear();currentCursor=null;}
    setState((){busy=true;notice=message;data=null;});
    try{
      final result=await widget.load(query,target);
      if(!mounted||token!=epoch)return;
      if(result==null)throw const FormatException();
      setState((){
        if(previous&&previousPages.isNotEmpty){previousPages.removeLast();}
        else if(!reset&&target!=null&&target!=currentCursor){previousPages.add(currentCursor);}
        currentCursor=target;data=result;uncertain=false;updated=DateTime.now();
      });
      if(keepPosition||term!=null||cursor!=null||previous)WidgetsBinding.instance.addPostFrameCallback((_){
        if(mounted&&token==epoch&&scrollController.hasClients){
          final max=scrollController.position.maxScrollExtent;
          scrollController.jumpTo(offset.clamp(0.0,max).toDouble());
        }
      });
    }catch(e){
      if(mounted&&token==epoch)setState(()=>notice=e is ChatFailure?e.message:'تعذّر تحديث البيانات. تحقق من الاتصال والصلاحيات وتفعيل الإضافة.');
    }finally{if(mounted&&token==epoch)setState(()=>busy=false);}
  }
  Future<void> run(String title,String body,Future<String> Function() submit)async{
    if(!mounted||!active||busy||uncertain)return;
    final token=epoch;
    if(!await approve(context,title,body)||!mounted||token!=epoch||busy||!active)return;
    setState((){busy=true;notice=null;uncertain=true;});
    try{
      final message=await submit();
      if(!mounted||token!=epoch)return;
      setState((){busy=false;uncertain=false;});
      await reload(cursor:currentCursor,message:message,keepPosition:true);
    }catch(_){
      if(mounted&&token==epoch)setState((){
        busy=false;data=null;
        notice='لم يتأكد الإجراء. حدّث البيانات وراجع الحالة قبل أي محاولة أخرى.';
      });
    }
  }
  Future<void> open(Widget page)async{
    if(!mounted||busy||uncertain||!active||_opening)return;
    _opening=true;
    try{
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>page));
    }finally{_opening=false;}
    if(mounted)await refreshPage();
  }
  Widget rows(List<Map> items,EntryBuilder build,{dynamic next,String empty='لا توجد نتائج.'})=>
    Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      if(items.isEmpty)ScreenEmpty(empty,icon:widget.search==null?Icons.inbox_outlined:Icons.search_off),
      for(final item in items)Card(margin:const EdgeInsets.only(bottom:8),child:Padding(padding:const EdgeInsets.all(12),child:build(this,item))),
      if(items.isNotEmpty||next is int||previousPages.isNotEmpty)
        Padding(padding:const EdgeInsets.only(top:4,bottom:6),child:Text(
          'صفحة ${previousPages.length+1} · ${items.length} نتيجة في هذه الصفحة',
          textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall)),
      if(next is int)OutlinedButton.icon(onPressed:busy||uncertain?null:()=>reload(cursor:next),icon:const Icon(Icons.chevron_left),label:const Text('الصفحة التالية')),
    ]);
  @override
  Widget build(BuildContext context){
    Widget? body;
    if(data!=null){
      try{body=widget.content(this,data);}catch(_){body=const ScreenNotice('لم تصل البيانات بالشكل المتوقع. حدّث الإضافة.',error:true);}
    }
    return Scaffold(appBar:widget.embedded ? null : AppBar(title:Text(widget.title,maxLines:1,overflow:TextOverflow.ellipsis),actions:[
      if(widget.onLogout!=null)IconButton(tooltip:'خروج',icon:const Icon(Icons.logout),onPressed:widget.onLogout),
      IconButton(tooltip:'تحديث',onPressed:busy?null:refreshPage,icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:RefreshIndicator(onRefresh:refreshPage,child:ListView(
        controller:scrollController,physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.fromLTRB(12,10,12,24),children:[
        if(widget.header!=null)widget.header!(this),
        if(widget.search!=null)Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(
          controller:searchController,enabled:!busy,maxLength:100,textInputAction:TextInputAction.search,
          onChanged:(_)=>setState((){}),
          decoration:InputDecoration(labelText:widget.search,counterText:'',
            prefixIcon:IconButton(tooltip:'بحث',icon:const Icon(Icons.search),onPressed:busy?null:()=>reload(term:searchController.text.trim())),
            suffixIcon:searchController.text.isEmpty?null:IconButton(tooltip:'مسح البحث',icon:const Icon(Icons.close),
              onPressed:busy?null:(){searchController.clear();reload(term:'');})),
          onSubmitted:(text)=>reload(term:text.trim()))),
        if(widget.search!=null&&!busy&&data!=null&&(query.isNotEmpty||searchController.text.trim()!=query))
          Padding(padding:const EdgeInsets.only(bottom:6),child:Text(
            searchController.text.trim()!=query?'اضغط بحث لتطبيق النص الجديد.':query.isEmpty?'':'نتائج البحث عن: $query',
            style:Theme.of(context).textTheme.bodySmall)),
        if(busy)const Padding(padding:EdgeInsets.symmetric(vertical:8),child:LinearProgressIndicator()),
        if(updated!=null&&widget.header==null&&!busy&&data!=null)Padding(padding:const EdgeInsets.only(bottom:8),child:Row(children:[
          const Icon(Icons.sync,size:14),const SizedBox(width:5),
          Expanded(child:Text('آخر تحديث · ${TimeOfDay.fromDateTime(updated!).format(context)}',style:Theme.of(context).textTheme.bodySmall)),
          if(currentCursor!=null||previousPages.isNotEmpty)Text('صفحة ${previousPages.length+1}',style:Theme.of(context).textTheme.labelSmall),
        ])),
        if(busy&&uncertain)const ScreenNotice('بانتظار نتيجة الخادم…'),
        if(notice!=null)ScreenNotice(notice!,error:!busy&&data==null),
        if(!busy&&data==null)OutlinedButton.icon(onPressed:refreshPage,icon:const Icon(Icons.refresh),label:const Text('تحديث الحالة')),
        if(previousPages.isNotEmpty&&!busy&&data!=null)Align(alignment:AlignmentDirectional.centerStart,
          child:OutlinedButton.icon(onPressed:uncertain?null:()=>reload(previous:true),
            icon:const Icon(Icons.chevron_right),label:const Text('الصفحة السابقة'))),
        AbsorbPointer(absorbing:busy||uncertain,child:body??const SizedBox.shrink()),
      ]))));
  }
}

Widget info(String title,String detail,{List<Widget> actions=const []})=>Column(
  crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text(title,style:const TextStyle(fontSize:15,fontWeight:FontWeight.w800)),
    if(detail.isNotEmpty)Padding(padding:const EdgeInsets.only(top:4),child:Text(detail,style:const TextStyle(fontSize:13,height:1.4))),
    if(actions.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Wrap(spacing:6,runSpacing:4,children:actions)),
  ]);

Widget option(String text,VoidCallback action)=>OutlinedButton(onPressed:action,
  style:OutlinedButton.styleFrom(minimumSize:const Size(0,42),padding:const EdgeInsets.symmetric(horizontal:12)),child:Text(text));

String amount(num n){
  final parts=formatOdooQuantity(n).split('.');
  parts[0]=parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'),(m)=>',');
  return parts.join('.');
}
