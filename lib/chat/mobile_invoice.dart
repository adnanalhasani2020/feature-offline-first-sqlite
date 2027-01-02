import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'assistant_dictation.dart';
import 'odoo_discuss.dart';

/// Reject a quote whose scope, line order, quantities or amounts differ from the request.
List<Map> validateInvoicePrices(Map data,int company,int customer,String currency,List<Map> requested){
  if(data['company_id']!=company||data['customer']!=customer||data['currency']!=currency||
      data['pricelist'] is! String||data['lines'] is! List||data['subtotal'] is! num)throw const FormatException();
  bool moneyValue(Object? v)=>v is num&&v.isFinite&&v>=0&&v<=1e10;
  final rows=data['lines'] as List;
  if(rows.length!=requested.length)throw const FormatException();
  num total=0;
  for(var i=0;i<rows.length;i++){
    final row=rows[i],expected=requested[i];
    if(row is! Map||['id','unit','qty','gift'].any((k)=>row[k]!=expected[k])||
        !moneyValue(row['price'])||!moneyValue(row['base_price']))throw const FormatException();
    if(row['gift']!=true)total+=(row['price'] as num)*(row['qty'] as num);
  }
  final subtotal=data['subtotal'] as num;
  if(!moneyValue(subtotal)||!moneyValue(total)||(total-subtotal).abs()>max(0.0000001,total.abs()*1e-12))throw const FormatException();
  return rows.cast<Map>();
}

class MobileInvoice extends StatefulWidget {
  final OdooDiscuss api;
  final int? initialCustomerId;
  const MobileInvoice(this.api,{super.key,this.initialCustomerId});
  @override State<MobileInvoice> createState()=>_InvoiceState();
}

class _InvoiceState extends State<MobileInvoice>{
  ColorScheme get scheme => Theme.of(context).colorScheme;
  bool get dark => scheme.brightness == Brightness.dark;
  Color get invoiceSurface => dark ? scheme.surface : const Color(0xfff7f8fc);
  Color get panel => dark ? scheme.surfaceContainer : Colors.white;
  Color get inset => dark ? scheme.surfaceContainerHigh : const Color(0xfff5f5f5);
  Color get border => dark ? scheme.outlineVariant : const Color(0xffe0e0e0);
  Color get highlight => dark ? const Color(0xff163a55) : const Color(0xffe3f2fd);
  Color get savings => dark ? const Color(0xff87e5b3) : const Color(0xff12654c);
  Color get priceInk => dark ? scheme.error : const Color(0xffc3302a);

