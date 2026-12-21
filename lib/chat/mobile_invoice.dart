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
  String category='الكل', currency='', filter='', search='', invoice='جديدة';
  int? company;
  bool busy=false;
  Map<String,dynamic>? pending;
  num get subtotal=>cart.fold<num>(0,(s,l)=>s+(l['gift']==true?0:l['qty']*l['price'] as num));
  num get net=>subtotal-(num.tryParse(discount.text)??0);
  String money(num n)=>n.toStringAsFixed(2);
  void message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  @override void initState(){super.initState();load();}
  @override void dispose(){input.dispose();discount.dispose();note.dispose();super.dispose();}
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
      final rows=clients.where((p)=>p['name'].toString().contains(q)).toList();
      return AlertDialog(title:const Text('اختر العميل'),content:SizedBox(width:330,height:350,child:Column(children:[
        TextField(decoration:const InputDecoration(hintText:'بحث بالاسم'),onChanged:(v)=>update(()=>q=v)),
        Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i)=>ListTile(title:Text(rows[i]['name']),
          subtitle:Text('رقم العميل: ${rows[i]["id"]}'),onTap:()=>Navigator.pop(c,rows[i]))))
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('إلغاء'))]);
    }));
    if(mounted&&result!=null)setState(()=>customer=result);
  }
  Future<void> edit(Map p,{Map? old,int quantity=1})async{
    if(p['stock']!=null&&p['stock']<=0&&old==null){
      await showDialog<void>(context:context,builder:(c)=>AlertDialog(title:const Text('📦 🚫 نفدت الكمية!'),
        content:const Text('عذراً، هذا الصنف لم يعد متوفراً في المخزن حالياً.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('حسناً'))]));return;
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
      return AlertDialog(scrollable:true,title:Text('تعديل: ${p["name"]}'),content:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<Map>(value:unit,decoration:const InputDecoration(labelText:'اختر الوحدة'),
          items:[for(final u in units)DropdownMenuItem(value:u,child:Text(u['name']))],
          onChanged:(v){if(v!=null){unit=v;change(1);}}),
        Row(children:[IconButton(onPressed:qty>1?()=>change(qty-1):null,icon:const Icon(Icons.remove)),
          Expanded(child:TextField(controller:qtyInput,textAlign:TextAlign.center,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            onChanged:(v)=>update(()=>qty=num.tryParse(v)??0))),
          IconButton(onPressed:()=>change(qty+1),icon:const Icon(Icons.add))]),
        TextButton(onPressed:()=>update(()=>gift=!gift),child:Text(gift?'تراجع عن الهدية':'هدية مجانية')),
        if(!valid)const Text('الكمية غير متاحة')
      ]),actions:[
        if(old!=null)TextButton(onPressed:(){setState(()=>cart.remove(old));Navigator.pop(c);},child:const Text('حذف')),
        FilledButton(onPressed:!valid?null:(){
          final line={'id':p['id'],'unit':unit['id'],'price':unit['price'],'factor':unit['factor'],'qty':qty,'gift':gift,'product':p,'label':unit['name']};
          setState((){if(old==null){cart.add(line);}else{cart[cart.indexOf(old)]=line;}});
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
      if(!await confirm('📋 مراجعة واعتماد الفاتورة','👤 الفاتورة للشخص: ${customer!["name"]}\n💰 صافي القيمة قبل الضرائب: ${money(net)} $currency\nسيتم حفظ مسودة فقط دون قبض أو ترحيل.','متابعة')||!mounted)return;
      final method=await showDialog<String>(context:context,builder:(c)=>SimpleDialog(title:const Text('اختر طريقة الدفع'),children:[
        for(final e in {'cash':'💵 دفع نقدي (كاش)','credit':'📝 دفع آجل (دين)','partial':'💳 دفع جزئي (مقدم وآجل)'}.entries)
          SimpleDialogOption(onPressed:()=>Navigator.pop(c,e.key),child:Text(e.value)),
        SimpleDialogOption(onPressed:()=>Navigator.pop(c),child:const Text('إلغاء'))
      ]));
      if(method==null||!mounted)return;
      num paid=0;
      if(method=='partial'){
        final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>AlertDialog(
          title:const Text('دفع جزئي'),content:Column(mainAxisSize:MainAxisSize.min,children:[
            TextField(keyboardType:TextInputType.number,decoration:const InputDecoration(hintText:'المبلغ المدفوع الآن...'),
              onChanged:(v)=>update(()=>paid=num.tryParse(v)??0)),Text('المتبقي آجل: ${money(net-paid)}')]),
          actions:[FilledButton(onPressed:paid>0&&paid<net?()=>Navigator.pop(c,true):null,child:const Text('حفظ وتأكيد'))])));
        if(ok!=true||!mounted)return;
      }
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
      pending=null;cart.clear();discount.clear();note.clear();customer=null;
    }catch(e){message('تحقق من المسودات قبل إعادة المحاولة بنفس الرقم. $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> ai()async{
    final text=input.text.trim();
    if(text.isEmpty||!await confirm('Gemini','إرسال هذا النص فقط إلى Google؟ قد تنطبق رسوم.\n$text','إرسال')||!mounted)return;
    setState(()=>busy=true);
    try{
      final rows=await widget.api.gemini(text,shopping:true);
      if(rows is! List)throw const ChatFailure('تعذر تحليل الطلب');
      final missing=<String>[];
      for(final row in rows){
        if(!mounted)return;
        final found=items.where((p)=>p['name'].toString().contains(row['name'])).toList();
        if(found.length==1){await edit(found.single,quantity:row['qty']);}else{missing.add(row['name']);}
      }
      if(mounted)await confirm('📋 نتائج معالجة الطلب',missing.isEmpty?'راجع السلة قبل الحفظ':'تحتاج تحديداً: ${missing.join("، ")}','موافق');
    }catch(e){message(e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> scan()async{
    bool done=false;
    final controller=MobileScannerController();
    final code=await Navigator.push<String>(context,MaterialPageRoute(builder:(c)=>Scaffold(
      appBar:AppBar(title:const Text('الباركود'),actions:[
        IconButton(onPressed:controller.toggleTorch,icon:const Icon(Icons.flash_on)),
        IconButton(onPressed:controller.switchCamera,icon:const Icon(Icons.cameraswitch))]),
      body:MobileScanner(controller:controller,onDetect:(capture){
        final v=capture.barcodes.firstOrNull?.rawValue;
        if(!done&&v!=null){done=true;Navigator.pop(c,v);}
      }))));
    await controller.dispose();
    if(!mounted||code==null)return;
    final hits=items.where((p)=>p['barcode']==code).toList();
    if(hits.length==1){await edit(hits.single);}else{message('لم أجد صنفاً وحيداً بهذا الباركود');}
  }
  Widget photo(Map p){
    final img=p['image'];
    final fallback=Icon(Icons.inventory_2_outlined,size:34,color:p['stock']==0?Colors.red:Colors.teal);
    if(img is! String||img.isEmpty)return fallback;
    return Image.memory(base64Decode(img),width:46,height:42,fit:BoxFit.cover,
        errorBuilder:(_,error,stack)=>fallback);
  }
  @override Widget build(BuildContext context){
    final categories={'الكل',for(final p in items)p['category'].toString()};
    final rows=items.where((p)=>(category=='الكل'||p['category']==category)&&p['name'].toString().contains(search)).toList();
    if(filter=='الأحدث')rows.sort((a,b)=>b['id'].compareTo(a['id']));
    final locked=pending!=null;
    final stat=['الأكثر','روتين اليوم','روتين الموسم'].indexOf(filter);
    if(stat>=0){
      rows.removeWhere((p)=>p['stats'][stat]==0);
      rows.sort((a,b)=>b['stats'][stat].compareTo(a['stats'][stat]));
    }
    Widget valueBox(String label,String value)=>Expanded(child:InputDecorator(decoration:InputDecoration(labelText:label,isDense:true,
      contentPadding:const EdgeInsets.all(8),border:const OutlineInputBorder()),child:FittedBox(fit:BoxFit.scaleDown,child:Text(value))));
    return PopScope(canPop:!busy&&!locked&&cart.isEmpty,onPopInvokedWithResult:(did,result)async{
      if(!did&&!busy&&await confirm('مغادرة الفاتورة',locked?'تحقق من أودو قبل إنشاء فاتورة أخرى.':'سيتم تجاهل السلة الحالية.','مغادرة')&&mounted)Navigator.pop(context);
    },child:Scaffold(body:SafeArea(child:Column(children:[
      if(busy)const LinearProgressIndicator(),
      if(locked&&!busy)Row(children:[TextButton(onPressed:save,child:const Text('إعادة المحاولة بنفس الرقم')),
        TextButton(onPressed:()async{if(await confirm('تحقّق من أودو','قد تكون المسودة محفوظة. هل تحققت من عدم وجودها؟','نعم')&&mounted)setState(()=>pending=null);},child:const Text('تصحيح البيانات'))]),
      Expanded(child:AbsorbPointer(absorbing:busy||locked,child:CustomScrollView(slivers:[
        SliverToBoxAdapter(child:Column(children:[
          Row(textDirection:TextDirection.ltr,children:[valueBox('الفاتورة',invoice),valueBox('بعد الخصم',money(net)),
            Expanded(child:TextField(controller:discount,keyboardType:TextInputType.number,onChanged:(_)=>setState((){}),
              decoration:const InputDecoration(isDense:true,labelText:'خصم ممنوح',border:OutlineInputBorder()))),
            valueBox('الإجمالي قبل الخصم',money(subtotal))]),
          SizedBox(height:MediaQuery.sizeOf(context).height*.27,child:ListView.builder(itemCount:cart.length,itemBuilder:(_,i){
            final l=cart[i],p=l['product'];
            return Card(child:ListTile(onTap:()=>edit(p,old:l),leading:photo(p),
              title:Text(p['name']),subtitle:Text('الكمية: ${l["qty"]} ${l["label"]}\nالسعر: ${l["price"]} | الإجمالي: ${l["gift"]?"هدية مجانية":money(l["qty"]*l["price"])}'),
              trailing:const Icon(Icons.edit_note)));
          })),
          Row(textDirection:TextDirection.ltr,children:[
            FilledButton(onPressed:save,child:const Text('حفظ')),
            Expanded(child:OutlinedButton(onPressed:chooseCustomer,child:Text(customer?['name']??'اسم العميل',overflow:TextOverflow.ellipsis))),
            IconButton(icon:const Icon(Icons.keyboard),onPressed:()=>FocusScope.of(context).unfocus()),
            IconButton(icon:const Icon(Icons.qr_code_scanner),onPressed:scan)]),
          Row(children:[Expanded(child:TextField(controller:input,maxLength:500,onChanged:(v)=>setState(()=>search=v.trim()),
            decoration:const InputDecoration(hintText:'اكتب أصنافك هنا واترك الباقي عليا',counterText:'',prefixIcon:Icon(Icons.search)))),
            IconButton(icon:const Icon(Icons.mic),onPressed:()async{
              final v=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>const AssistantDictation()));
              if(mounted&&v!=null)setState((){input.text=v;search=v;});
            }),IconButton(icon:const Icon(Icons.send),onPressed:ai)]),
          SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
            for(final f in ['الأحدث','الأكثر','روتين اليوم','روتين الموسم'])Row(children:[
              Checkbox(value:filter==f,onChanged:(v)=>setState(()=>filter=v==true?f:'')),Text(f,style:const TextStyle(fontSize:12))])]))
        ])),
        SliverToBoxAdapter(child:SizedBox(height:320,child:Row(children:[
          SizedBox(width:96,child:Column(children:[
            Expanded(child:ListView(children:[for(final cat in categories)ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:6),
              selected:category==cat,selectedTileColor:Theme.of(context).colorScheme.primaryContainer,
              title:Text(cat,style:const TextStyle(fontSize:12)),onTap:()=>setState(()=>category=cat))])),
            TextButton(onPressed:()=>setState(()=>category='الكل'),child:const Text('اختار التصنيف'))])),
          Expanded(child:items.isEmpty&&!busy?Center(child:TextButton(onPressed:load,child:const Text('تحديث الأصناف'))):
            GridView.builder(gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,mainAxisExtent:118),
              itemCount:rows.length,itemBuilder:(_,i){
                final p=rows[i];
                return Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:()=>edit(p),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                  photo(p),
                  Text(p['name'],textAlign:TextAlign.center,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12)),
                  Text(money(p['units'][0]['price']),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:12))
                ])));
              }))
        ]))),
        SliverToBoxAdapter(child:TextField(controller:note,maxLength:500,decoration:const InputDecoration(labelText:'ملاحظة',border:OutlineInputBorder())))
      ])))
    ]))));
  }
}
