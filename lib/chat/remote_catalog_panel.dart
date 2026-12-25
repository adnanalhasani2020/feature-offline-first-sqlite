import 'dart:math';
import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'package:matjari_a2ui/business_catalog.dart';
import 'odoo_discuss.dart';
import 'assistant_intents.dart';

part 'shopping_review.dart';

/// Accept Arabic or Latin digits, never round an entered quantity.
num? parseOdooQuantity(String input, int? precision, {num maximum=100000,bool allowZero=false}) {
  var text = input.trim().replaceAll('٫', '.').replaceAll(',', '.');
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    text = text.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
  }
  if (text.length > 32 || !RegExp(r'^[0-9]+([.][0-9]+)?$').hasMatch(text)) return null;
  final fraction = text.contains('.') ? text.split('.').last.replaceFirst(RegExp(r'0+$'), '') : '';
  if (fraction.length > (precision ?? 0)) return null;
  final value = num.tryParse(text);
  if (value == null || !value.isFinite || value < 0 || (!allowZero && value == 0) || value > maximum) return null;
  // Refuse quantities that cannot survive numeric serialization unchanged.
  final whole = text.split('.').first.replaceFirst(RegExp(r'^0+(?=[0-9])'), '');
  final canonical = fraction.isEmpty ? whole : '$whole.$fraction';
  if (formatOdooQuantity(value) != canonical) return null;
  return value == value.truncate() ? value.toInt() : value;
}

String formatOdooQuantity(num value) {
  if (value == value.truncate()) return value.toInt().toString();
  final text = value.toString();
  return text.contains('e') ? value.toStringAsFixed(15).replaceFirst(RegExp(r'0+$'), '') : text;
}

/// Account-scoped catalog and optional native quotation request.
class RemoteCatalogPanel extends StatefulWidget {
  final RemoteCatalogService service;
  final int account;
  final VoidCallback close;
  final bool autoLoad, keepUnconfirmedOpen,standalone;
  final List<ShoppingHint> hints;
  const RemoteCatalogPanel({super.key, required this.service,
    required this.account, required this.close, this.autoLoad = false, this.keepUnconfirmedOpen = false,this.standalone=false, this.hints=const []});
  @override
  State<RemoteCatalogPanel> createState() => _RemoteCatalogPanelState();
}

class _RemoteCatalogPanelState extends State<RemoteCatalogPanel> {
  final query = TextEditingController();
  RemoteCatalogPage? page;
  String term = '';
  ShoppingHint? hint;
  bool firstPage=false,cartFirst=false;
  Future<void> matchList()async{
    if(locked||reviewing||!canOrder||cart.length>=50||widget.hints.isEmpty||widget.hints.length>12)return;
    final token=++generation;
    final account=widget.account;
    final service=widget.service;
    FocusScope.of(context).unfocus();
    final picks=await Navigator.push<List<_CartPick>>(context,MaterialPageRoute(
      builder:(_)=>_ShoppingReview(service,account,widget.hints,cart.keys.toSet(),term,firstPage?page:null)));
    if(!mounted||generation!=token||locked||reviewing||account!=widget.account||
        service!=widget.service||picks==null||picks.isEmpty)return;
    final ids=cart.keys.toSet();
    for(final pick in picks){
      if(!ids.add(pick.product.id)||ids.length>50||
          parseOdooQuantity(pick.quantity.toString(),precision)==null||
          (pick.unit!=null&&!canChooseUnit))return;
    }
    setState((){
      for(final pick in picks){
        final id=pick.product.id;
        cart[id]=pick.product;
        quantities[id]=pick.quantity;
        if(pick.unit!=null)selectedUnits[id]=pick.unit!;
      }
      cartFirst=true;
      receipt=null;
      error=null;
    });
  }
  void findHint(ShoppingHint item) {
    if(locked||reviewing)return;
    hint=item;
    query.text=item.name;
    search();
  }
  Widget suggestions()=>SingleChildScrollView(scrollDirection:Axis.horizontal,
    child:Row(children:[for(final item in widget.hints)
      Padding(padding:const EdgeInsetsDirectional.only(end:6),child:ChoiceChip(
        selected:hint==item&&term==item.name,label:Text(item.label),
        onSelected:locked?null:(_)=>findHint(item)))]));
  Widget? suggestedQuantity(AssistantProduct product){
    final item=hint;
    if(item==null||term!=item.name||!item.matchesUnit(product.unit)||
       cart.containsKey(product.id)||product.availability=='out_of_stock')return null;
    return OutlinedButton.icon(onPressed:locked||cart.length>=50?null:()=>setQuantity(product,item.quantity),
      icon:const Icon(Icons.add_shopping_cart_outlined),label:Text('إضافة ${item.quantity} ${product.unit} من ${product.name}'));
  }