  final items=<Map>[], cart=<Map>[], clients=<Map>[];
  final input=TextEditingController(), discount=TextEditingController(), note=TextEditingController();
  Map? customer;
  String category='الكل', currency='', filter='الأحدث', search='', invoice='جديدة';
  int? company;
  bool busy=false;
  Map<String,dynamic>? pending;
  String? reviewedPriceList;
  void resetPricing(){
    if(reviewedPriceList==null)return;
    reviewedPriceList=null;
    for(final line in cart){
      if(line['base_price'] is num)line['price']=line['base_price'];
    }
  }
  List<Map> pricingInputs()=>[for(final l in cart){for(final k in ['id','unit','qty','gift'])k:l[k]}];
  Future<bool> refreshPricing()async{
    if(busy||pending!=null||company==null||customer==null||cart.isEmpty)return false;
    final id=customer!['id'];
    if(id is! int||id<=0||widget.api.workspace?.id!=company){message('العميل أو جهة العمل غير متاحين.');return false;}
    final selected=id,selectedCompany=company!;
    final lines=pricingInputs();
    setState((){busy=true;resetPricing();});
    try{
      final data=await widget.api.salePreview({'company':selectedCompany,'customer':selected,'lines':lines});
      if(!mounted)return false;
      if(widget.api.workspace?.id!=selectedCompany||customer?['id']!=selected||
          jsonEncode(pricingInputs())!=jsonEncode(lines))throw const ChatFailure('تغيرت بيانات الفاتورة، أعد مراجعتها.');
      final priced=validateInvoicePrices(data,selectedCompany,selected,currency,lines);
      setState((){
        reviewedPriceList=data['pricelist'] as String;
        for(var i=0;i<cart.length;i++){
          cart[i]['price']=priced[i]['price'];cart[i]['base_price']=priced[i]['base_price'];
        }
      });
      return true;
    }catch(e){message(e is ChatFailure?e.message:'تعذرت مراجعة سعر العميل من أودو. تحقق من تحديث الخادم.');return false;}
    finally{if(mounted)setState(()=>busy=false);}
  }
  num get subtotal=>cart.fold<num>(0,(s,l)=>s+(l['gift']==true?0:l['qty']*l['price'] as num));
  num get net=>subtotal-(num.tryParse(discount.text)??0);
  num get baseSubtotal=>cart.fold<num>(0,(sum,l)=>sum+(l['gift']==true?0:(l['qty'] as num)*((l['base_price']??l['price']) as num)));
  String money(num n){
    final parts=n.toStringAsFixed(2).split('.');
    parts[0]=parts.first.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'),(m)=>'${m[1]},');
    return parts.last=='00'?parts.first:parts.join('.');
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
      if (mounted && widget.initialCustomerId != null) {
        final match = clients.where((p) => p['id'] == widget.initialCustomerId).firstOrNull;
        setState(() { customer = match; resetPricing(); });
        if (match == null) message('لم يعد العميل المحدد متاحًا في هذه الجهة.');
      }
    }catch(e){if (mounted && widget.initialCustomerId != null) setState(() => customer = null); message('تعذر تحميل بيانات أودو: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<bool> confirm(String title,String body,String yes)async=>
    await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(title),content:Text(body),actions:[
      TextButton(onPressed:()=>Navigator.pop(c),child:const Text('تراجع')),
      FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(yes))]))??false;
  Future<void> chooseCustomer()async{
    if (widget.initialCustomerId != null) { message('هذه الفاتورة مرتبطة بالعميل المحدد من قائمة المحادثات.'); return; }
    String q='';
    final result=await showDialog<Map>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update){
      final rows=clients.where((p)=>normalize(p['name']).contains(normalize(q))||p['id'].toString().contains(q)).toList();
      return AlertDialog(title:const Text('اختر العميل'),content:SizedBox(width:330,height:350,child:Column(children:[
        TextField(decoration:const InputDecoration(hintText:'بحث بالاسم'),onChanged:(v)=>update(()=>q=v)),
        Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i)=>Padding(padding:const EdgeInsets.only(bottom:6),
          child:Material(color:inset,clipBehavior:Clip.antiAlias,shape:RoundedRectangleBorder(
            borderRadius:BorderRadius.circular(20/density),side:BorderSide(color:border,width:2/density)),
          child:ListTile(leading:ClipOval(child:glyph('hide_image_round',44)),title:Text(rows[i]['name'],style:const TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
          subtitle:Text('رقم العميل: ${rows[i]["id"]}'),onTap:()=>Navigator.pop(c,rows[i]))))))
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('إلغاء'))]);
    }));
    if(mounted&&result!=null)setState((){if(customer?['id']!=result['id'])resetPricing();customer=result;});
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
      final side=(120/density).clamp(44.0,64.0).toDouble();
      Widget step(String label,Color color,VoidCallback? press)=>SizedBox.square(dimension:side,
        child:FilledButton(style:FilledButton.styleFrom(backgroundColor:color,foregroundColor:Colors.white,
          padding:EdgeInsets.zero,shape:const RoundedRectangleBorder()),onPressed:press,child:Text(label,style:const TextStyle(fontSize:20))));
      return AlertDialog(scrollable:true,backgroundColor:panel,insetPadding:const EdgeInsets.all(18),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(30/density)),
        title:Text('تعديل: ${p["name"]}',textAlign:TextAlign.center,
          style:TextStyle(color:scheme.onSurface,fontSize:18,fontWeight:FontWeight.bold)),
        contentPadding:EdgeInsets.fromLTRB(40/density,30/density,40/density,40/density),
        content:SizedBox(width:360,child:Column(mainAxisSize:MainAxisSize.min,children:[
        Row(mainAxisAlignment:MainAxisAlignment.center,textDirection:TextDirection.ltr,children:[
          step('+',blue,()=>change(qty+1)),
          Flexible(child:ConstrainedBox(constraints:BoxConstraints(maxWidth:200/density),child:TextField(
            controller:qtyInput,textAlign:TextAlign.center,style:const TextStyle(fontSize:18),
            keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>update(()=>qty=parseInvoiceQuantity(v)??0)))),
          step('−',red,qty>1?()=>change(qty-1):null)
        ]),
        SizedBox(height:30/density),
        Align(alignment:Alignment.centerRight,child:Text('اختر الوحدة:',style:TextStyle(color:scheme.onSurfaceVariant,fontSize:16))),
        SizedBox(height:max(100.0,300/density),child:GridView.count(crossAxisCount:3,mainAxisExtent:68,
          primary:false,padding:EdgeInsets.symmetric(vertical:20/density),crossAxisSpacing:6,mainAxisSpacing:6,
          children:[for(final u in units)InkWell(onTap:()=>update(()=>unit=u),
            child:AnimatedContainer(duration:const Duration(milliseconds:150),padding:EdgeInsets.all(10/density),
              decoration:BoxDecoration(color:u==unit?highlight:inset,borderRadius:BorderRadius.circular(15/density),
                border:Border.all(color:u==unit?blue:border,width:(u==unit?3:2)/density)),
              child:FittedBox(fit:BoxFit.scaleDown,child:Column(mainAxisSize:MainAxisSize.min,children:[
                Text(u['name'],style:TextStyle(color:scheme.onSurface,fontWeight:FontWeight.bold)),
                Text(money(u['price']),style:TextStyle(fontSize:12,color:savings,fontWeight:FontWeight.bold))
              ]))))])),
        TextButton(onPressed:()=>update(()=>gift=!gift),child:Text(gift?'تراجع عن الهدية':'هدية مجانية')),
        if(!valid)const Text('الكمية غير متاحة'),
        if(customer!=null&&!gift)Text('سعر مبدئي. راجع سعر العميل بعد تعديل الكمية.',style:TextStyle(fontSize:11,color:scheme.onSurfaceVariant)),
        SizedBox(height:12),
      Row(textDirection:TextDirection.ltr,children:[
        if(old!=null)Expanded(flex:2,child:FilledButton(style:FilledButton.styleFrom(backgroundColor:const Color(0xffb3261e),foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20/density))),onPressed:(){setState((){shown.remove(old);cart.remove(old);resetPricing();});Navigator.pop(c);},child:const Text('حذف'))),
        if(old!=null)SizedBox(width:15/density),
        Expanded(flex:3,child:FilledButton(style:FilledButton.styleFrom(backgroundColor:const Color(0xff167049),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:5),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20/density))),onPressed:!valid?null:(){
          final line=<String,dynamic>{'id':p['id'],'unit':unit['id'],'price':unit['price'],'factor':unit['factor'],'qty':qty,'gift':gift,'product':p,'label':unit['name']};
          setState((){if(old==null){cart.insert(0,line);}else{shown.remove(old);shown.add(line);cart[cart.indexOf(old)]=line;}resetPricing();});
          Navigator.pop(c);
        },child:Text('حفظ الإجمالي: ${money(gift?0:qty*unit["price"])}',textAlign:TextAlign.center)))
      ])])));
    }));
  }
  Future<void> save()async{
    if(busy)return;
    if(pending==null){
      if(customer==null||cart.isEmpty){message('اختر العميل وأضف صنفاً');return;}
      if(!await refreshPricing()||!mounted)return;
      final d=discount.text.isEmpty?0:num.tryParse(discount.text);
      if(d==null||!d.isFinite||d<0||d>subtotal){message('راجع الخصم');return;}

      num paid=0;
      bool partial=false;
      const labels={'cash':'💵 دفع نقدي (كاش)','credit':'📝 دفع آجل (دين)','partial':'💳 دفع جزئي (مقدم وآجل)'};
      final selected=await showDialog<String>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update){
        Widget choice(String key,Color color,Color bg,Color ink)=>Padding(padding:const EdgeInsets.only(bottom:10),
          child:OutlinedButton(style:OutlinedButton.styleFrom(backgroundColor:dark?Color.alphaBlend(color.withAlpha(40), panel):bg,foregroundColor:dark?scheme.onSurface:ink,side:BorderSide(color:color,width:1.4),
            minimumSize:const Size.fromHeight(54),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),
            onPressed:(){
              if(key=='partial'){update((){partial=!partial;paid=0;});}
              else{Navigator.pop(c,key);}
            },child:Text(labels[key]!,style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold))));
        return AlertDialog(insetPadding:EdgeInsets.symmetric(horizontal:MediaQuery.sizeOf(c).width*.05,vertical:20),scrollable:true,backgroundColor:panel,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(40/density)),title:const Text('اختر طريقة الدفع',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold),textAlign:TextAlign.center),
          content:SizedBox(width:MediaQuery.sizeOf(c).width,child:Column(mainAxisSize:MainAxisSize.min,children:[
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
        pageBuilder:(c,_,__)=>AlertDialog(insetPadding:EdgeInsets.symmetric(horizontal:MediaQuery.sizeOf(c).width*.06,vertical:20),scrollable:true,backgroundColor:const Color(0xff1e2022),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(22),side:const BorderSide(color:Colors.indigo,width:2)),
          title:const Column(children:[Text('📋✨',style:TextStyle(fontSize:44)),Text('مراجعة واعتماد الفاتورة',textAlign:TextAlign.center,style:TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.bold))]),
          content:Container(width:MediaQuery.sizeOf(c).width,padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xff2b2e31),borderRadius:BorderRadius.circular(14)),
            child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('👤 الفاتورة للشخص: ${customer!["name"]}',style:const TextStyle(color:Color(0xffb0bec5))),
              Text('قائمة الأسعار: ${reviewedPriceList!.isEmpty?'السعر الأساسي':reviewedPriceList}',style:const TextStyle(color:Colors.white)),
              if((baseSubtotal-subtotal).abs()>=0.01)Text('الأسعار الأساسية: ${money(baseSubtotal)} $currency · ${baseSubtotal>subtotal?'وفر القائمة':'زيادة القائمة'}: ${money((baseSubtotal-subtotal).abs())} $currency',style:const TextStyle(color:Colors.white70,fontSize:12)),
              Text('قيمة البنود بعد الخصم: ${money(net)} $currency',style:const TextStyle(color:Color(0xff81c784),fontSize:17)),
              const Text('إجمالي أودو النهائي يتحدد بالضرائب عند حفظ المسودة.',style:TextStyle(color:Colors.white70,fontSize:12)),
              Text(labels[selected]!,style:TextStyle(color:selected=='cash'?const Color(0xffffd54f):const Color(0xffff8a65))),
              if(selected=='partial')Text('المقدم ${money(paid)} · المتبقي ${money(net-paid)}',style:const TextStyle(color:Colors.white)),
              const Text('مسودة في أودو فقط، دون قبض أو ترحيل.',style:TextStyle(color:Colors.white))
            ])),actions:[button('تراجع 🚫',const Color(0xffc62828),()=>Navigator.pop(c)),button('حفظ مسودة ⚡',Colors.indigo,()=>Navigator.pop(c,true))]));
      if(ok!=true||!mounted)return;
      if(widget.api.workspace?.id!=company){message('تغيرت جهة العمل، أعد فتح الفاتورة.');return;}
      final random=Random.secure();
      pending={'company':company,'customer':customer!['id'],'method':method,'paid':paid,'discount':d,'note':note.text,
        'token':List.generate(16,(_)=>random.nextInt(256).toRadixString(16).padLeft(2,'0')).join(),
        'lines':[for(final l in cart){for(final k in ['id','unit','price','qty','gift'])k:l[k]}]};
    }
    setState(()=>busy=true);
    try{
      final result=await widget.api.saleDraft(pending!);
      if(!mounted)return;
      if(result['company_id']!=pending!['company']||result['customer']!=pending!['customer']||result['currency']!=currency||
          result['id'] is! int||(result['id'] as int)<=0||result['total'] is! num||!(result['total'] as num).isFinite)throw const FormatException();
      invoice='#${result["id"]}';
      message('حُفظت مسودة $invoice · إجمالي أودو ${result["total"]} $currency');
      pending=null;shown.clear();startPoint=null;cart.clear();reviewedPriceList=null;status="";discount.clear();note.clear();customer=widget.initialCustomerId==null?null:clients.where((p)=>p['id']==widget.initialCustomerId).firstOrNull;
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
  bool dictating=false,scanning=false, torch=false;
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
  static const primary=Color(0xff12528e);
  double get density=>MediaQuery.devicePixelRatioOf(context);
  Widget glyph(String name,double size)=>SizedBox.square(dimension:size,child:CustomPaint(painter:_InvoiceGlyph(name, dark && name!='hide_image_round' ? scheme.onSurface : null)));
  Widget photo(Map p){
    final img=p['image'];
    final fallback=FittedBox(fit:BoxFit.contain,child:glyph('hide_image_round',48));
    if(img is! String||img.isEmpty)return fallback;
    return Image.memory(base64Decode(img),width:double.infinity,height:double.infinity,fit:BoxFit.cover,
      errorBuilder:(_,error,stack)=>fallback);
  }
  Widget roundImage(Widget child,double size)=>Container(
    width:size,height:size,clipBehavior:Clip.antiAlias,
    decoration:const BoxDecoration(shape:BoxShape.circle,color:Colors.white),
    foregroundDecoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(width:3,color:const Color(0xff008dcd))),
    child:child);
  final basketKey=GlobalKey();
  final listScroll=ScrollController();
  final shown=<Map>{};
  int mode=1, pulse=0;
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
    // The tile always quotes the base unit, even after a larger pack was edited.
    final u=p['units'][0] as Map;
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
      resetPricing();
      pulse++;
      tapped=p;
      startPoint=point;
      flight='${titleOf(p)}\n+1 : ${u["name"]}\nالمجموع: ${money(line["qty"]*line["price"])} $currency';
    });
    if(listScroll.hasClients)listScroll.animateTo(0,duration:const Duration(milliseconds:260),curve:Curves.easeOut);
    return true;
  }
  Widget flying(){
    final parts=flight.split('\n');
    return Positioned.fill(child:IgnorePointer(child:ExcludeSemantics(child:TweenAnimationBuilder<double>(
      key:ValueKey(pulse),tween:Tween(begin:0.0,end:1.0),duration:const Duration(milliseconds:2200),
      child:Container(constraints:const BoxConstraints(maxWidth:250),padding:EdgeInsets.all(20/density),decoration:BoxDecoration(color:const Color(0x991a1a1a),borderRadius:BorderRadius.circular(30/density),border:Border.all(color:const Color(0xff45ffc1),width:4/density)),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          for(int i=0;i<3;i++)Text(parts[i],maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.bold,fontSize:const [20.0,14.0,16.0][i],color:const [Colors.white,Color(0xff45ffc1),Color(0xff00e5ff)][i]))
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
  final entryDelays=Expando<int>();
  final entryClock=Stopwatch()..start();
  int previousEntry=-1000, burst=0;
  int delayFor(Map line,int index){
    final saved=entryDelays[line];
    if(saved!=null)return saved;
    final now=entryClock.elapsedMilliseconds;
    if(index==0){
      burst=now-previousEntry<300?(burst+1)%10:0;
      previousEntry=now;
    }
    final ms=(index==0?burst:index%10)*50;
    entryDelays[line]=ms;
    return ms;
  }
  int categoryPulse=0;
  Future<void> editCart(Map line) async {
    if (busy || dictating || pending != null || !cart.contains(line)) return;
    final p = line['product'] as Map;
    final units = (p['units'] as List).cast<Map>().toList()
      ..sort((a,b) {
        final compared = (a['factor'] as num).compareTo(b['factor'] as num);
        return compared == 0 ? (a['id'] as int).compareTo(b['id'] as int) : compared;
      });
    if (units.isEmpty) return;
    final gift = line['gift'] == true;
    final group = cart.where((l) => l['id'] == line['id'] && (l['gift'] == true) == gift).toList();
    final otherUsed = cart.where((l) => l['id'] == line['id'] && !group.contains(l))
        .fold<num>(0, (sum, l) => sum + l['qty'] * l['factor']);
    final initial = [
      for (final u in units) group.where((l) => l['unit'] == u['id'])
          .fold<num>(0, (sum, l) => sum + (l['qty'] as num))
    ];
    final result = await showDialog<List<num>>(
      context: context,
      builder: (_) => InvoiceCartUnitsDialog(
        title: titleOf(p), units: units, initial: initial, gift: gift,
        available: p['stock'] == null ? null : max(0, (p['stock'] as num) - otherUsed),
        maxLines: 100 - (cart.length - group.length),
        baseUnit: p['units'][0]['name'].toString(),
        currency: currency, money: money, image: () => photo(p),
        priceNote:customer!=null&&!gift?'أسعار مبدئية، يعاد احتساب سعر العميل بعد تعديل الكمية.':null,
      ),
    );
    if (!mounted || result == null || busy || pending != null ||
        !group.every(cart.contains)) return;
    final index = cart.indexOf(group.first);
    final replacements = <Map>[
      for (var i = 0; i < units.length; i++)
        if (result[i] > 0)
          <String, dynamic>{
            'id': p['id'], 'unit': units[i]['id'], 'price': units[i]['price'],
            'factor': units[i]['factor'], 'qty': result[i], 'gift': gift,
            'product': p, 'label': units[i]['name'],
          }
    ];
    setState(() {
      shown.removeAll(group);
      cart.removeWhere(group.contains);
      shown.addAll(replacements);
      cart.insertAll(index.clamp(0, cart.length).toInt(), replacements);
      resetPricing();
    });
  }

  Widget cartRow(Map l,int i){
    final marked=l['marked']==true;
    final p=l['product'];
    final delay=delayFor(l,i);
    Widget action(bool right)=>Container(alignment:right?Alignment.centerLeft:Alignment.centerRight,
      padding:const EdgeInsets.symmetric(horizontal:12),color:right?red:marked?Colors.grey:green,
      child:Text(right?(marked?'حذف':'تحديد للحذف'):marked?'إلغاء الحذف':l['gift']==true?'إلغاء الهدية':'هدية مجانية',style:const TextStyle(color:Colors.white)));
    return TweenAnimationBuilder<double>(key:ObjectKey(l),duration:Duration(milliseconds:800+delay),
      tween:Tween(begin:shown.add(l)?0.0:1.0,end:1.0),
      builder:(c,t,child){
        final a=max(0.0,(t*(800+delay)-delay)/800),k=1-bounce(a);
        return Opacity(opacity:(1-k).clamp(0.0,1.0).toDouble(),child:Transform.translate(offset:Offset(0,-250*k/MediaQuery.devicePixelRatioOf(c)),
          child:Transform.rotate(angle:pi*k/36,child:Transform.scale(scale:1-.15*k,child:child))));
      },
      child:Directionality(textDirection:TextDirection.ltr,child:Dismissible(key:ObjectKey(l),background:action(true),secondaryBackground:action(false),
        confirmDismiss:(dir)async{
          if(busy||pending!=null||!cart.contains(l))return false;
          final right=dir==DismissDirection.startToEnd;
          setState((){
            
            if(right&&marked){
              cart.remove(l);shown.remove(l);resetPricing();
              ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(const SnackBar(
                backgroundColor:red,behavior:SnackBarBehavior.floating,duration:Duration(seconds:2),
                content:Text('تم حذف الصنف بنجاح 🗑️',style:TextStyle(color:Colors.white))));
            }
            else if(right){l['marked']=true;}
            else if(marked){l.remove('marked');}
            else{l['gift']=l['gift']!=true;resetPricing();}
          });
          return false;
        },
        child:Directionality(textDirection:TextDirection.rtl,child:Card(
          elevation:1,shadowColor:const Color(0x55000000),surfaceTintColor:Colors.transparent,clipBehavior:Clip.antiAlias,
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),
          margin:const EdgeInsets.fromLTRB(3,0,3,6),color:panel,
          child:InkWell(
            onTap:()=>editCart(l),
            child:Container(
              foregroundDecoration:marked?const BoxDecoration(color:Color(0x55f44336)):null,
              padding:const EdgeInsets.fromLTRB(5,5,7,5),
              child:Row(children:[
                ClipRRect(borderRadius:BorderRadius.circular(8),
                  child:SizedBox(width:40,height:38,child:photo(p))),
                const SizedBox(width:7),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text(titleOf(p),maxLines:1,overflow:TextOverflow.ellipsis,
                    style:TextStyle(color:scheme.onSurface,fontSize:13,fontWeight:FontWeight.w700)),
                  const SizedBox(height:3),
                  Text('${l["qty"]} ${l["label"]}  ·  ${money(l["price"])}',
                    maxLines:1,overflow:TextOverflow.ellipsis,
                    style:TextStyle(fontSize:11,color:scheme.onSurfaceVariant)),
                  if(reviewedPriceList!=null&&l['gift']!=true&&l['base_price'] is num&&l['price']<l['base_price'])
                    Text('عرض · ${money(l["base_price"])}',maxLines:1,overflow:TextOverflow.ellipsis,
                      style:TextStyle(fontSize:10,color:savings)),
                ])),
                const SizedBox(width:5),
                ConstrainedBox(constraints:const BoxConstraints(maxWidth:88),child:Text(l['gift']==true?'هدية':money(l['qty']*l['price']),
                  maxLines:1,overflow:TextOverflow.ellipsis,
                  style:TextStyle(fontSize:12,color:savings,fontWeight:FontWeight.w700))),
                const SizedBox(width:4),
                Icon(Icons.tune,size:17,color:scheme.onSurfaceVariant),
              ]),
            )))))));
  }
  Future<void> soldOut()async{
    await showDialog<void>(context:context,builder:(c)=>AlertDialog(backgroundColor:panel,
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(22),side:const BorderSide(color:red,width:1.5)),
      title:const Text('📦 🚫\nنفدت الكمية!',textAlign:TextAlign.center,style:TextStyle(color:red,fontWeight:FontWeight.bold)),
      content:const Text('عذراً، الكمية المطلوبة غير متوفرة في المخزن حالياً.',textAlign:TextAlign.center),
      actionsAlignment:MainAxisAlignment.center,actions:[button('حسناً',red,()=>Navigator.pop(c))]));
  }
  Widget button(String label,Color color,VoidCallback? tap)=>FilledButton(style:FilledButton.styleFrom(backgroundColor:color,foregroundColor:Colors.white,
    padding:const EdgeInsets.symmetric(horizontal:12),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10))),onPressed:tap,child:Text(label));
  Widget productTile(Map p){
    final count=cart.where((l)=>l['id']==p['id'])
        .fold<num>(0,(s,l)=>s+(l['qty'] as num)*(l['factor'] as num));
    final active=count>0;
    final countLabel=count.toString().replaceFirst(RegExp(r'\.0$'),'');
    return Builder(builder:(c)=>TweenAnimationBuilder<double>(
      key:ValueKey(tapped==p?pulse:0),duration:const Duration(milliseconds:250),
      tween:Tween(begin:tapped==p?0.0:1.0,end:1.0),
      builder:(_,t,child)=>Opacity(opacity:(t<.4?1-.7*t/.4:.3+.7*(t-.4)/.6).clamp(0.0,1.0).toDouble(),child:child),
      child:Card(elevation:0,margin:EdgeInsets.all(3/density),clipBehavior:Clip.antiAlias,color:active?highlight:panel,
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20/density),side:BorderSide(color:active?blue:border,width:(active?4:2)/density)),
        child:InkWell(onTap:(){
          final box=c.findRenderObject() as RenderBox;
          addOne(p,box.localToGlobal(box.size.center(Offset.zero)));
        },onLongPress:()=>edit(p),child:Stack(children:[
          Positioned.fill(child:Padding(padding:const EdgeInsets.all(2),child:Column(children:[
            Expanded(child:Center(child:roundImage(photo(p),78))),
            SizedBox(height:titleOf(p).length>10?34:26,child:Center(child:LayoutBuilder(builder:(ctx,box){
              final long=titleOf(p).length>10;
              return FittedBox(fit:BoxFit.scaleDown,child:SizedBox(width:max(box.maxWidth,long?titleOf(p).length*4.8:box.maxWidth),
                child:Text(titleOf(p),textAlign:TextAlign.center,maxLines:long?2:1,overflow:TextOverflow.ellipsis,
                  style:TextStyle(height:1.12,color:scheme.onSurface,fontWeight:FontWeight.bold,fontSize:long?11:14))));
            }))),
            SizedBox(height:19,child:FittedBox(fit:BoxFit.scaleDown,child:Text(money(p['units'][0]['price']),
              style:TextStyle(color:priceInk,fontWeight:FontWeight.bold,fontSize:11))))
          ]))),
          if(active)Positioned(top:2,left:2,child:Tooltip(message:'$countLabel ${p["units"][0]["name"]}',
            child:Container(width:30,height:30,alignment:Alignment.center,
            decoration:BoxDecoration(color:const Color(0xff08784d),shape:BoxShape.circle,border:Border.all(color:Colors.white,width:3/density)),
            child:FittedBox(fit:BoxFit.scaleDown,child:Text(countLabel,
              style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.bold))))))
        ])))));
  }
  Widget catalog(List<Map> rows,Set<String> categories)=>Row(children:[
    SizedBox(width:min(100.0,MediaQuery.sizeOf(context).width*.29),child:ListView(
      padding:const EdgeInsets.symmetric(horizontal:16),children:[
      for(final cat in categories)TweenAnimationBuilder<double>(
        key:ValueKey((cat,category==cat?categoryPulse:0)),
        tween:Tween(begin:category==cat&&categoryPulse>0?0.0:1.0,end:1.0),
        duration:const Duration(milliseconds:250),
        builder:(_,t,child)=>Opacity(opacity:t<.4?1-.7*t/.4:.3+.7*(t-.4)/.6,child:child),
        child:InkWell(onTap:()=>setState((){category=cat;categoryPulse++;}),
        child:AnimatedContainer(duration:const Duration(milliseconds:180),padding:const EdgeInsets.symmetric(vertical:4),
          decoration:BoxDecoration(color:category==cat?panel:Colors.transparent,borderRadius:BorderRadius.circular(20/density),
            border:Border.all(width:3/density,color:category==cat?border:Colors.transparent)),
          child:Column(children:[
            roundImage(cat=='الكل'?const Icon(Icons.apps,color:primary,size:32):glyph('hide_image_round',48),60),
            Text(cat,textAlign:TextAlign.center,style:TextStyle(fontSize:11,color:scheme.onSurface))
          ]))))
    ])),
    Expanded(child:rows.isEmpty?Center(child:items.isEmpty&&!busy?TextButton(onPressed:load,child:const Text('تحديث الأصناف')):Text(busy?'':'لا توجد أصناف مطابقة')):
      GridView.builder(padding:const EdgeInsets.symmetric(horizontal:8),key:ValueKey([category,filter,search].join('|')),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,mainAxisExtent:134),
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
    Widget box(String label,String value,{bool editable=false}) {
      final style=TextStyle(color:label=='بعد الخصم'?priceInk:
        label=='الإجمالي قبل الخصم'?(dark?const Color(0xffaabfff):const Color(0xff3f51b5)):label=='الفاتورة'?scheme.onSurfaceVariant:scheme.onSurface,
        fontSize:editable||label=='الإجمالي قبل الخصم'?11:12,
        fontWeight:label=='الفاتورة'?FontWeight.normal:FontWeight.bold);
      final decoration=InputDecoration(isDense:true,label: FittedBox(fit:BoxFit.scaleDown,child:Text(label)),
        labelStyle:const TextStyle(fontSize:12),floatingLabelBehavior:FloatingLabelBehavior.always,
        contentPadding:const EdgeInsets.all(8),border:const OutlineInputBorder());
      return Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:1),child:editable?
        TextField(controller:discount,textAlign:TextAlign.center,keyboardType:const TextInputType.numberWithOptions(decimal:true),
          style:style,onChanged:(_)=>setState((){}),decoration:decoration):
        InputDecorator(decoration:decoration,child:FittedBox(fit:BoxFit.scaleDown,child:Text(value,style:style)))));
    }
    return PopScope(canPop:!scanning&&!busy&&!locked&&cart.isEmpty,onPopInvokedWithResult:(did,result)async{
      if(!did&&scanning){scan();return;}
      if(!did&&!busy&&await confirm('مغادرة الفاتورة',locked?'تحقق من أودو قبل إنشاء فاتورة أخرى.':'سيتم تجاهل السلة الحالية.','مغادرة')&&mounted)Navigator.pop(context);
    },child:Theme(data:ThemeData(
      brightness:scheme.brightness,
      colorScheme:ColorScheme.fromSeed(seedColor:primary,brightness:scheme.brightness)
        .copyWith(primary:dark?const Color(0xffa4c9ff):primary,secondary:const Color(0xffef9745))),
      child:Scaffold(resizeToAvoidBottomInset:false,
      backgroundColor:invoiceSurface,body:Stack(children:[
      SafeArea(child:Column(children:[
        if(busy)const LinearProgressIndicator(),
        if(locked&&!busy)Wrap(children:[TextButton(onPressed:save,child:const Text('إعادة المحاولة بنفس الرقم')),
          TextButton(onPressed:()async{if(await confirm('تحقّق من أودو','قد تكون المسودة محفوظة. هل تحققت من عدم وجودها؟','نعم')&&mounted)setState((){pending=null;resetPricing();});},child:const Text('تصحيح البيانات'))]),
        if(!locked&&customer!=null&&cart.isNotEmpty)Padding(
          padding:const EdgeInsets.fromLTRB(10,4,10,0),
          child:Material(color:dark?(reviewedPriceList==null?const Color(0xff46361d):const Color(0xff13382d)):
              (reviewedPriceList==null?const Color(0xfffff3e0):const Color(0xffe2f4e9)),
            borderRadius:BorderRadius.circular(10),child:Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:Row(children:[
              Icon(reviewedPriceList==null?Icons.info_outline:Icons.check_circle_outline,size:18,color:savings),
              const SizedBox(width:6),
              Expanded(child:Text(reviewedPriceList==null?'أسعار مبدئية · راجع سعر العميل':
                reviewedPriceList!.isEmpty?'تمت مراجعة السعر الأساسي':'قائمة: $reviewedPriceList',
                maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11,fontWeight:FontWeight.w600))),
              TextButton(onPressed:busy||dictating?null:()async{await refreshPricing();},
                child:Text(reviewedPriceList==null?'احتساب':'تحديث السعر',style:const TextStyle(fontSize:11))),
            ])))),
        Expanded(child:AbsorbPointer(absorbing:busy||locked,child:LayoutBuilder(builder:(c,constraints){
          final h=max(570.0,constraints.maxHeight);
          final keyboard=MediaQuery.viewInsetsOf(c).bottom;
          final upper=min(350.0,h-235.0);
          final cartHeight=upper-102.0;
          final available=constraints.maxWidth-72.0-(search.isNotEmpty&&!dictating?48.0:0.0);
          final measure=TextPainter(text:TextSpan(text:input.text,style:const TextStyle(fontSize:15)),
            textScaler:MediaQuery.textScalerOf(c),textDirection:TextDirection.rtl,maxLines:5)
            ..layout(maxWidth:max(32.0,available/(mode==1&&status.isNotEmpty?2:1)-26));
          final fieldHeight=min(max(49.0,measure.height+26),h-upper-100);
          measure.dispose();
          final lower=min(200.0,h-upper-55-((mode==0||mode==1)?fieldHeight:0.0));
          return SingleChildScrollView(padding:EdgeInsets.only(bottom:keyboard),child:SizedBox(height:h,child:Stack(children:[
            Column(children:[
            SizedBox(height:upper,child:AbsorbPointer(absorbing:dictating,child:Column(children:[
              SizedBox(height:50,child:Padding(padding:const EdgeInsets.symmetric(horizontal:8),
                child:Row(textDirection:TextDirection.ltr,children:[box('الفاتورة',invoice),box('بعد الخصم',money(net)),
                box('خصم ممنوح','',editable:true),box('الإجمالي قبل الخصم',money(subtotal))]))),
              Expanded(child:scanning?Padding(padding:const EdgeInsets.all(8),child:scanner()):const SizedBox.shrink()),
              SizedBox(height:52,child:Padding(padding:const EdgeInsets.symmetric(horizontal:14,vertical:2),
                child:Row(textDirection:TextDirection.ltr,children:[
                  FilledButton(onLongPress:()=>showDialog<void>(context:context,builder:(c)=>AlertDialog(
                    title:const Text('ملاحظة'),content:TextField(controller:note,maxLength:500,maxLines:4),
                    actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('تم'))])),
                    style:FilledButton.styleFrom(backgroundColor:const Color(0xff336192),foregroundColor:Colors.white,minimumSize:const Size(70,40),shape:const StadiumBorder(),
                    padding:const EdgeInsets.all(8)),onPressed:save,child:const Text('حفظ',style:TextStyle(fontSize:12,fontWeight:FontWeight.bold))),
                  Expanded(child:FilledButton(style:FilledButton.styleFrom(backgroundColor:const Color(0xff336192),foregroundColor:Colors.white,minimumSize:const Size(0,40),padding:const EdgeInsets.symmetric(horizontal:6),shape:const StadiumBorder()),onPressed:chooseCustomer,child:Text(customer?['name']??'اسم العميل',maxLines:1,
                    overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,fontWeight:FontWeight.normal)))),
                  IconButton(tooltip:'تبديل البحث والفلاتر',padding:EdgeInsets.zero,icon:glyph('keyboar',48),
                    onPressed:(){FocusScope.of(context).unfocus();setState((){mode=(mode+1)%4;});}),
                  SizedBox(width:60,child:IconButton(tooltip:'الباركود',padding:EdgeInsets.zero,
                    icon:scanning?const Icon(Icons.no_photography_rounded):glyph('barcode_round2',48),onPressed:scan))
                ])))
            ]))),
            AnimatedSize(duration:const Duration(milliseconds:200),child:Column(children:[
              if(mode==0||mode==1)SizedBox(height:fieldHeight,child:Material(elevation:8,color:panel,child:Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:Row(textDirection:TextDirection.ltr,children:[
                if(mode==1&&status.isNotEmpty)Expanded(child:TweenAnimationBuilder<int>(key:ValueKey(status),
                  tween:IntTween(begin:0,end:status.length),duration:Duration(milliseconds:30*status.length),
                  builder:(_,i,__)=>Text(status.substring(0,i),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11)))),
                Expanded(child:TextField(readOnly:dictating,controller:input,minLines:1,maxLines:5,maxLength:500,onChanged:(v)=>setState(()=>search=v.trim()),
                  textDirection:TextDirection.rtl,style:TextStyle(fontSize:15,color:scheme.onSurface),
                  decoration:InputDecoration(hintText:dictating?'تحدث الآن…':'اكتب اصنافك هنا واترك الباقي عليا',counterText:'',isDense:true,
                    contentPadding:EdgeInsets.all(12),border:OutlineInputBorder(borderRadius:BorderRadius.all(Radius.circular(24)))))),
                const SizedBox(width:8),
                InlineDictation(controller:input,enabled:!busy&&!locked&&!scanning,
                  idleIcon:glyph('keyboard_voice_round',45),
                  onActive:(value){if(mounted)setState(()=>dictating=value);},
                  onText:(text)=>setState(()=>search=text.trim())),
                if(search.isNotEmpty&&!dictating)IconButton(padding:EdgeInsets.zero,icon:glyph('send_round1',40),onPressed:ai)
              ])))),
              if(mode==0||mode==2)Row(children:[
                for(final f in ['الأحدث','الأكثر','روتين اليوم','روتين الموسم'])Expanded(flex:f.startsWith('روتين')?3:2,child:InkWell(
                  onTap:()=>setState(()=>filter=filter==f?'':f),child:SizedBox(height:38,child:FittedBox(fit:BoxFit.scaleDown,child:Row(children:[
                    Checkbox(visualDensity:VisualDensity.compact,materialTapTargetSize:MaterialTapTargetSize.shrinkWrap,value:filter==f,onChanged:(v)=>setState(()=>filter=v==true?f:'')),
                    Text(f,style:TextStyle(fontSize:12))
                  ])))))])
            ])),
            AnimatedContainer(duration:const Duration(milliseconds:550),curve:const Cubic(.2,.8,.2,1),height:scanning?lower:0),
            Expanded(child:AbsorbPointer(absorbing:dictating,child:catalog(rows,categories))),
          ]),
          AnimatedPositioned(left:8,right:8,top:scanning?upper+((mode==0||mode==1)?fieldHeight:0.0)+((mode==0||mode==2)?38.0:0.0):50.0,
            height:scanning?lower:cartHeight,curve:const Cubic(.2,.8,.2,1),duration:const Duration(milliseconds:550),
            child:ColoredBox(color:invoiceSurface,child:AbsorbPointer(absorbing:dictating,child:ListView.builder(padding:const EdgeInsets.fromLTRB(8,6,8,8),key:basketKey,controller:listScroll,itemCount:cart.length,
              findChildIndexCallback:(key){
                if(key is! ObjectKey)return null;
                final i=cart.indexWhere((line)=>identical(line,key.value));
                return i<0?null:i;
              },itemBuilder:(_,i)=>cartRow(cart[i],i)))))
          ])));
        })))
      ])),
      if(startPoint!=null&&!busy&&!MediaQuery.disableAnimationsOf(context))flying()
    ]))));
  }
}


