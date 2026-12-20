import 'package:flutter/material.dart';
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
  final VoidCallback? onLogout,onDirectory;
  final Widget Function()? setup;
  const ToolPage({super.key,required this.title,required this.load,required this.content,this.search,this.onLogout,this.onDirectory,this.setup});
  @override
  State<ToolPage> createState()=>ToolState();
}

class ToolState extends State<ToolPage> with WidgetsBindingObserver {
  bool active=true,busy=false,uncertain=false;
  int epoch=0;
  String query='';
  String? notice;
  DateTime? updated;
  dynamic data;
  @override
  void initState(){super.initState(); WidgetsBinding.instance.addObserver(this);reload();}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);epoch++;super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    active=state==AppLifecycleState.resumed;
    if(!active){epoch++;setState((){busy=false;data=null;});}
    else{reload();}
  }
  Future<void> reload({int? cursor,String? term,String? message}) async {
    if(!mounted||!active||busy)return;
    final token=++epoch;
    if(term!=null)query=term;
    setState((){busy=true;notice=message;data=null;});
    try{
      final result=await widget.load(query,cursor);
      if(!mounted||token!=epoch)return;
      if(result==null)throw const FormatException();
      setState((){data=result;uncertain=false;updated=DateTime.now();});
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
      await reload(message:message);
    }catch(_){
      if(mounted&&token==epoch)setState((){
        busy=false;data=null;
        notice='لم يتأكد الإجراء. حدّث البيانات وراجع الحالة قبل أي محاولة أخرى.';
      });
    }
  }
  Future<void> open(Widget page)async{
    if(!mounted||busy)return;
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>page));
    if(mounted)await reload();
  }
  Widget rows(List<Map> items,EntryBuilder build,{dynamic next,String empty='لا توجد نتائج.'})=>
    Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      if(items.isEmpty)Padding(padding:const EdgeInsets.all(18),child:Text(empty)),
      for(final item in items)Card(child:Padding(padding:const EdgeInsets.all(12),child:build(this,item))),
      if(next is int)OutlinedButton(onPressed:()=>reload(cursor:next),child:const Text('الصفحة التالية')),
    ]);
  @override
  Widget build(BuildContext context){
    Widget? body;
    if(data!=null){
      try{body=widget.content(this,data);}catch(_){body=const Text('لم تصل البيانات بالشكل المتوقع. حدّث الإضافة.');}
    }
    return Scaffold(appBar:AppBar(title:Text(widget.title),actions:[
      if(widget.onLogout!=null)IconButton(tooltip:'خروج',icon:const Icon(Icons.logout),onPressed:widget.onLogout),
      IconButton(tooltip:'تحديث',onPressed:busy?null:()=>reload(),icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(14),children:[
        if(widget.onDirectory!=null)FilledButton.icon(onPressed:widget.onDirectory,icon:const Icon(Icons.people_outline),
          label:const Text('عملائي ومتاجري')),
        if(widget.setup!=null)OutlinedButton.icon(
          onPressed:busy?null:()=>open(widget.setup!()),icon:const Icon(Icons.tune),
          label:const Text('تجهيز المتجر')),
        if(widget.search!=null)TextField(enabled:!busy,maxLength:100,textInputAction:TextInputAction.search,
          decoration:InputDecoration(labelText:widget.search,prefixIcon:const Icon(Icons.search),counterText:''),
          onSubmitted:(text)=>reload(term:text.trim())),
        if(busy)const LinearProgressIndicator(),
        if(updated!=null)Text('آخر تحديث محلي · ${TimeOfDay.fromDateTime(updated!).format(context)}',
          style:Theme.of(context).textTheme.bodySmall),
        if(busy&&uncertain)const Text('بانتظار نتيجة الخادم…'),
        if(notice!=null)Padding(padding:const EdgeInsets.all(12),child:Text(notice!)),
        if(!busy&&data==null)OutlinedButton(onPressed:()=>reload(),child:const Text('تحديث الحالة')),
        AbsorbPointer(absorbing:busy||uncertain,child:body??const SizedBox.shrink()),
      ])));
  }
}

Widget info(String title,String detail,{List<Widget> actions=const []})=>Column(
  crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w700)),
    if(detail.isNotEmpty)Text(detail),
    if(actions.isNotEmpty)Wrap(spacing:8,runSpacing:4,children:actions),
  ]);

Widget option(String text,VoidCallback action)=>OutlinedButton(onPressed:action,child:Text(text));

String amount(num n){
  final parts=formatOdooQuantity(n).split('.');
  parts[0]=parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'),(m)=>',');
  return parts.join('.');
}