  bool busy = false;
  String? error;
  int generation = 0;
  final cart = <int, AssistantProduct>{};
  final quantities = <int, num>{};
  final selectedUnits=<int,SaleUnit>{};
  String saleUnitName(AssistantProduct p)=>selectedUnits[p.id]?.name??p.unit;
  bool get canChooseUnit=>widget.service is RemoteUnitOrderService;
  int? precision;
  String? requestKey, receipt;
  bool reviewing = false;
  RemoteOrderOptions? options;
  String? fulfillment, paymentMethod;
  static const fulfillmentLabels = {'pickup': 'استلام من المتجر', 'delivery': 'توصيل'};
  static const paymentLabels = {'credit': 'آجل', 'cash': 'نقدي — طلب فقط', 'bank': 'تحويل بنكي — طلب فقط'};

  @override
  void initState() {
    super.initState();
    if (widget.hints.isNotEmpty) {
      hint=widget.hints.first;
      query.text=hint!.name;
    }
    if (widget.autoLoad) search();
  }

  Future<void> review() async {
    if (locked || reviewing || quantities.isEmpty || !canOrder) return;
    final token = ++generation;
    setState(() {busy = true; error = null; options = null; fulfillment = null; paymentMethod = null;});
    try {
      final available = await (widget.service as RemoteOrderService).remoteOrderOptions(widget.account);
      if (!mounted || token != generation) return;
      if (available.fulfillment.isEmpty || available.paymentMethods.isEmpty) {
        setState(() => error = 'لا توجد خيارات دفع واستلام معتمدة لهذا الحساب.');
        return;
      }
      setState(() {
        options = available;
        fulfillment = available.fulfillment.length == 1 ? available.fulfillment.single : null;
        paymentMethod = available.paymentMethods.length == 1 ? available.paymentMethods.single : null;
        reviewing = true;
      });
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'تعذر تحميل خيارات الطلب من أودو.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }
  bool get locked => busy || requestKey != null;
  bool get canOrder => widget.service is RemoteOrderService;

  void change(AssistantProduct product, int delta) {
    if (locked || reviewing) return;
    final previous = quantities[product.id] ?? 0;
    final whole = previous.floor() + delta;
    final formatted = formatOdooQuantity(previous);
    final fraction = formatted.contains('.') ? '.${formatted.split('.').last}' : '';
    final quantity = whole < 0 ? 0 : num.parse('$whole$fraction');
    setQuantity(product, quantity);
  }

  void setQuantity(AssistantProduct product, num quantity) {
    if (locked || reviewing) return;
    if (quantity > 0 && parseOdooQuantity(formatOdooQuantity(quantity), precision) == null) return;
    if (quantity > 100000 || (quantity > 0 && !cart.containsKey(product.id) && cart.length >= 50)) return;
    setState(() {
      receipt = null;
      if (quantity <= 0) {
        cart.remove(product.id);
        quantities.remove(product.id);
        selectedUnits.remove(product.id);
      } else {
        cart[product.id] = product;
        quantities[product.id] = quantity;
      }
    });
  }

  Future<void> editQuantity(AssistantProduct product) async {
    if (locked || reviewing) return;
    var input = formatOdooQuantity(quantities[product.id] ?? 1);
    final result = await showDialog<num>(context: context, builder: (context) {
      String? errorText;
      return StatefulBuilder(builder: (context, update) => AlertDialog(
        title: Text('كمية ${product.name}'),
        content: TextFormField(initialValue: input, autofocus: true,
          maxLength: 32, keyboardType: TextInputType.numberWithOptions(decimal: (precision ?? 0) > 0),
          onChanged: (value) {input = value; update(() => errorText = null);},
          decoration: InputDecoration(labelText: saleUnitName(product), errorText: errorText,
            helperText: precision == null ? 'الدقة غير متاحة؛ أعداد صحيحة فقط' : 'الدقة من أودو: $precision')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            final value = parseOdooQuantity(input, precision);
            if (value == null) {
              update(() => errorText = 'كمية غير صالحة أو تتجاوز دقة أودو');
            } else {Navigator.pop(context, value);}
          }, child: const Text('حفظ الكمية')),
        ],
      ));
    });
    if (mounted && result != null) setQuantity(product, result);
  }