// Original NewProject36 VectorDrawable contours in their 24-unit viewport.
class _InvoiceGlyph extends CustomPainter {
  final String name;
  final Color? tint;
  const _InvoiceGlyph(this.name, this.tint);
  @override void paint(Canvas canvas,Size size){
    canvas.scale(size.width/24,size.height/24);
    switch(name){
      case 'edit_note_round':
        canvas.drawPath(Path()
          ..moveTo(14.0,11.0)
          ..cubicTo(14.0,11.55,13.55,12.0,13.0,12.0)
          ..lineTo(4.0,12.0)
          ..cubicTo(3.45,12.0,3.0,11.55,3.0,11.0)
          ..cubicTo(3.0,10.45,3.45,10.0,4.0,10.0)
          ..lineTo(13.0,10.0)
          ..cubicTo(13.55,10.0,14.0,10.45,14.0,11.0)
          ..close()
          ..moveTo(3.0,7.0)
          ..cubicTo(3.0,7.55,3.45,8.0,4.0,8.0)
          ..lineTo(13.0,8.0)
          ..cubicTo(13.55,8.0,14.0,7.55,14.0,7.0)
          ..cubicTo(14.0,6.45,13.55,6.0,13.0,6.0)
          ..lineTo(4.0,6.0)
          ..cubicTo(3.45,6.0,3.0,6.45,3.0,7.0)
          ..close()
          ..moveTo(10.0,15.0)
          ..cubicTo(10.0,14.45,9.55,14.0,9.0,14.0)
          ..lineTo(4.0,14.0)
          ..cubicTo(3.45,14.0,3.0,14.45,3.0,15.0)
          ..cubicTo(3.0,15.55,3.45,16.0,4.0,16.0)
          ..lineTo(9.0,16.0)
          ..cubicTo(9.55,16.0,10.0,15.55,10.0,15.0)
          ..close()
          ..moveTo(18.01,12.87)
          ..lineTo(18.72,12.16)
          ..cubicTo(18.9068,11.9728,19.1605,11.8676,19.425,11.8676)
          ..cubicTo(19.6895,11.8676,19.9432,11.9728,20.13,12.16)
          ..lineTo(20.84,12.87)
          ..cubicTo(21.23,13.26,21.23,13.89,20.84,14.28)
          ..lineTo(20.13,14.99)
          ..lineTo(18.01,12.87)
          ..close()
          ..moveTo(17.3,13.58)
          ..lineTo(12.14,18.74)
          ..cubicTo(12.05,18.83,12.0,18.95,12.0,19.09)
          ..lineTo(12.0,20.5)
          ..cubicTo(12.0,20.78,12.22,21.0,12.5,21.0)
          ..lineTo(13.91,21.0)
          ..cubicTo(14.04,21.0,14.17,20.95,14.26,20.85)
          ..lineTo(19.42,15.69)
          ..lineTo(17.3,13.58)
          ..lineTo(17.3,13.58)
          ..close()
        ,Paint()..color=tint ?? const Color(0xff9E9E9E));
        break;
      case 'hide_image_round':
        canvas.drawPath(Path()
          ..moveTo(19.0,3.0)
          ..lineTo(5.83,3.0)
          ..lineTo(21.0,18.17)
          ..lineTo(21.0,5.0)
          ..cubicTo(21.0,3.9,20.1,3.0,19.0,3.0)
          ..close()
          ..moveTo(3.51,3.51)
          ..cubicTo(3.1206,3.1206,2.4894,3.1206,2.1,3.51)
          ..cubicTo(1.7106,3.8994,1.7106,4.5306,2.1,4.92)
          ..lineTo(3.0,5.83)
          ..lineTo(3.0,19.0)
          ..cubicTo(3.0,20.1,3.9,21.0,5.0,21.0)
          ..lineTo(18.17,21.0)
          ..lineTo(19.07,21.9)
          ..cubicTo(19.4594,22.2894,20.0906,22.2894,20.48,21.9)
          ..cubicTo(20.8694,21.5106,20.8694,20.8794,20.48,20.49)
          ..lineTo(3.51,3.51)
          ..close()
          ..moveTo(7.0,17.0)
          ..cubicTo(6.8106,17.0,6.6375,16.893,6.5528,16.7236)
          ..cubicTo(6.4681,16.5542,6.4864,16.3515,6.6,16.2)
          ..lineTo(8.6,13.53)
          ..cubicTo(8.8,13.26,9.2,13.26,9.4,13.53)
          ..lineTo(11.25,16.0)
          ..lineTo(12.07,14.9)
          ..lineTo(14.17,17.0)
          ..lineTo(7.0,17.0)
          ..close()
        ,Paint()..color=tint ?? const Color(0xff9E9E9E));
        break;
      case 'keyboar':
        canvas.drawPath(Path()
          ..moveTo(17.29,5.71)
          ..cubicTo(17.1032,5.5228,16.8495,5.4176,16.585,5.4176)
          ..cubicTo(16.3205,5.4176,16.0668,5.5228,15.88,5.71)
          ..lineTo(12.0,9.58)
          ..lineTo(8.11,5.7)
          ..cubicTo(7.7206,5.3106,7.0894,5.3106,6.7,5.7)
          ..cubicTo(6.3106,6.0894,6.3106,6.7206,6.7,7.11)
          ..lineTo(11.29,11.7)
          ..cubicTo(11.68,12.09,12.31,12.09,12.7,11.7)
          ..lineTo(17.29,7.11)
          ..cubicTo(17.4771,6.9251,17.5824,6.673,17.5824,6.41)
          ..cubicTo(17.5824,6.147,17.4771,5.8949,17.29,5.71)
          ..lineTo(17.29,5.71)
          ..close()
        ,Paint()..color=tint ?? const Color(0xff616161));
        canvas.drawPath(Path()
          ..moveTo(17.29,12.3)
          ..cubicTo(17.1032,12.1128,16.8495,12.0076,16.585,12.0076)
          ..cubicTo(16.3205,12.0076,16.0668,12.1128,15.88,12.3)
          ..lineTo(12.0,16.17)
          ..lineTo(8.12,12.29)
          ..cubicTo(7.7306,11.9006,7.0994,11.9006,6.71,12.29)
          ..cubicTo(6.3206,12.6794,6.3206,13.3106,6.71,13.7)
          ..lineTo(11.3,18.29)
          ..cubicTo(11.69,18.68,12.32,18.68,12.71,18.29)
          ..lineTo(17.3,13.7)
          ..cubicTo(17.6822,13.31,17.6777,12.6845,17.29,12.3)
          ..lineTo(17.29,12.3)
          ..close()
        ,Paint()..color=tint ?? const Color(0xff616161));
        break;
      case 'barcode_round2':
        canvas.drawPath(Path()
          ..moveTo(2.0,6.0)
          ..lineTo(3.0,6.0)
          ..lineTo(3.0,18.0)
          ..lineTo(2.0,18.0)
          ..lineTo(2.0,6.0)
          ..close()
          ..moveTo(4.0,6.0)
          ..lineTo(6.0,6.0)
          ..lineTo(6.0,18.0)
          ..lineTo(4.0,18.0)
          ..lineTo(4.0,6.0)
          ..close()
          ..moveTo(8.0,6.0)
          ..lineTo(9.0,6.0)
          ..lineTo(9.0,18.0)
          ..lineTo(8.0,18.0)
          ..lineTo(8.0,6.0)
          ..close()
          ..moveTo(10.0,6.0)
          ..lineTo(13.0,6.0)
          ..lineTo(13.0,18.0)
          ..lineTo(10.0,18.0)
          ..lineTo(10.0,6.0)
          ..close()
          ..moveTo(14.0,6.0)
          ..lineTo(15.0,6.0)
          ..lineTo(15.0,18.0)
          ..lineTo(14.0,18.0)
          ..lineTo(14.0,6.0)
          ..close()
          ..moveTo(17.0,6.0)
          ..lineTo(18.0,6.0)
          ..lineTo(18.0,18.0)
          ..lineTo(17.0,18.0)
          ..lineTo(17.0,6.0)
          ..close()
          ..moveTo(19.0,6.0)
          ..lineTo(20.0,6.0)
          ..lineTo(20.0,18.0)
          ..lineTo(19.0,18.0)
          ..lineTo(19.0,6.0)
          ..close()
          ..moveTo(21.0,6.0)
          ..lineTo(22.0,6.0)
          ..lineTo(22.0,18.0)
          ..lineTo(21.0,18.0)
          ..lineTo(21.0,6.0)
          ..close()
        ,Paint()..color=tint ?? const Color(0xff212121));
        break;
      case 'send_round1':
        canvas.drawPath(Path()
          ..moveTo(3.4,20.4)
          ..lineTo(20.85,12.92)
          ..cubicTo(21.2188,12.7629,21.4581,12.4008,21.4581,12.0)
          ..cubicTo(21.4581,11.5992,21.2188,11.2371,20.85,11.08)
          ..lineTo(3.4,3.6)
          ..cubicTo(3.093,3.4661,2.7393,3.496,2.4591,3.6794)
          ..cubicTo(2.1789,3.8628,2.0101,4.1751,2.01,4.51)
          ..lineTo(2.0,9.12)
          ..cubicTo(2.0,9.62,2.37,10.05,2.87,10.11)
          ..lineTo(17.0,12.0)
          ..lineTo(2.87,13.88)
          ..cubicTo(2.37,13.95,2.0,14.38,2.0,14.88)
          ..lineTo(2.01,19.49)
          ..cubicTo(2.01,20.2,2.74,20.69,3.4,20.4)
          ..lineTo(3.4,20.4)
          ..close()
        ,Paint()..color=tint ?? const Color(0xff424242));
        break;
      case 'keyboard_voice_round':
        canvas.drawPath(Path()
          ..moveTo(12.0,15.0)
          ..cubicTo(13.66,15.0,14.99,13.66,14.99,12.0)
          ..lineTo(15.0,6.0)
          ..cubicTo(15.0,4.34,13.66,3.0,12.0,3.0)
          ..cubicTo(10.34,3.0,9.0,4.34,9.0,6.0)
          ..lineTo(9.0,12.0)
          ..cubicTo(9.0,13.66,10.34,15.0,12.0,15.0)
          ..close()
          ..moveTo(18.08,12.0)
          ..cubicTo(17.66,12.0,17.31,12.3,17.25,12.71)
          ..cubicTo(16.88,15.32,14.53,17.1,12.0,17.1)
          ..cubicTo(9.47,17.1,7.12,15.33,6.75,12.71)
          ..cubicTo(6.6864,12.301,6.3339,11.9995,5.92,12.0)
          ..cubicTo(5.4,12.0,5.0,12.46,5.07,12.97)
          ..cubicTo(5.53,15.94,8.03,18.27,11.0,18.72)
          ..lineTo(11.0,21.0)
          ..cubicTo(11.0,21.55,11.45,22.0,12.0,22.0)
          ..cubicTo(12.55,22.0,13.0,21.55,13.0,21.0)
          ..lineTo(13.0,18.72)
          ..cubicTo(15.96,18.29,18.47,15.94,18.93,12.97)
          ..cubicTo(18.9626,12.7251,18.8879,12.478,18.725,12.2922)
          ..cubicTo(18.5622,12.1064,18.3271,11.9999,18.08,12.0)
          ..lineTo(18.08,12.0)
          ..close()
        ,Paint()..color=tint ?? const Color(0xff424242));
        break;
    }
  }
  @override bool shouldRepaint(_InvoiceGlyph oldDelegate)=>name!=oldDelegate.name || tint!=oldDelegate.tint;
}


