import 'whatsapp_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../chat/odoo_discuss.dart' show ChatFailure, OdooDiscuss;
import 'account_layout.dart';
import 'phone_identity.dart';

class IdentityPage extends StatefulWidget {
  final PhoneIdentityFlow flow;
  final OdooDiscuss? api;
  const IdentityPage({super.key,required this.flow,this.api});
  static Widget forApi(OdooDiscuss api)=>IdentityPage(flow:api.phoneIdentity(), api:api);
  @override
  State<IdentityPage> createState()=>_IdentityPageState();
}
class _IdentityPageState extends State<IdentityPage> {
  final number=TextEditingController(), code=TextEditingController(), password=TextEditingController();
  String channel='whatsapp';
  String? notice;
  bool noticeIsError=true;
  bool busy=false,changing=false,success=false,resending=false;
  PhoneIdentityFlow get flow=>widget.flow;
  @override
  void initState(){super.initState();run(flow.refresh);}
  @override
  void dispose(){number.dispose();code.dispose();password.dispose();super.dispose();}
  Future<void> run(Future<void> Function() work,{bool completed=false})async{
    if(busy)return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){busy=true;notice=null;noticeIsError=true;success=false;});
    try{
      await work();
      if(!mounted)return;
      if(completed){changing=false;resending=false;number.clear();success=true;}
    }catch(e){
      if(mounted)notice=e is ChatFailure?e.message:'لم يتأكد الطلب. حدّث حالة الهوية.';
    }finally{
      if(mounted){password.clear();code.clear();setState(()=>busy=false);}
    }
  }
  @override
  Widget build(BuildContext context){
    final s=flow.snapshot;
    final showStart=s!=null&&(s.step==IdentityStep.ready&&(!s.verified||changing)||s.step==IdentityStep.code&&resending);
    return PopScope(canPop:!busy,child:AccountLayout(back:!busy,title:'حسابي وهويتي',
      detail:'هوية واحدة للأسرة والمتاجر والمشاريع. اربط رقمك بالحساب الحالي مرة واحدة فقط.',
      progress:busy?null:s?.step == IdentityStep.code ? 0.5 : s?.step == IdentityStep.confirm ? 0.85 : null,
      children:[
        if (widget.api != null && s != null && s.step == IdentityStep.ready)
          OutlinedButton.icon(icon: Icon(s.verified ? Icons.lock_outline : Icons.phone_outlined),
            label: Text(s.verified ? 'ضبط كلمة مرور الدخول' : 'ربط الحساب عبر واتساب'),
            onPressed: busy ? null : () async {
              final ok = await showDialog<bool>(context: context, barrierDismissible: false,
                builder: (_) => WhatsAppDialog(widget.api!, s.verified ? 'password' : 'link'));
              if (!mounted || ok != true) return;
              if (s.verified) {
                setState(() {noticeIsError=false;notice='حُفظت كلمة المرور. يمكنك الدخول بها أو برمز واتساب.';});
              } else {
                await run(flow.refresh);
              }
            }),
        if(busy)const LinearProgressIndicator(),
        if(notice!=null)AccountNotice(notice!,error:noticeIsError),
        if(success)const AccountNotice('تم توثيق رقم الجوال وحفظ هوية الحساب.',error:false),
        if(s!=null&&s.verified)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(
          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[Icon(Icons.verified_user,color:Theme.of(context).colorScheme.primary),
            const SizedBox(width:8),const Expanded(child:Text('حساب موثّق',style:TextStyle(fontWeight:FontWeight.bold)))]),
          const SizedBox(height:12),const Text('رقم المنصة'),
          Row(children:[Expanded(child:SelectableText(s.account!,textDirection:TextDirection.ltr,
            style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold))),
            IconButton(tooltip:'نسخ رقم المنصة',onPressed:()=>Clipboard.setData(ClipboardData(text:s.account!)),icon:const Icon(Icons.copy))]),
          const Text('رقم الجوال'),SelectableText(s.phone!,textDirection:TextDirection.ltr),
        ]))),
        if(s!=null&&showStart)...[
          if(!s.verified&&widget.api!=null)const Padding(padding:EdgeInsets.only(top:12,bottom:8),child:Text('التحقق عبر مزوّد الرسائل البديل',style:TextStyle(fontWeight:FontWeight.bold))),
          if(!s.verified)const AccountNotice('رقم الجوال غير موثق. أدخل رقمك الدولي وكلمة مرور حسابك الحالي.',error:false),
          TextField(controller:number,enabled:!busy,keyboardType:TextInputType.phone,textDirection:TextDirection.ltr,
            maxLength:30,decoration:const InputDecoration(labelText:'رقم الجوال مع مفتاح الدولة',hintText:'+967…',prefixIcon:Icon(Icons.phone_outlined))),
          const SizedBox(height:10),
          if(!s.verified)...[SecretField(password,label:'كلمة مرور حسابك الحالي',enabled:!busy),const SizedBox(height:12)],
          DropdownButtonFormField<String>(initialValue:channel,decoration:const InputDecoration(labelText:'استلام رمز التحقق'),
            items:const [DropdownMenuItem(value:'whatsapp',child:Text('واتساب')),
              DropdownMenuItem(value:'sms',child:Text('رسالة SMS'))],
            onChanged:busy?null:(v)=>setState(()=>channel=v!)),
          const SizedBox(height:16),
          if(s.verified)const Text('سيطلب أودو رمزًا للرقم الحالي أولًا، ثم رمزًا للرقم الجديد.'),
          FilledButton.icon(onPressed:busy?null:()=>run(()async{await flow.send(number.text,channel,password.text);resending=false;}),
            icon:const Icon(Icons.send_outlined),label:const Text('إرسال رمز التحقق')),
          if(changing||resending)TextButton(onPressed:busy?null:()=>setState((){changing=false;resending=false;}),child:const Text('إلغاء')),
        ],
        if(s!=null&&s.step==IdentityStep.ready&&s.verified&&!changing)
          OutlinedButton.icon(onPressed:busy?null:()=>setState(()=>changing=true),icon:const Icon(Icons.edit_outlined),label:const Text('تغيير رقم الجوال')),
        if(s?.step==IdentityStep.code&&!resending)...[
          const SizedBox(height:12),const Text('رمز التحقق المرسل إلى'),SelectableText(s!.destination!,textDirection:TextDirection.ltr),
          TextField(controller:code,enabled:!busy,keyboardType:TextInputType.number,textDirection:TextDirection.ltr,
            maxLength:10,autofillHints:const [AutofillHints.oneTimeCode],decoration:const InputDecoration(labelText:'رمز التحقق',prefixIcon:Icon(Icons.pin_outlined))),
          FilledButton(onPressed:busy?null:()=>run(()=>flow.verify(code.text)),child:const Text('تحقق')),
          TextButton(onPressed:busy?null:()=>setState((){resending=true;number.text=flow.target??'';}),child:const Text('طلب رمز جديد')),
        ],
        if(s?.step==IdentityStep.confirm)...[
          const SizedBox(height:12),
          Text(flow.canConfirm?'اعتماد الرقم الذي تحققت منه:':'هناك عملية تحقق سابقة. اعتمدها عبر صفحة حساب المنصة أو انتظر انتهاء صلاحيتها.'),
          if(flow.canConfirm)...[SelectableText(flow.target!,textDirection:TextDirection.ltr,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
            const Text('قد يطلب أودو تسجيل الدخول مجددًا بالرقم المعتمد بعد الحفظ.')],
          FilledButton.icon(onPressed:busy||!flow.canConfirm?null:()=>run(flow.finish,completed:true),
            icon:const Icon(Icons.verified_outlined),label:const Text('اعتماد رقم الجوال')),
        ],
        if(s!=null&&s.history.isNotEmpty)Card(child:ExpansionTile(title:const Text('سجل تغييرات رقم الجوال'),
          children:[for(final line in s.history)ListTile(dense:true,title:Text(line))])),
        const SizedBox(height:14),
        OutlinedButton.icon(onPressed:busy?null:()=>run(flow.refresh),icon:const Icon(Icons.refresh),label:const Text('تحديث حالة الهوية')),
        if(s!=null&&!s.verified)const Padding(padding:EdgeInsets.only(top:12),
          child:Text('إرسال الرمز يتطلب إعداد مزوّد التحقق في أودو. لا يتم توثيق حساب دون رمز صالح.')),
      ]));
  }
}
