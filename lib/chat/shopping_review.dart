part of 'remote_catalog_panel.dart';

/// Only an exact, unambiguous match from this merchant can be proposed.
class ShoppingMatch {
  final AssistantProduct? product;
  final SaleUnit? unit;
  final String? reason;
  const ShoppingMatch._(this.product,this.unit):reason=null;
  const ShoppingMatch.skip(this.reason):product=null,unit=null;

  factory ShoppingMatch.find(ShoppingHint hint,RemoteCatalogPage page,
      {required bool allowUnits,required Set<int> inCart}){
    if(page.next!=null)return const ShoppingMatch.skip('نتائج متعددة الصفحات. اختر الصنف يدويًا.');
    final exact=page.products.where((p)=>simplifyArabic(p.name)==simplifyArabic(hint.name));
    if(exact.isEmpty)return const ShoppingMatch.skip('لم أجد اسمًا مطابقًا. راجع نتائج البحث.');
    if(exact.length!=1)return const ShoppingMatch.skip('أكثر من صنف بنفس الاسم. اختر بنفسك.');
    final p=exact.single;
    if(inCart.contains(p.id))return const ShoppingMatch.skip('موجود في السلة. احتفظت بكميتك.');
    if(p.availability=='out_of_stock')return const ShoppingMatch.skip('نفد المخزون حسب آخر تحديث.');
    if(hint.unit.isEmpty)return const ShoppingMatch.skip('حدّد الوحدة يدويًا في الكتالوج.');
    final base=hint.matchesUnit(p.unit);
    final others=p.saleUnits.where((u)=>u.id!=p.baseUnitId&&hint.matchesUnit(u.name));
    if((base?1:0)+others.length!=1||(!base&&!allowUnits)){
      return const ShoppingMatch.skip('وحدة البيع غير مطابقة أو ملتبسة.');
    }
    return ShoppingMatch._(p,base?null:others.single);
  }
  bool enough(int quantity){
    final available=product?.availableQuantity;
    return available==null||quantity*(unit?.baseQuantity??1)<=available;
  }
}

typedef _CartPick=({AssistantProduct product,SaleUnit? unit,int quantity});

class _ShoppingReview extends StatefulWidget {
  final RemoteCatalogService service;
  final int account;
  final List<ShoppingHint> hints;
  final Set<int> inCart;
  final String cachedQuery;
  final RemoteCatalogPage? cached;
  const _ShoppingReview(this.service,this.account,this.hints,this.inCart,this.cachedQuery,this.cached);
  @override State<_ShoppingReview> createState()=>_ShoppingReviewState();
}