/// Whole-unit scales derived from Odoo's available stock in the product UoM.
/// Odoo supplies aggregate stock, not independent counts of sealed packages.
class InvoiceUnitScale {
  final int? limit;
  final int? carryTo;
  final int? carrySize;
  const InvoiceUnitScale(this.limit, this.carryTo, this.carrySize);
}

List<InvoiceUnitScale> invoiceUnitScales(List<Map> units, num? stock) {
  final factors = [for (final u in units) u['factor'] as num];
  int? capacity(int i) {
    if (stock == null) return null;
    final f = factors[i];
    if (!f.isFinite || f <= 0 || !stock.isFinite || stock <= 0) return 0;
    return (stock / f).clamp(0, 10000000000).floor();
  }
  return List.generate(units.length, (i) {
    final available = capacity(i);
    if (available == 0) return const InvoiceUnitScale(0, null, null);
    int? next;
    for (var j = 0; j < factors.length; j++) {
      if (factors[j] > factors[i] && capacity(j) != 0 &&
          (next == null || factors[j] < factors[next])) next = j;
    }
    if (next != null) {
      final ratio = factors[next] / factors[i];
      if (ratio.isFinite && ratio >= 2 && ratio <= 1e10) {
        final whole = ratio.round();
        if ((ratio - whole).abs() < 1e-8) {
          return InvoiceUnitScale(available == null ? whole - 1 : min(available, whole - 1), next, whole);
        }
      }
    }
    return InvoiceUnitScale(available, null, null);
  });
}

