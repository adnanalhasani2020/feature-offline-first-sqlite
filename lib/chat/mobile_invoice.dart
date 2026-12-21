import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'assistant_dictation.dart';
import 'odoo_discuss.dart';

class MobileInvoice extends StatefulWidget {
  final OdooDiscuss api;
  const MobileInvoice(this.api,{super.key});
  @override State<MobileInvoice> createState()=>_InvoiceState();
}

class _InvoiceState extends State<MobileInvoice>{
  final items=<Map>[], cart=<Map>[], clients=<Map>[];
  final input=TextEditingController(), discount=TextEditingController(), note=TextEditingController();
  Map? customer;
  String category='الكل', currency='', filter='الأحدث', search='', invoice='جديدة';
  int? company;
  bool busy=false;
  Map<String,dynamic>? pending;
  num get subtotal=>cart.fold<num>(0,(s,l)=>s+(l['gift']==true?0:l['qty']*l['price'] as num));
  num get net=>subtotal-(num.tryParse(discount.text)??0);
  String money(num n){
    final parts=n.toStringAsFixed(2).split('.');
    parts[0]=parts.first.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'),(m)=>'${m[1]},');
    return parts.join('.');
  }
  void message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  @override void initState(){super.initState();load();}
  @override void dispose(){camera?.dispose();listScroll.dispose();input.dispose();discount.dispose();note.dispose();super.dispose();}
  Future<void> load()async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      for(final people in [false,true]){
        final target=people?clients:items;
        target.clear();
        while(mounted){
          final page=await widget.api.saleList(customers:people,after:target.isEmpty?0:target.last['id']);
          company??=page['company'];
          if(company!=page['company'])throw const ChatFailure('تغير المتجر، أعد فتح الشاشة');
          currency=page['currency'];
          target.addAll((page['rows'] as List).cast<Map>());
          if(page['more']!=true)break;
        }
      }
    }catch(e){message('تعذر تحميل بيانات أودو: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<bool> confirm(String title,String body,String yes)async=>
    await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(title),content:Text(body),actions:[
      TextButton(onPressed:()=>Navigator.pop(c),child:const Text('تراجع')),
      FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(yes))]))??false;
  Future<void> chooseCustomer()async{
    String q='';
    final result=await showDialog<Map>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update){
      final rows=clients.where((p)=>normalize(p['name']).contains(normalize(q))||p['id'].toString().contains(q)).toList();
      return AlertDialog(title:const Text('اختر العميل'),content:SizedBox(width:330,height:350,child:Column(children:[
        TextField(decoration:const InputDecoration(hintText:'بحث بالاسم'),onChanged:(v)=>update(()=>q=v)),
        Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i)=>ListTile(tileColor:const Color(0xfff5f5f5),leading:const CircleAvatar(child:Icon(Icons.person_outline)),title:Text(rows[i]['name']),
          subtitle:Text('رقم العميل: ${rows[i]["id"]}'),onTap:()=>Navigator.pop(c,rows[i]))))
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('إلغاء'))]);
    }));
    if(mounted&&result!=null)setState(()=>customer=result);
  }
  Future<void> edit(Map p,{Map? old,int quantity=1})async{
    if(p['stock']!=null&&p['stock']<=0&&old==null){
      await soldOut();return;
    }
    final units=(p['units'] as List).cast<Map>();
    Map unit=units.firstWhere((u)=>u['id']==old?['unit'],orElse:()=>units.first);
    bool gift=old?['gift']==true;
    num qty=old?['qty']??quantity;
    final qtyInput=TextEditingController(text:qty.toString());
    await showDialog<void>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update){
      void change(num n)=>update((){qty=n;qtyInput.text=n.toString();});
      final used=cart.where((l)=>l['id']==p['id']&&l!=old).fold<num>(0,(s,l)=>s+(l['qty']*l['factor'] as num));
      final valid=qty.isFinite&&qty>0&&(p['stock']==null||used+qty*unit['factor']<=p['stock']);
      return AlertDialog(scrollable:true,title:Text('تعديل: ${p["name"]}',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),content:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('اختر الوحدة:',style:TextStyle(color:Colors.grey)),
        Wrap(spacing:6,runSpacing:6,children:[for(final u in units)InkWell(onTap:(){unit=u;change(1);},
          child:AnimatedContainer(duration:const Duration(milliseconds:150),padding:const EdgeInsets.all(10),
            decoration:BoxDecoration(color:u==unit?const Color(0xffe3f2fd):const Color(0xfff5f5f5),borderRadius:BorderRadius.circular(10),
              border:Border.all(color:u==unit?blue:const Color(0xffe0e0e0),width:1.5)),
            child:Column(mainAxisSize:MainAxisSize.min,children:[Text(u['name']),Text(money(u['price']),style:const TextStyle(color:green,fontWeight:FontWeight.bold))])))]),
        Row(children:[IconButton.filled(style:IconButton.styleFrom(backgroundColor:red),onPressed:qty>1?()=>change(qty-1):null,icon:const Icon(Icons.remove)),
          Expanded(child:TextField(controller:qtyInput,textAlign:TextAlign.center,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            onChanged:(v)=>update(()=>qty=num.tryParse(v)??0))),
          IconButton.filled(style:IconButton.styleFrom(backgroundColor:blue),onPressed:()=>change(qty+1),icon:const Icon(Icons.add))]),
        TextButton(onPressed:()=>update(()=>gift=!gift),child:Text(gift?'تراجع عن الهدية':'هدية مجانية')),
        if(!valid)const Text('الكمية غير متاحة')
      ]),actions:[
        if(old!=null)FilledButton(style:FilledButton.styleFrom(backgroundColor:red),onPressed:(){setState((){shown.remove(old);cart.remove(old);});Navigator.pop(c);},child:const Text('حذف')),
        FilledButton(style:FilledButton.styleFrom(backgroundColor:green),onPressed:!valid?null:(){
          final line=<String,dynamic>{'id':p['id'],'unit':unit['id'],'price':unit['price'],'factor':unit['factor'],'qty':qty,'gift':gift,'product':p,'label':unit['name']};
          setState((){if(old==null){cart.insert(0,line);}else{shown.remove(old);shown.add(line);cart[cart.indexOf(old)]=line;}});
          Navigator.pop(c);
        },child:Text('حفظ الإجمالي: ${money(gift?0:qty*unit["price"])}'))
      ]);
    }));
  }
  Future<void> save()async{
    if(pending==null){
      if(customer==null||cart.isEmpty){message('اختر العميل وأضف صنفاً');return;}
      final d=discount.text.isEmpty?0:num.tryParse(discount.text);
      if(d==null||!d.isFinite||d<0||d>subtotal){message('راجع الخصم');return;}

      num paid=0;
      bool partial=false;
      const labels={'cash':'💵 دفع نقدي (كاش)','credit':'📝 دفع آجل (دين)','partial':'💳 دفع جزئي (مقدم وآجل)'};
      final selected=await showDialog<String>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update){
        Widget choice(String key,Color color,Color bg,Color ink)=>Padding(padding:const EdgeInsets.only(bottom:10),
          child:OutlinedButton(style:OutlinedButton.styleFrom(backgroundColor:bg,foregroundColor:ink,side:BorderSide(color:color,width:1.4),
            minimumSize:const Size.fromHeight(54),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),
            onPressed:(){
              if(key=='partial'){update((){partial=!partial;paid=0;});}
              else{Navigator.pop(c,key);}
            },child:Text(labels[key]!,style:const TextStyle(fontWeight:FontWeight.bold))));
        return AlertDialog(scrollable:true,backgroundColor:Colors.white,title:const Text('اختر طريقة الدفع',textAlign:TextAlign.center),
          content:SizedBox(width:320,child:Column(mainAxisSize:MainAxisSize.min,children:[
            choice('cash',green,const Color(0xffe8f5e9),const Color(0xff2e7d32)),
            choice('credit',Colors.orange,const Color(0xfffff3e0),const Color(0xffe65100)),
            choice('partial',blue,const Color(0xffe3f2fd),const Color(0xff1565c0)),
            AnimatedSize(duration:const Duration(milliseconds:250),child:!partial?const SizedBox.shrink():Column(children:[
              TextField(keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(hintText:'المبلغ المدفوع الآن...'),
                onChanged:(v)=>update(()=>paid=num.tryParse(v)??0)),
              Text('المتبقي آجل: ${money(net-paid)}',style:const TextStyle(color:red)),
              button('حفظ وتأكيد',blue,paid>0&&paid<net?()=>Navigator.pop(c,'partial'):null)
            ])),
            TextButton(onPressed:()=>Navigator.pop(c),child:const Text('إلغاء'))
          ])));
      }));
      if(selected==null||!mounted)return;
      final method=selected;
      if(method!='partial')paid=0;
      final ok=await showGeneralDialog<bool>(context:context,barrierDismissible:true,barrierLabel:'تراجع',
        transitionDuration:const Duration(milliseconds:400),
        transitionBuilder:(c,a,_,child)=>Opacity(opacity:a.value,child:Transform.scale(scale:.5+.5*bounce(a.value,1.5),child:child)),
        pageBuilder:(c,_,__)=>AlertDialog(scrollable:true,backgroundColor:const Color(0xff1e2022),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(22),side:const BorderSide(color:Colors.indigo,width:2)),
          title:const Column(children:[Text('📋✨',style:TextStyle(fontSize:44)),Text('مراجعة واعتماد الفاتورة',textAlign:TextAlign.center,style:TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.bold))]),
          content:Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xff2b2e31),borderRadius:BorderRadius.circular(14)),
            child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('👤 الفاتورة للشخص: ${customer!["name"]}',style:const TextStyle(color:Color(0xffb0bec5))),
              Text('💰 صافي القيمة قبل الضرائب: ${money(net)} $currency',style:const TextStyle(color:Color(0xff81c784),fontSize:17)),
              Text(labels[selected]!,style:TextStyle(color:selected=='cash'?const Color(0xffffd54f):const Color(0xffff8a65))),
              if(selected=='partial')Text('المقدم ${money(paid)} · المتبقي ${money(net-paid)}',style:const TextStyle(color:Colors.white)),
              const Text('مسودة في أودو فقط، دون قبض أو ترحيل.',style:TextStyle(color:Colors.white))
            ])),actions:[button('تراجع 🚫',const Color(0xffc62828),()=>Navigator.pop(c)),button('حفظ مسودة ⚡',Colors.indigo,()=>Navigator.pop(c,true))]));
      if(ok!=true||!mounted)return;
      final random=Random.secure();
      pending={'company':company,'customer':customer!['id'],'method':method,'paid':paid,'discount':d,'note':note.text,
        'token':List.generate(16,(_)=>random.nextInt(256).toRadixString(16).padLeft(2,'0')).join(),
        'lines':[for(final l in cart){for(final k in ['id','unit','price','qty','gift'])k:l[k]}]};
    }
    setState(()=>busy=true);
    try{
      final result=await widget.api.saleDraft(pending!);
      if(!mounted)return;
      invoice='#${result["id"]}';
      message('حُفظت مسودة $invoice · إجمالي أودو ${result["total"]} $currency');
      pending=null;shown.clear();startPoint=null;cart.clear();status="";discount.clear();note.clear();customer=null;
    }catch(e){message('تحقق من المسودات قبل إعادة المحاولة بنفس الرقم. $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> ai()async{
    final text=input.text.trim();
    if(text.isEmpty||!await confirm('Gemini','إرسال هذا النص فقط إلى Google؟ قد تنطبق رسوم.\n$text','إرسال')||!mounted)return;
    setState((){busy=true;mode=1;status='جاري تحليل الطلب وإضافة الأصناف...';});
    try{
      final rows=await widget.api.gemini(text,shopping:true);
      if(rows is! List)throw const ChatFailure('تعذر تحليل الطلب');
      final missing=<String>[];
      for(final row in rows){
        if(!mounted)return;
        final name=normalize(row['name']);
        final qty=row['qty'];
        final found=items.where((p)=>normalize(p['name']).contains(name)).toList();
        if(name.isEmpty||found.length!=1||qty is! num||!qty.isFinite||qty<=0||!addOne(found.single,null,qty)){
          missing.add(row['name'].toString());
        }
      }
      if(mounted)setState((){
        status=missing.isEmpty?'اكتملت المراجعة، تحقق من السلة قبل الحفظ':'تحتاج تحديداً: ${missing.join("، ")}';
        input.clear();search='';mode=1;
      });
    }catch(e){status='تعذر تحليل الطلب';message(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }
  bool scanning=false, torch=false;
  MobileScannerController? camera;
  DateTime lastRead=DateTime.fromMillisecondsSinceEpoch(0);
  String previous='',status='';
  void scan(){
    FocusScope.of(context).unfocus();
    setState((){
      scanning=!scanning;
      torch=false;
      if(scanning){
        previous='';
        camera=MobileScannerController();
      }else{
        final old=camera;
        camera=null;
        WidgetsBinding.instance.addPostFrameCallback((_){old?.dispose();});
      }
    });
  }
  Widget scanner(){
    final ctrl=camera!;
    return Stack(fit:StackFit.expand,children:[
      MobileScanner(controller:ctrl,onDetect:(capture){
        if(!mounted||!scanning||camera!=ctrl||busy||pending!=null||ModalRoute.of(context)?.isCurrent!=true)return;
        final code=capture.barcodes.firstOrNull?.rawValue?.trim();
        if(code==null||code.isEmpty)return;
        final now=DateTime.now();
        if(previous==code&&now.difference(lastRead).inMilliseconds<2000)return;
        previous=code;lastRead=now;
        final hits=items.where((p)=>p['barcode']==code).toList();
        if(hits.length==1){addOne(hits.single);}else{message('لم أجد صنفاً وحيداً بهذا الباركود');}
      }),
      Align(alignment:Alignment.bottomCenter,child:FittedBox(fit:BoxFit.scaleDown,child:Row(mainAxisSize:MainAxisSize.min,children:[
        button('تبديل 🔄',blue,()async{await ctrl.switchCamera();if(mounted)setState(()=>torch=false);}),
        button(torch?'إطفاء 🔌':'الفلاش 💡',torch?Colors.orange:green,()async{await ctrl.toggleTorch();if(mounted)setState(()=>torch=!torch);}),
        button('إغلاق ✖',red,scan)
      ])))
    ]);
  }
  Widget photo(Map p){
    final img=p['image'];
    final fallback=Icon(Icons.hide_image_rounded,size:34,color:p['stock']==0?Colors.red:Colors.teal);
    if(img is! String||img.isEmpty)return fallback;
    return Image.memory(base64Decode(img),width:46,height:42,fit:BoxFit.cover,
        errorBuilder:(_,error,stack)=>fallback);
  }
  final basketKey=GlobalKey();
  final listScroll=ScrollController();
  final shown=<Map>{};
  int mode=0, pulse=0;
  Map? tapped;
  Offset? startPoint;
  String flight='';
  static const blue=Color(0xff2196f3), red=Color(0xffe53935),green=Color(0xff4caf50);
  String categoryOf(Map p){
    final v=p['category'];
    return v is String && !['','false','null'].contains(v.trim().toLowerCase())?v.trim():'بدون تصنيف';
  }
  String normalize(Object? v)=>v.toString().toLowerCase().replaceAll(RegExp('[أإآ]'),'ا').replaceAll('ى','ي').replaceAll('ة','ه').replaceAll(RegExp('[ً-ْـ]'),'').trim();
  String titleOf(Map p)=>p['name'].toString().replaceFirst(RegExp(r'^\[[^\]]+\]\s+'),'').replaceAll('\n',' ');
  double bounce(double t,[double s=1.2]){
    final x=t-1;
    return 1+x*x*((s+1)*x+s);
  }
  bool addOne(Map p,[Offset? point,num? parsed]){
    if((busy&&parsed==null)||pending!=null)return false;
    final amount=parsed??1;
    final existing=cart.where((l)=>l['id']==p['id']&&l['gift']!=true).firstOrNull;
    final u=(p['units'] as List).firstWhere((u)=>u['id']==existing?['unit'],orElse:()=>p['units'][0]);
    final used=cart.where((l)=>l['id']==p['id']).fold<num>(0,(s,l)=>s+(l['qty']*l['factor'] as num));
    if(p['stock']!=null&&used+amount*u['factor']>p['stock']){
      if(parsed==null)soldOut();
      return false;
    }
    final old=cart.where((l)=>l['id']==p['id']&&l['unit']==u['id']&&l['gift']!=true).firstOrNull;
    final line=old??<String,dynamic>{'id':p['id'],'unit':u['id'],'price':u['price'],'factor':u['factor'],'qty':0,'gift':false,'product':p,'label':u['name']};
    setState((){
      line['qty']=line['qty']+amount;
      line.remove('marked');
      cart.remove(line);
      cart.insert(0,line);
      pulse++;
      tapped=p;
      startPoint=point;
      flight='${titleOf(p)}\n+1 : ${u["name"]}\nالمجموع: ${money(line["qty"]*u["price"])} $currency';
    });
    if(listScroll.hasClients)listScroll.animateTo(0,duration:const Duration(milliseconds:260),curve:Curves.easeOut);
    return true;
  }
  Widget flying(){
    final parts=flight.split('\n');
    return Positioned.fill(child:IgnorePointer(child:ExcludeSemantics(child:TweenAnimationBuilder<double>(
      key:ValueKey(pulse),tween:Tween(begin:0.0,end:1.0),duration:const Duration(milliseconds:2200),
      child:Container(width:190,padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:const Color(0x991a1a1a),borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xff45ffc1),width:2)),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          for(int i=0;i<3;i++)Text(parts[i],maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.bold,fontSize:14,color:const [Colors.white,Color(0xff45ffc1),Color(0xff00e5ff)][i]))
        ])),
      builder:(c,t,child){
        if(t>=1)return const SizedBox.shrink();
        final box=basketKey.currentContext?.findRenderObject() as RenderBox?;
        final mid=MediaQuery.sizeOf(c).center(Offset.zero);
        final end=box==null||!box.hasSize?mid:box.localToGlobal(box.size.center(Offset.zero));
        final a=min(1.0,t*4.4),b=max(0.0,(t*2200-1500)/700);
        final pos=Offset.lerp(Offset.lerp(startPoint??mid,mid,bounce(a)),end,b*b)!;
        return Center(child:Transform.translate(offset:pos-mid,child:Opacity(opacity:(a*(1-b*b)).clamp(0.0,1.0).toDouble(),
          child:Transform.scale(scale:.1+.9*bounce(a)-.9*b*b,child:child))));
      }))));
  }
  Widget cartRow(Map l,int i){
    final marked=l['marked']==true;
    final p=l['product'];
    final delay=(i%10)*50;
    Widget action(bool right)=>Container(alignment:right?Alignment.centerLeft:Alignment.centerRight,
      padding:const EdgeInsets.symmetric(horizontal:12),color:right?red:marked?Colors.grey:green,
      child:Text(right?(marked?'حذف':'تحديد للحذف'):marked?'إلغاء الحذف':l['gift']==true?'إلغاء الهدية':'هدية مجانية',style:const TextStyle(color:Colors.white)));
    return TweenAnimationBuilder<double>(key:ObjectKey(l),duration:Duration(milliseconds:800+delay),
      tween:Tween(begin:shown.add(l)?0.0:1.0,end:1.0),
      builder:(c,t,child){
        final a=max(0.0,(t*(800+delay)-delay)/800),k=1-bounce(a);
        return Opacity(opacity:a.clamp(0.0,1.0).toDouble(),child:Transform.translate(offset:Offset(0,-250*k/MediaQuery.devicePixelRatioOf(c)),
          child:Transform.rotate(angle:pi*k/36,child:Transform.scale(scale:1-.15*k,child:child))));
      },
      child:Directionality(textDirection:TextDirection.ltr,child:Dismissible(key:ObjectKey(l),background:action(true),secondaryBackground:action(false),
        confirmDismiss:(dir)async{
          if(busy||pending!=null||!cart.contains(l))return false;
          final right=dir==DismissDirection.startToEnd;
          setState((){
            if(right&&marked){cart.remove(l);shown.remove(l);message('تم حذف الصنف بنجاح 🗑️');}
            else if(right){l['marked']=true;}
            else if(marked){l.remove('marked');}
            else{l['gift']=l['gift']!=true;}
          });
          return false;
        },
        child:Directionality(textDirection:TextDirection.rtl,child:Card(color:marked?const Color(0xffffc7c3):Colors.white,
          child:ListTile(dense:true,onTap:()=>edit(p,old:l),leading:photo(p),
            title:Text(titleOf(p),style:const TextStyle(fontWeight:FontWeight.bold)),
            subtitle:Text('الكمية: ${l["qty"]} ${l["label"]}\nالسعر: ${l["price"]} | الإجمالي: ${l["gift"]?"هدية مجانية":money(l["qty"]*l["price"])}'),
            trailing:Icon(marked?Icons.delete:l['gift']==true?Icons.card_giftcard:Icons.edit_note,color:marked?red:green)))))));
  }
  Future<void> soldOut()async{
    await showDialog<void>(context:context,builder:(c)=>AlertDialog(backgroundColor:Colors.white,
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(22),side:const BorderSide(color:red,width:1.5)),
      title:const Text('📦 🚫\nنفدت الكمية!',textAlign:TextAlign.center,style:TextStyle(color:red,fontWeight:FontWeight.bold)),
      content:const Text('عذراً، الكمية المطلوبة غير متوفرة في المخزن حالياً.',textAlign:TextAlign.center),
      actionsAlignment:MainAxisAlignment.center,actions:[button('حسناً',red,()=>Navigator.pop(c))]));
  }
  Widget button(String label,Color color,VoidCallback? tap)=>FilledButton(style:FilledButton.styleFrom(backgroundColor:color,foregroundColor:Colors.white,
    padding:const EdgeInsets.symmetric(horizontal:12),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10))),onPressed:tap,child:Text(label));
  Widget productTile(Map p){
    final count=cart.where((l)=>l['id']==p['id']).fold<num>(0,(s,l)=>s+(l['qty'] as num));
    final active=count>0;
    return Builder(builder:(c)=>TweenAnimationBuilder<double>(
      key:ValueKey(tapped==p?pulse:0),duration:const Duration(milliseconds:250),
      tween:Tween(begin:tapped==p?0.0:1.0,end:1.0),
      builder:(_,t,child)=>Opacity(opacity:(t<.4?1-.7*t/.4:.3+.7*(t-.4)/.6).clamp(0.0,1.0).toDouble(),child:child),
      child:Card(margin:const EdgeInsets.all(3),clipBehavior:Clip.antiAlias,color:active?const Color(0xffe3f2fd):Colors.white,
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10),side:BorderSide(color:active?blue:const Color(0xffe0e0e0),width:active?2:1)),
        child:InkWell(onTap:(){
          final box=c.findRenderObject() as RenderBox;
          addOne(p,box.localToGlobal(box.size.center(Offset.zero)));
        },onLongPress:()=>edit(p),child:Stack(children:[
          Positioned.fill(child:Padding(padding:const EdgeInsets.all(3),child:Column(children:[
            Expanded(child:Center(child:photo(p))),
            SizedBox(height:36,child:Center(child:Text(titleOf(p),textAlign:TextAlign.center,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,height:1.25)))),
            FittedBox(fit:BoxFit.scaleDown,child:Text(money(p['units'][0]['price']),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:13)))
          ]))),
          if(active)Positioned(top:2,right:2,child:Badge(backgroundColor:const Color(0xff25d366),label:Text(count.toString().replaceFirst(RegExp(r'\.0$'),''))))
        ])))));
  }
  Widget catalog(List<Map> rows,Set<String> categories)=>Row(children:[
    SizedBox(width:min(100.0,MediaQuery.sizeOf(context).width*.26),child:Column(children:[
      Expanded(child:ListView(children:[for(final cat in categories)InkWell(onTap:()=>setState(()=>category=cat),
        child:AnimatedContainer(duration:const Duration(milliseconds:180),margin:const EdgeInsets.all(3),padding:const EdgeInsets.symmetric(vertical:5),
          decoration:BoxDecoration(color:category==cat?Colors.white:Colors.transparent,borderRadius:BorderRadius.circular(10),border:Border.all(color:category==cat?const Color(0xffe0e0e0):Colors.transparent)),
          child:Column(children:[CircleAvatar(radius:14,backgroundColor:const Color(0xffeeeeee),child:Icon(cat=='الكل'?Icons.apps:Icons.category_outlined,size:17,color:Colors.blueGrey)),
            Text(cat,textAlign:TextAlign.center,style:const TextStyle(fontSize:12))])))])),
      TextButton(onPressed:()async{
        final choice=await showDialog<String>(context:context,builder:(c)=>SimpleDialog(title:const Text('اختار التصنيف'),children:[
          for(final cat in categories)SimpleDialogOption(onPressed:()=>Navigator.pop(c,cat),child:Text(cat))]));
        if(mounted&&choice!=null)setState(()=>category=choice);
      },child:const Text('اختار التصنيف',textAlign:TextAlign.center,style:TextStyle(fontSize:11)))
    ])),
    Expanded(child:rows.isEmpty?Center(child:items.isEmpty&&!busy?TextButton(onPressed:load,child:const Text('تحديث الأصناف')):Text(busy?'':'لا توجد أصناف مطابقة')):
      GridView.builder(key:ValueKey([category,filter,search].join('|')),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,mainAxisExtent:114),
        itemCount:rows.length,itemBuilder:(_,i)=>productTile(rows[i])))
  ]);
  @override Widget build(BuildContext context){
    final categories={'الكل',for(final p in items)categoryOf(p)};
    final rows=items.where((p)=>(category=='الكل'||categoryOf(p)==category)&&(normalize(p['name']).contains(normalize(search))||(p['barcode']??'').toString()==search)).toList();
    if(filter=='الأحدث')rows.sort((a,b)=>b['id'].compareTo(a['id']));
    final locked=pending!=null;
    final stat=['الأكثر','روتين اليوم','روتين الموسم'].indexOf(filter);
    if(stat>=0){
      rows.removeWhere((p)=>p['stats'][stat]==0);
      rows.sort((a,b)=>b['stats'][stat].compareTo(a['stats'][stat]));
    }
    final width=MediaQuery.sizeOf(context).width;
    final compact=width<400;
    Widget box(String label,String value,{bool editable=false})=>Expanded(child:Container(
      margin:const EdgeInsets.fromLTRB(2,4,2,2),height:55,padding:const EdgeInsets.symmetric(horizontal:4,vertical:2),
      decoration:BoxDecoration(border:Border.all(color:Colors.grey.shade400),borderRadius:BorderRadius.circular(6)),
      child:Column(children:[
        SizedBox(height:19,child:FittedBox(fit:BoxFit.scaleDown,child:Text(label,style:const TextStyle(fontSize:12,color:Colors.black54)))),
        Expanded(child:editable?TextField(controller:discount,textAlign:TextAlign.center,keyboardType:const TextInputType.numberWithOptions(decimal:true),
          style:const TextStyle(fontSize:14),onChanged:(_)=>setState((){}),decoration:const InputDecoration.collapsed(hintText:'0')):
          FittedBox(fit:BoxFit.scaleDown,child:Text(value,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w600))))
      ])));
    return PopScope(canPop:!scanning&&!busy&&!locked&&cart.isEmpty,onPopInvokedWithResult:(did,result)async{
      if(!did&&scanning){scan();return;}
      if(!did&&!busy&&await confirm('مغادرة الفاتورة',locked?'تحقق من أودو قبل إنشاء فاتورة أخرى.':'سيتم تجاهل السلة الحالية.','مغادرة')&&mounted)Navigator.pop(context);
    },child:Theme(data:ThemeData.light().copyWith(colorScheme:ColorScheme.fromSeed(seedColor:Colors.teal)),child:Scaffold(resizeToAvoidBottomInset:false,
      backgroundColor:const Color(0xfff7f8f8),body:Stack(children:[
      SafeArea(child:Column(children:[
        if(busy)const LinearProgressIndicator(),
        if(locked&&!busy)Wrap(children:[TextButton(onPressed:save,child:const Text('إعادة المحاولة بنفس الرقم')),
          TextButton(onPressed:()async{if(await confirm('تحقّق من أودو','قد تكون المسودة محفوظة. هل تحققت من عدم وجودها؟','نعم')&&mounted)setState(()=>pending=null);},child:const Text('تصحيح البيانات'))]),
        Expanded(child:AbsorbPointer(absorbing:busy||locked,child:LayoutBuilder(builder:(c,constraints){
          final h=max(530.0,constraints.maxHeight);
          final keyboard=MediaQuery.viewInsetsOf(c).bottom;
          final upper=min(350.0,h*.46);
          final cartHeight=upper-109.0;
          final lower=min(200.0,h*.21);
          return SingleChildScrollView(padding:EdgeInsets.only(bottom:keyboard),child:SizedBox(height:h,child:Stack(children:[
            Column(children:[
            SizedBox(height:upper,child:Column(children:[
              Row(textDirection:TextDirection.ltr,children:[box('الفاتورة',invoice),box('بعد الخصم',money(net)),
                box('خصم ممنوح','',editable:true),box('الإجمالي قبل الخصم',money(subtotal))]),
              Expanded(child:scanning?scanner():const SizedBox.shrink()),
              Row(textDirection:TextDirection.ltr,children:[
                button('حفظ',Colors.teal,save),
                Expanded(child:OutlinedButton(onPressed:chooseCustomer,child:Text(customer?['name']??'اسم العميل',maxLines:1,overflow:TextOverflow.ellipsis))),
                IconButton(tooltip:'تبديل البحث والفلاتر',icon:const Icon(Icons.keyboard),onPressed:(){FocusScope.of(context).unfocus();setState((){mode=(mode+1)%4;});}),
                IconButton(tooltip:'الباركود',icon:const Icon(Icons.qr_code_scanner),onPressed:scan)
              ])
            ])),
            AnimatedSize(duration:const Duration(milliseconds:200),child:Column(children:[
              if(mode==0||mode==1)SizedBox(height:49,child:ColoredBox(color:Colors.white,child:Row(children:[
                if(mode==1&&status.isNotEmpty)Expanded(child:TweenAnimationBuilder<int>(key:ValueKey(status),
                  tween:IntTween(begin:0,end:status.length),duration:Duration(milliseconds:30*status.length),
                  builder:(_,i,__)=>Text(status.substring(0,i),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11)))),
                Expanded(child:TextField(controller:input,maxLength:500,onChanged:(v)=>setState(()=>search=v.trim()),
                  style:const TextStyle(fontSize:13),decoration:const InputDecoration(hintText:'اكتب أصنافك هنا واترك الباقي عليا',counterText:'',isDense:true,border:OutlineInputBorder(),prefixIcon:Icon(Icons.search)))),
                AnimatedSwitcher(duration:const Duration(milliseconds:180),child:search.isEmpty?IconButton(key:const ValueKey('mic'),icon:const Icon(Icons.mic),onPressed:()async{
                  final v=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>const AssistantDictation()));
                  if(mounted&&v!=null)setState((){input.text=v;search=v.trim();});
                }):IconButton(key:const ValueKey('send'),icon:const Icon(Icons.send),onPressed:ai))
              ]))),
              if(mode==0||mode==2)Row(children:[
                for(final f in ['الأحدث','الأكثر','روتين اليوم','روتين الموسم'])Expanded(flex:f.startsWith('روتين')?3:2,child:InkWell(
                  onTap:()=>setState(()=>filter=filter==f?'':f),child:SizedBox(height:38,child:FittedBox(fit:BoxFit.scaleDown,child:Row(children:[
                    Checkbox(visualDensity:VisualDensity.compact,materialTapTargetSize:MaterialTapTargetSize.shrinkWrap,value:filter==f,onChanged:(v)=>setState(()=>filter=v==true?f:'')),
                    Text(f,style:TextStyle(fontSize:compact?12:13))
                  ])))))])
            ])),
            AnimatedContainer(duration:const Duration(milliseconds:550),curve:const Cubic(.2,.8,.2,1),height:scanning?lower:0),
            Expanded(child:catalog(rows,categories)),
            TextField(controller:note,maxLength:500,style:const TextStyle(fontSize:13),decoration:const InputDecoration(counterText:'',hintText:'ملاحظة',isDense:true,border:OutlineInputBorder()))
          ]),
          AnimatedPositioned(left:0,right:0,top:scanning?upper+((mode==0||mode==1)?49.0:0.0)+((mode==0||mode==2)?38.0:0.0):61.0,
            height:scanning?lower:cartHeight,curve:const Cubic(.2,.8,.2,1),duration:const Duration(milliseconds:550),
            child:ColoredBox(color:const Color(0xfff7f8f8),child:ListView.builder(padding:EdgeInsets.zero,key:basketKey,controller:listScroll,itemCount:cart.length,itemBuilder:(_,i)=>cartRow(cart[i],i))))
          ])));
        })))
      ])),
      if(startPoint!=null&&!busy&&!MediaQuery.disableAnimationsOf(context))flying()
    ]))));
  }
}