class _ShoppingReviewState extends State<_ShoppingReview> with WidgetsBindingObserver {
  final pages=<String,RemoteCatalogPage>{};
  final results=<int,ShoppingMatch>{};
  final selected=<int>{},failed=<int>{};
  late final quantities=[for(final h in widget.hints)h.quantity];
  bool loading=true,hidden=false;
  int get capacity=>50-widget.inCart.length;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if(widget.cached!=null)pages[widget.cachedQuery]=widget.cached!;
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&!hidden)match();});
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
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
  Future<void> match()async{
    final missed=<String>{};
    final ids={for(final hit in results.values)if(hit.product!=null)hit.product!.id};
    for(var i=0;i<widget.hints.length;i++){
      if(!mounted||hidden||results.containsKey(i))continue;
      final hint=widget.hints[i];
      final name=hint.name;
      if(!pages.containsKey(name)&&!missed.contains(name)){
        try{
          pages[name]=await widget.service.remoteCatalog(widget.account,name);
        }catch(_){missed.add(name);}
      }
      if(!mounted||hidden||ModalRoute.of(context)?.isCurrent!=true)return;
      final page=pages[name];
      if(page==null){
        setState(()=>failed.add(i));
        continue;
      }
      var hit=ShoppingMatch.find(hint,page,allowUnits:widget.service is RemoteUnitOrderService,inCart:widget.inCart);
      final product=hit.product;
      if(product!=null&&!ids.add(product.id)){
        hit=const ShoppingMatch.skip('صنف مكرر. عدّل كمية السطر الأول إذا لزم.');
      }
      setState((){
        results[i]=hit;
        if(hit.product?.availability=='available'&&hit.enough(quantities[i])&&selected.length<capacity){
          selected.add(i);
        }
      });
    }
    if(mounted&&!hidden)setState(()=>loading=false);
  }
  void commit(){
    if(loading||hidden||selected.isEmpty||selected.length>capacity)return;
    final picks=<_CartPick>[];
    for(final i in selected.toList()..sort()){
      final hit=results[i]!;
      if(hit.product==null||!hit.enough(quantities[i]))return;
      picks.add((product:hit.product!,unit:hit.unit,quantity:quantities[i]));
    }
    Navigator.pop(context,picks);
  }

  Widget line(int i){
    final hint=widget.hints[i],hit=results[i];
    final product=hit?.product;
    final colors=Theme.of(context).colorScheme;
    if(product==null||hit==null){
      final retry=failed.contains(i);
      return Card(child:ListTile(
        leading:Icon(retry?Icons.cloud_off_outlined:hit==null?Icons.hourglass_empty:Icons.info_outline),
        title:Text(hint.label),subtitle:Text(retry?'تعذّر الاتصال بالتاجر.':hit?.reason??'جارٍ البحث…')));
    }
    final enough=hit.enough(quantities[i]);
    final checked=selected.contains(i);
    final unitName=hit.unit?.name??product.unit;
    final stock=product.availableQuantity;
    final stockText=stock==null?(product.availability=='available'?'متوفر حسب آخر تحديث':'التوفر غير مؤكد'):
      'المتاح تقريبًا ${formatOdooQuantity(stock)} ${product.unit}';
    void adjust(int delta)=>setState((){
      quantities[i]+=delta;
      if(!hit.enough(quantities[i]))selected.remove(i);
    });
    return Card(color:checked?colors.secondaryContainer:null,child:Column(children:[
      CheckboxListTile(value:checked,controlAffinity:ListTileControlAffinity.leading,
        onChanged:loading||!enough||(!checked&&selected.length>=capacity)?null:(value)=>setState((){
          if(value==true){selected.add(i);}else{selected.remove(i);}
        }),
        title:Text(product.name),subtitle:Text('طلبت ${hint.quantity} $unitName · $stockText'
          '${hit.unit==null?'':'\nكل $unitName = ${formatOdooQuantity(hit.unit!.baseQuantity)} ${product.unit}'}')),
      if(!enough)Text('الكمية تتجاوز المتاح. خفّضها أو اترك الصنف.',style:TextStyle(color:colors.error)),
      Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        IconButton(tooltip:'إنقاص كمية ${product.name}',onPressed:loading||quantities[i]<=1?null:()=>adjust(-1),
          icon:const Icon(Icons.remove_circle_outline)),
        Flexible(child:Text('${quantities[i]} $unitName',style:Theme.of(context).textTheme.titleMedium)),
        IconButton(tooltip:'زيادة كمية ${product.name}',onPressed:loading||quantities[i]>=100000?null:()=>adjust(1),
          icon:const Icon(Icons.add_circle_outline)),
      ]),
    ]));
  }

  @override Widget build(BuildContext context){
    if(hidden)return const Scaffold(body:SizedBox.shrink());
    final count=widget.hints.length;
    return Scaffold(appBar:AppBar(title:const Text('مراجعة قائمة المشتريات')),
      body:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        LinearProgressIndicator(value:(results.length+failed.length)/count),
        Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
          Text('حساب ${widget.account} · تمت مراجعة ${results.length} من $count',style:Theme.of(context).textTheme.titleMedium),
          const Text('راجع الاختيارات والكميات. التوفر تقديري والسعر النهائي في عرض التاجر.'),
          if(!loading&&failed.isNotEmpty)OutlinedButton.icon(onPressed:(){
            setState((){failed.clear();loading=true;});
            match();
          },icon:const Icon(Icons.refresh),label:const Text('إعادة البحث عن المتعذّر فقط')),
          for(var i=0;i<count;i++)line(i),
          if(selected.length>=capacity)const Text('وصلت إلى حد السلة. ألغِ تحديد صنف لاختيار غيره.'),
        ])),
        Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(
          icon:const Icon(Icons.add_shopping_cart),onPressed:loading||selected.isEmpty?null:commit,
          label:Text('إضافة المحدد للسلة (${selected.length})'))),
      ])));
  }
}