/// Carry only between exact integer conversion factors, never guess a package size.
List<num?> invoiceCarryQuantities(List<num?> input, List<Map> units, List<InvoiceUnitScale> scales) {
  final result = List<num?>.of(input);
  final order = List.generate(units.length, (i) => i)
    ..sort((a,b) => (units[a]['factor'] as num).compareTo(units[b]['factor'] as num));
  for (final i in order) {
    final next = scales[i].carryTo, size = scales[i].carrySize, qty = result[i];
    if (next == null || size == null || qty == null || !qty.isFinite ||
        qty < size || result[next] == null) continue;
    final carry = (qty / size).floor();
    result[i] = qty - carry * size;
    result[next] = result[next]! + carry;
  }
  return result;
}

num? parseInvoiceQuantity(String raw) {
  final text = raw.trim().replaceAll('٫', '.').replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
    final digit = match[0]!.codeUnitAt(0);
    return (digit - (digit >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
  });
  if (!RegExp(r'^(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)$').hasMatch(text)) return null;
  final n = num.tryParse(text);
  return n != null && n.isFinite && n <= 1e10 ? n : null;
}

class InvoiceCartUnitsDialog extends StatefulWidget {
  final String title, currency;
  final String? priceNote, baseUnit;
  final List<Map> units;
  final List<num> initial;
  final num? available;
  final int maxLines;
  final bool gift;
  final String Function(num) money;
  final Widget Function() image;
  const InvoiceCartUnitsDialog({required this.title, required this.currency,
    required this.units, required this.initial, required this.available,
    required this.maxLines, required this.gift, required this.money, required this.image, this.priceNote, this.baseUnit});
  @override
  State<InvoiceCartUnitsDialog> createState() => _CartUnitsDialogState();
}