  Future<void> chooseUnit(AssistantProduct product) async {
    if(locked||reviewing||!canChooseUnit||product.saleUnits.length<2||!cart.containsKey(product.id))return;
    var unitId=selectedUnits[product.id]?.id??product.baseUnitId;
    var input=formatOdooQuantity(quantities[product.id]??1);
    final result=await showDialog<(SaleUnit,num)>(context:context,builder:(context)=>
      StatefulBuilder(builder:(context,update){
        final unit=product.saleUnits.where((u)=>u.id==unitId).firstOrNull;
        final quantity=parseOdooQuantity(input,precision);
        return AlertDialog(title:Text('وحدة بيع ${product.name}'),
          content:Column(mainAxisSize:MainAxisSize.min,children:[
            DropdownButtonFormField<int>(value:unitId,isExpanded:true,
              decoration:const InputDecoration(labelText:'وحدة البيع'),
              items:[for(final u in product.saleUnits)DropdownMenuItem(value:u.id,child:Text(u.name))],
              onChanged:(id)=>update(()=>unitId=id)),
            if(unit!=null)Text('كل ${unit.name} = ${formatOdooQuantity(unit.baseQuantity)} ${product.unit}'),
            TextFormField(initialValue:input,keyboardType:const TextInputType.numberWithOptions(decimal:true),
              maxLength:32,decoration:const InputDecoration(labelText:'الكمية بالوحدة المختارة'),
              onChanged:(value)=>update(()=>input=value)),
            const Text('تأكد من الكمية بالوحدة الجديدة. أودو يحسب التحويل والسعر النهائي.'),
          ]),actions:[
            TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
            FilledButton(onPressed:unit==null||quantity==null?null:()=>Navigator.pop(context,(unit,quantity)),
              child:const Text('اعتماد الوحدة')),
          ]);
      }));
    if(!mounted||result==null||locked||reviewing)return;
    setQuantity(product,result.$2);
    setState((){
      if(result.$1.id==product.baseUnitId){selectedUnits.remove(product.id);}
      else{selectedUnits[product.id]=result.$1;}
    });
  }

