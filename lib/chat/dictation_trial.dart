import 'package:flutter/material.dart';
import 'assistant_dictation.dart';
import 'assistant_intents.dart';
import 'discuss_screens.dart' show DiscussLogin;

/// Only shown in the separately installed test build. Never opens a real order.
class DictationTrial extends StatefulWidget {
  const DictationTrial({super.key});
  @override State<DictationTrial> createState()=>_DictationTrialState();
}

class _DictationTrialState extends State<DictationTrial> {
  static const example='أشتي كيلوين سكر وعلبتين تونة';
  final draft=TextEditingController(text:example);

  @override void dispose(){
    draft.dispose();
    super.dispose();
  }
  Future<void> speak()async{
    final text=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>const AssistantDictation()));
    if(!mounted||text==null)return;
    draft.value=TextEditingValue(text:text,selection:TextSelection.collapsed(offset:text.length));
  }
  @override Widget build(BuildContext context){
    final theme=Theme.of(context);
    return Scaffold(appBar:AppBar(title:const Text('متجري · نسخة التجربة')),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(18),children:[
        Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(
          borderRadius:BorderRadius.circular(24),gradient:const LinearGradient(
            begin:Alignment.topRight,end:Alignment.bottomLeft,colors:[Color(0xff103e42),Color(0xff087665)])),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Icon(Icons.shopping_basket_outlined,size:32,color:Color(0xffb7f5df)),
            const SizedBox(height:12),
            Text('جرّب قائمة المشتريات',style:theme.textTheme.headlineSmall?.copyWith(color:Colors.white,fontWeight:FontWeight.bold)),
            const SizedBox(height:8),
            const Text('عدّل المثال أو أمْلِ طلبك. هذه التجربة تعمل محليًا دون تسجيل دخول أو إرسال طلب.',style:TextStyle(color:Colors.white)),
          ])),
        const SizedBox(height:18),
        TextField(controller:draft,minLines:2,maxLines:4,maxLength:500,
          decoration:const InputDecoration(labelText:'مسودة المشتريات',hintText:example,counterText:'')),
        const SizedBox(height:10),
        FilledButton.icon(onPressed:speak,icon:const Icon(Icons.mic_none),label:const Text('جرّب الإملاء الصوتي')),
        TextButton(onPressed:()=>draft.text=example,child:const Text('استعادة المثال')),
        ValueListenableBuilder<TextEditingValue>(valueListenable:draft,builder:(context,value,_){
          final items=shoppingHints(value.text);
          if(items.isEmpty)return const Text('ابدأ بعبارة «أشتي» أو «أريد»، ثم اذكر الكمية واسم الصنف.');
          return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('الأصناف المقترحة',style:theme.textTheme.titleMedium),
            for(final item in items)Card(child:ListTile(
              leading:CircleAvatar(child:FittedBox(child:Text('${item.quantity}'))),
              title:Text(item.name),subtitle:Text(item.unit.isEmpty?'الوحدة غير محددة':item.unit))),
          ]);
        }),
        const Divider(height:32),
        OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const DiscussLogin())),
          icon:const Icon(Icons.login),label:const Text('دخول أودو')),
        const SizedBox(height:8),
        const Text('اتصل بقاعدة الاختبار لتجربة المساعد والكتالوج باستخدام حسابك.',textAlign:TextAlign.center),
      ])));
  }
}