class _CartUnitsDialogState extends State<InvoiceCartUnitsDialog> {
  static const green = Color(0xff08784d);
  // A package boundary is not a stock limit. Preserve the exact units on
  // open, on each keystroke, and on save unless the merchant requests packing.
  late final List<num?> values = List<num?>.of(widget.initial);
  late final List<TextEditingController> inputs = [
    for (final n in values) TextEditingController(text: format(n ?? 0))
  ];
  bool enabled(int i) {
    final factor = widget.units[i]['factor'] as num;
    return factor.isFinite && factor > 0;
  }

  // The chart shows whole units. The field also accepts fractional amounts.
  int chartRange(int i) {
    if (!enabled(i)) return 0;
    final available = widget.available;
    final cap = available == null ? 24 : (available / widget.units[i]['factor']).clamp(0, 1e10).floor();
    return max(1, max(cap.toInt(), quantity(i).ceil()));
  }

  bool inRange(int i) => values[i] != null && (enabled(i) || values[i] == 0)
      && quantity(i).isFinite && quantity(i) >= 0 && quantity(i) <= 1e10;

  String format(num n) => n.toString().replaceFirst(RegExp(r'\.0$'), '');
  num quantity(int i) => values[i] ?? 0;
  num get used => List.generate(values.length, (i) => quantity(i) * widget.units[i]['factor'])
      .fold<num>(0, (a, b) => a + b);
  num get total => widget.gift ? 0 : List.generate(values.length, (i) => quantity(i) * widget.units[i]['price'])
      .fold<num>(0, (a, b) => a + b);
  int get selected => values.where((n) => n != null && n > 0).length;
  String? get problem {
    if (!List.generate(values.length, inRange).every((v) => v)) return 'أدخل عددًا صحيحًا أو عشريًا في كل خانة، أو 0 لإزالة الوحدة.';
    if (!used.isFinite || !total.isFinite || used > 1e10 || total > 1e10) return 'راجع إجمالي الكمية والمبلغ.';
    if (selected > widget.maxLines) return 'تجاوزت الحد المسموح لبنود الفاتورة.';
    if (widget.available != null && used > widget.available!) return 'المجموع أكبر من المتاح. خفّض إحدى الكميات.';
    return null;
  }