  Future<void> submit() async {
    if (busy || !reviewing || quantities.isEmpty || !canOrder ||
        options == null || !options!.fulfillment.contains(fulfillment) ||
        !options!.paymentMethods.contains(paymentMethod) ||
        quantities.values.any((q) => parseOdooQuantity(formatOdooQuantity(q), precision) == null)) return;
    final random = Random.secure();
    requestKey ??= List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final token = ++generation;
    setState(() {busy = true; error = null; receipt = null;});
    try {
      final service=widget.service;
      final amounts=Map<int,num>.unmodifiable(quantities);
      final number=selectedUnits.isNotEmpty
        ? await (service as RemoteUnitOrderService).submitRemoteUnitOrder(
          widget.account,requestKey!,amounts,Map.unmodifiable({for(final e in selectedUnits.entries)e.key:e.value.id}),
          fulfillment:fulfillment!,paymentMethod:paymentMethod!)
        : await (service as RemoteOrderService).submitRemoteOrder(
          widget.account,requestKey!,amounts,fulfillment:fulfillment!,paymentMethod:paymentMethod!);
      if (mounted && token == generation) setState(() {
        receipt = number; requestKey = null; reviewing = false; options = null; fulfillment = null; paymentMethod = null;
        cart.clear(); quantities.clear(); selectedUnits.clear();
      });
    } catch (_) {
      if (mounted && token == generation) setState(() =>
        error = 'لم يتأكد الطلب. أعد المحاولة بنفس الطلب، أو راجع عروض الأسعار قبل إنشاء طلب آخر.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> search({int after = 0}) async {
    if (locked || reviewing) return;
    final token = ++generation;
    if (after == 0) term = query.text.trim();
    setState(() {busy = true; error = null; page = null;});
    try {
      final result = await widget.service.remoteCatalog(widget.account, term, after: after);
      if (mounted && token == generation) setState(() {
        page = result;
        firstPage=after==0;
        cartFirst=false;
        precision = result.quantityPrecision;
        if (quantities.values.any((q) => parseOdooQuantity(formatOdooQuantity(q), precision) == null)) {
          error = 'تغيرت دقة أودو. عدّل الكميات غير المطابقة قبل المراجعة.';
        }
      });
    } catch (_) {
      if (mounted && token == generation) setState(() => error = 'تعذر قراءة كتالوج التاجر.');
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    generation++;
    query.dispose();
    super.dispose();
  }

  Widget stockStatus(AssistantProduct product) {
    final status=product.availability;
    final label=const {'available':'متوفر حسب آخر تحديث','out_of_stock':'نفد المخزون حسب آخر تحديث',
      'not_tracked':'المخزون غير متابع'}[status]??'التوفر غير مؤكد';
    final color=status=='available'?Colors.green.shade700:
      status=='out_of_stock'?Theme.of(context).colorScheme.error:Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(children:[
      Icon(status=='available'?Icons.check_circle_outline:status=='out_of_stock'?
        Icons.remove_circle_outline:Icons.info_outline,color:color,size:18),
      const SizedBox(width:6),
      Expanded(child:Text(product.availableQuantity==null?label:
        '$label — ${formatOdooQuantity(product.availableQuantity!)} ${product.unit}',
        style:TextStyle(color:color))),
    ]);
  }

  @override
  Widget build(BuildContext context) => PopScope(canPop: !widget.standalone||!locked,child:Column(children: [
    Row(children: [
      Expanded(child: TextButton.icon(onPressed: locked ? null : widget.close,
        icon: Icon(widget.standalone?Icons.arrow_back:Icons.chat_outlined), label: Text(widget.standalone?'رجوع':'العودة للمحادثة'))),
    ]),
    Padding(padding: const EdgeInsets.all(8), child: Row(children: [
      Expanded(child: TextField(controller: query, maxLength: 100, enabled: !locked && !reviewing,
        onSubmitted: (_) => search(),
        decoration: const InputDecoration(labelText: 'اسم الصنف', counterText: ''))),
      IconButton(onPressed: locked || reviewing ? null : () => search(), tooltip: 'بحث في أصناف التاجر',
        icon: const Icon(Icons.search)),
    ])),
    if(widget.hints.isEmpty)const Padding(padding: EdgeInsets.all(8), child: Text(
      'الأصناف المنشورة للبيع. السعر النهائي في عرض أودو؛ المخزون المعروض تقريبي ولا يحجز الصنف.')),
    if(page?.availabilityAsOf!=null&&!reviewing)
      Text('آخر تحديث للمخزون (UTC): ${page!.availabilityAsOf}'),
    if (busy) const LinearProgressIndicator(),
    if (error != null) Text(error!),
    Expanded(child: ListView(children: [
      if(widget.hints.isNotEmpty&&!reviewing&&receipt==null)...[
        if(canOrder&&widget.hints.length<=12)
          FilledButton.tonalIcon(onPressed:locked||cart.length>=50?null:matchList,
            icon:const Icon(Icons.playlist_add_check_rounded),label:const Text('طابق القائمة مع الكتالوج'))
        else const Text('اختر من قائمتك للبحث. التوفر تقديري.'),
        suggestions(),
      ],
      if (receipt != null) Text('تم تسجيل طلب عرض السعر: $receipt'),
      if(cartFirst&&cart.isNotEmpty&&!reviewing)
        TextButton(onPressed:locked?null:()=>setState(()=>cartFirst=false),child:const Text('عرض نتائج البحث')),
      if (canOrder && !reviewing && page != null&&(!cartFirst||cart.isEmpty))
        for (final product in page!.products)
          Card(child: Padding(padding: const EdgeInsets.all(8),
            child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              stockStatus(product),
              MatjariTextCard(
              key: ValueKey('orderable:${product.id}'),
              lines: [product.name, product.unit],
              refreshLabel: 'إضافة ${product.name}',
              onRefresh: locked ? null : () => change(product, 1),
            ),
              if(suggestedQuantity(product) case final button?) button,
            ]))),
      if (canOrder && cart.isNotEmpty) ...[
        const Text('الأصناف المختارة'),
        if (reviewing)
          for (var start = 0; start < cart.length; start += 25)
            MatjariTableSurface(
              key: ValueKey('cart-review:$start'),
              headers: const ['الصنف', 'الكمية', 'الوحدة'],
              rows: [
                for (final product in cart.values.skip(start).take(25))
                  [product.name, formatOdooQuantity(quantities[product.id]!), saleUnitName(product)],
              ],
            )
        else
        for (final product in cart.values)
          ListTile(title: Text(product.name),
            subtitle: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('${formatOdooQuantity(quantities[product.id]!)} ${saleUnitName(product)}'),
              if(canChooseUnit&&product.saleUnits.length>1)TextButton(
                onPressed:locked||reviewing?null:()=>chooseUnit(product),child:const Text('تغيير وحدة البيع')),
            Wrap(children: [
              IconButton(tooltip: 'تعديل كمية ${product.name}', icon: const Icon(Icons.edit_outlined),
                onPressed: locked || reviewing ? null : () => editQuantity(product)),
              IconButton(tooltip: 'إنقاص ${product.name}', icon: const Icon(Icons.remove),
                onPressed: locked || reviewing ? null : () => change(product, -1)),
              IconButton(tooltip: 'زيادة ${product.name}', icon: const Icon(Icons.add),
                onPressed: locked || reviewing ? null : () => change(product, 1)),
            ]),
            ]),
            onTap: locked || reviewing ? null : () => editQuantity(product)),
        if (!reviewing)
          FilledButton(onPressed: locked || quantities.values.any((q) => parseOdooQuantity(formatOdooQuantity(q), precision) == null)
              ? null : review,
            child: const Text('مراجعة طلب عرض السعر'))
        else ...[
          const Text('حدد الخيارات التي يسمح بها أودو لهذا الحساب. السعر النهائي في عرض السعر.'),
          DropdownButtonFormField<String>(
            value: fulfillment, isExpanded: true,
            decoration: const InputDecoration(labelText: 'طريقة الاستلام'),
            items: [for (final value in options!.fulfillment)
              DropdownMenuItem(value: value, child: Text(fulfillmentLabels[value]!))],
            onChanged: locked ? null : (value) => setState(() => fulfillment = value)),
          if (fulfillment == 'delivery')
            Text('عنوان التوصيل المعتمد: ${options!.address}'),
          DropdownButtonFormField<String>(
            value: paymentMethod, isExpanded: true,
            decoration: const InputDecoration(labelText: 'طريقة الدفع'),
            items: [for (final value in options!.paymentMethods)
              DropdownMenuItem(value: value, child: Text(paymentLabels[value]!))],
            onChanged: locked ? null : (value) => setState(() => paymentMethod = value)),
          if (paymentMethod == 'cash' || paymentMethod == 'bank')
            const Text('استفسار فقط؛ لا يتم تحصيل أي مبلغ أو تأكيد الدفع.'),
          const Text('إرسال الطلب لا يؤكد البيع.'),
          FilledButton(onPressed: busy || fulfillment == null || paymentMethod == null ? null : submit,
            child: Text(requestKey == null ? 'إرسال طلب عرض السعر' : 'إعادة إرسال الطلب نفسه')),
          if (requestKey == null)
            TextButton(onPressed: busy ? null : () => setState(() => reviewing = false),
              child: const Text('تعديل الأصناف')),
          if (requestKey != null && !busy)
            if (widget.keepUnconfirmedOpen)
              const Text('ابقَ في الأداة وأعد إرسال الطلب نفسه حتى يتأكد. لا تبدأ طلباً جديداً.')
            else
              TextButton(onPressed: widget.close, child: Text(widget.standalone?'العودة لخدمات المتجر لمراجعة الطلبات':'العودة لمراجعة عروض الأسعار قبل أي طلب جديد')),
        ],
      ],
      if (page?.products.isEmpty == true) const Text('لا توجد أصناف مطابقة.'),
      if (page != null && !reviewing && !canOrder)
        for (final product in page!.products)
          Card(child: Padding(padding: const EdgeInsets.all(8),
            child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              stockStatus(product),
              MatjariTextCard(
              key: ValueKey('catalog:${product.id}'),
              lines: [product.name, product.unit],
            )]))),
      if (page?.next != null && !locked && !reviewing&&(!cartFirst||cart.isEmpty))
        TextButton(onPressed: () => search(after: page!.next!), child: const Text('الصفحة التالية')),
    ])),
  ]));
}