  @override
  void dispose() {
    for (final controller in inputs) {
      controller.dispose();
    }
    super.dispose();
  }

  void writeQuantity(int i, num n) {
    values[i] = n;
    final text = format(n);
    inputs[i].value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  void setQuantity(int i, num n) {
    if (!enabled(i) || !n.isFinite || n < 0 || n > 1e10) return;
    setState(() => writeQuantity(i, n));
  }

  void typeQuantity(int i, String text) => setState(() => values[i] = parseInvoiceQuantity(text));

  void drag(int i, double y, double height) {
    if (!enabled(i)) return;
    final fraction = ((height - 20 - y) / (height - 40)).clamp(0.0, 1.0);
    setQuantity(i, (fraction * chartRange(i)).round());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final ink = dark ? const Color(0xffa4c9ff) : const Color(0xff12528e);
    final ranges = List.generate(values.length, chartRange);
    final warning = problem;
    final packed = invoiceCarryQuantities(values, widget.units, invoiceUnitScales(widget.units, widget.available));
    final canPack = warning == null && values.asMap().keys.any((i) => packed[i] != values[i]);
    final summary = [
      for (var i = 0; i < values.length; i++)
        if (quantity(i) > 0)
          '${format(quantity(i))} ${widget.units[i]["name"]} بقيمة ${widget.money(widget.gift ? 0 : quantity(i) * widget.units[i]["price"])}'
    ].join('، ');
    final width = min(450.0, MediaQuery.sizeOf(context).width - 40);
    final columnWidth = max(106.0, (width - 24) / widget.units.length);
    final chartWidth = columnWidth * widget.units.length;
    final height = MediaQuery.sizeOf(context).height < 600 ? 190.0 : 248.0;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        scrollable: true,
        backgroundColor: dark ? colors.surfaceContainer : Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        title: Text(widget.title, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: SizedBox(width: width - 24, child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.gift) Text('كميات الهدية فقط', style: TextStyle(color: ink, fontWeight: FontWeight.bold)),
          Text(summary.isEmpty ? 'اسحب الدوائر لتحديد الكميات' : summary,
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          const SizedBox(height: 5),
          Text('الإجمالي: ${widget.money(total)} ${widget.currency}',
            style: TextStyle(fontSize: 16, color: dark ? colors.primary : green, fontWeight: FontWeight.bold)),
          if (widget.available != null)
            Text('المطلوب ${format(used)} من ${format(widget.available!)} ${widget.baseUnit ?? ''}',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12,
                color: used > widget.available! ? colors.error : colors.onSurfaceVariant)),
          if (widget.units.length == 1)
            const Text('هذه هي الوحدة الوحيدة المرتبطة بالصنف في أودو.', textAlign: TextAlign.center),
          if (chartWidth > width - 23)
            const Text('اسحب أفقيًا لبقية الوحدات', style: TextStyle(fontSize: 12)),
          if(widget.priceNote!=null)Text(widget.priceNote!,textAlign:TextAlign.center,
            style:TextStyle(fontSize:11,color:colors.onSurfaceVariant)),
          const SizedBox(height: 10),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: chartWidth,
            child: Column(children: [
              Row(children: [
                for (var i = 0; i < widget.units.length; i++)
                  SizedBox(width: columnWidth, child: Column(children: [
                    Text(widget.units[i]['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: enabled(i) ? colors.onSurface : Colors.grey)),
                    Text('0–${ranges[i]}', textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: enabled(i) ? ink : Colors.grey, fontWeight: FontWeight.w700)),
                    Text(widget.money(widget.units[i]['price'] as num), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant)),
                  ])),
              ]),
              SizedBox(height: height, child: Stack(children: [
                Positioned.fill(child: CustomPaint(painter: _QuantityChart(ink: ink, tickColor: colors.onSurfaceVariant,
                  quantities: [for (var i = 0; i < values.length; i++) quantity(i)],
                  ranges: List.of(ranges), columnWidth: columnWidth))),
                Positioned.fill(child: Row(children: [
                  for (var i = 0; i < widget.units.length; i++)
                    SizedBox(width: columnWidth, child: Semantics(
                      label: widget.units[i]['name'].toString(), slider: true, enabled: enabled(i),
                      value: format(quantity(i)),
                      increasedValue: enabled(i) && quantity(i) + 1 <= 1e10 ? format(quantity(i)+1) : null,
                      decreasedValue: enabled(i) && quantity(i) > 0 ? format(max(0, quantity(i)-1)) : null,
                      onIncrease: enabled(i) && quantity(i) + 1 <= 1e10 ? () => setQuantity(i, quantity(i) + 1) : null,
                      onDecrease: enabled(i) && quantity(i) > 0 ? () => setQuantity(i, max(0, quantity(i) - 1)) : null,
                      child: GestureDetector(behavior: HitTestBehavior.opaque,
                        onTapUp: enabled(i) ? (d) => drag(i, d.localPosition.dy, height) : null,
                        onVerticalDragStart: enabled(i) ? (d) => drag(i, d.localPosition.dy, height) : null,
                        onVerticalDragUpdate: enabled(i) ? (d) => drag(i, d.localPosition.dy, height) : null,
                        child: const SizedBox.expand()),
                    )),
                ])),
              ])),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < widget.units.length; i++)
                  SizedBox(width: columnWidth, child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(children: [
                      ClipRRect(borderRadius: BorderRadius.circular(7),
                        child: SizedBox(width: 32, height: 32, child: Opacity(opacity: enabled(i) ? 1 : .35, child: widget.image()))),
                      const SizedBox(height: 5),
                      TextField(key: ValueKey('invoice-qty-${widget.units[i]["id"]}'), controller: inputs[i],
                        onTap: () => inputs[i].selection = TextSelection(baseOffset: 0, extentOffset: inputs[i].text.length),
                        enabled: enabled(i) || quantity(i) > 0, onChanged: (s) => typeQuantity(i, s),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.center, textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(isDense: true, labelText: 'العدد',
                          labelStyle: const TextStyle(fontSize: 10),
                          errorText: inRange(i) ? null : '!',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)))),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        IconButton(tooltip: 'نقص وحدة', iconSize: 21, padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                          onPressed: enabled(i) && quantity(i) > 0 ? () => setQuantity(i, max(0, quantity(i) - 1)) : null,
                          icon: const Icon(Icons.remove)),
                        IconButton(tooltip: 'زيادة وحدة', iconSize: 21, padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                          onPressed: enabled(i) && quantity(i) + 1 <= 1e10 ? () => setQuantity(i, quantity(i) + 1) : null,
                          icon: const Icon(Icons.add)),
                      ]),
                    ]),
                  )),
              ]),
            ]),
          )),
          if (widget.available == null) const Text('المخزون غير متتبع لهذا الصنف.', style: TextStyle(fontSize: 11, color: Colors.grey)),
          if (canPack) TextButton.icon(icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('تجميع في وحدات أكبر'), onPressed: () => setState(() {
              for (var i = 0; i < packed.length; i++) {
                if (values[i] != packed[i]) writeQuantity(i, packed[i]!);
              }
            })),
          if (warning != null) Padding(padding: const EdgeInsets.only(top: 8),
            child: Text(warning, textAlign: TextAlign.center,
              style: TextStyle(color: colors.error, fontSize: 12))),
        ])),
        actions: [
          Row(children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            const SizedBox(width: 8),
            Expanded(child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white,
                minimumSize: const Size(0, 46), shape: const StadiumBorder()),
              onPressed: warning == null ? () => Navigator.pop(context, values.cast<num>().toList()) : null,
              child: Text(selected == 0 ? 'حذف الكميات' : 'حفظ',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)))),
          ]),
        ],
      ),
    );
  }
}

class _QuantityChart extends CustomPainter {
  final List<num> quantities;
  final List<int> ranges;
  final double columnWidth;
  final Color ink, tickColor;
  const _QuantityChart({required this.ink, required this.tickColor, required this.quantities, required this.ranges, required this.columnWidth});

  @override
  void paint(Canvas canvas, Size size) {
    const top = 20.0;
    final bottom = size.height - 20;
    final points = <Offset>[];
    void label(String text, Offset at, double font, Color color, {double? maxWidth}) {
      final p = TextPainter(text: TextSpan(text: text, style: TextStyle(fontSize: font,
        color: color, fontWeight: FontWeight.w600)), textDirection: TextDirection.ltr,
        maxLines: 1, ellipsis: '…')..layout(maxWidth: maxWidth ?? double.infinity);
      p.paint(canvas, at - Offset(p.width / 2, p.height / 2));
      p.dispose();
    }
    for (var i = 0; i < ranges.length; i++) {
      final x = size.width - columnWidth * (i + .5);
      canvas.drawLine(Offset(x, top), Offset(x, bottom),
        Paint()..color = ranges[i] == 0 ? const Color(0xffe2e4e7) : const Color(0xffb8c5ce)..strokeWidth = 7..strokeCap = StrokeCap.round);
      final range = ranges[i];
      if (range == 0) {
        points.add(Offset(x, bottom));
        continue;
      }
      final tickStep = max(1, (range / 10).ceil());
      for (var tick = 0; tick <= range; tick += tickStep) {
        final y = bottom - (bottom - top) * tick / range;
        canvas.drawLine(Offset(x + 5, y), Offset(x + 9, y),
          Paint()..color = const Color(0xff8293a0)..strokeWidth = 1);
        label('$tick', Offset(x + 20, y), 8, tickColor, maxWidth: 24);
      }
      points.add(Offset(x, bottom - (bottom - top) * (quantities[i] / range).clamp(0.0, 1.0)));
    }
    if (points.length > 1) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i=1;i<points.length;i++) {
        if (ranges[i-1] == 0 || ranges[i] == 0) {
          path.moveTo(points[i].dx, points[i].dy);
        } else {
          path.lineTo(points[i].dx, points[i].dy);
        }
      }
      canvas.drawPath(path, Paint()..color = ink..strokeWidth = 3
        ..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    }
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      canvas.drawCircle(p, 17, Paint()..color = ranges[i] == 0 ? const Color(0xff67727c) : quantities[i] == 0 ? const Color(0xff476782) : const Color(0xff12528e));
      canvas.drawCircle(p, 17, Paint()..color = Colors.white..strokeWidth = 1.3..style = PaintingStyle.stroke);
      label(quantities[i].toString().replaceFirst(RegExp(r'\.0$'), ''), p, 12, Colors.white, maxWidth: 31);
    }
  }
  @override
  bool shouldRepaint(covariant _QuantityChart oldDelegate) => true;
}

