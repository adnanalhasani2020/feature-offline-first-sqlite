import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import 'catalog_admin.dart';
import 'catalog_create_panel.dart';
import 'catalog_image_panel.dart';
import 'catalog_sale_units_panel.dart';
import 'catalog_camera.dart';
import 'stock_admin.dart';
import 'stock_admin_panel.dart';
import 'remote_catalog_panel.dart';

class CatalogAdminPanel extends StatefulWidget {
  final CatalogAdminService service;
  final int company;
  final bool embedded;
  const CatalogAdminPanel({super.key,required this.service,required this.company,this.embedded=false});
  @override
  State<CatalogAdminPanel> createState()=>_CatalogAdminPanelState();
}
class _CatalogAdminPanelState extends State<CatalogAdminPanel> with WidgetsBindingObserver{
  final query=TextEditingController();
  final trail=PageTrail();
  final scroll=ScrollController();
  CatalogAdminPage? page;
  String status='all',term='';
  String? notice;
  bool busy=false,foreground=true,reviewing=false;
  int generation=0;
  static const filters={'all':'الكل','published':'منشورة','unpublished':'غير منشورة'};
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted)return;
    if(!foreground){
      generation++;
      setState((){page=null;busy=false;notice=null;reviewing=false;});
    }else{load();}
  }
  Future<void> load({int after=0,bool back=false})async{
    if(busy||reviewing||!foreground)return;
    final token=++generation;
    if(after==0&&!back)term=query.text.trim();
    setState((){busy=true;page=null;notice=null;});
    try{
      final result=await widget.service.adminCatalog(widget.company,term,status,after:after);
      if(mounted&&token==generation&&foreground){setState((){page=result;trail.loaded(after,back:back);});
        WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&token==generation&&scroll.hasClients)scroll.jumpTo(0);});}
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر تحميل الأصناف. يلزم إذن إدارة المبيعات وتفعيل الإضافة في أودو.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  Future<void> edit(CatalogAdminProduct product,{required bool publication})async{
    if(busy||reviewing||!foreground||!(publication?product.canPublish:product.canEditPrice))return;
    final token=++generation;
    setState(()=>reviewing=true);
    String input=formatOdooQuantity(product.price);
    final change=await showDialog<Map<String,dynamic>>(context:context,builder:(context)=>
      StatefulBuilder(builder:(context,update){
        final parsed=parseOdooQuantity(input,15,maximum:1000000000000,allowZero:true);
        return AlertDialog(scrollable:true,
          title:Text(publication?(product.published?'إخفاء الصنف':'نشر الصنف'):'تعديل سعر البيع الأساسي'),
          content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(product.name),
            if(publication)
              Text(product.published?'سيُخفى من كتالوج العملاء. قد تحتاج عروض الأسعار المفتوحة إلى مراجعة.':
                'سيظهر ضمن الأصناف المنشورة للعملاء إذا كان الطلب عن بُعد مفعلاً.')
            else ...[
              Text('السعر الحالي: ${product.price} ${product.currency}'),
              TextFormField(initialValue:input,maxLength:32,
                decoration:InputDecoration(labelText:'السعر الجديد — ${product.currency}'),
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                onChanged:(v)=>update(()=>input=v)),
              const Text('هذا سعر البيع الأساسي في أودو. قد يختلف سعر العميل وفق قائمة الأسعار والضرائب.'),
            ],
          ]),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),
            FilledButton(onPressed:publication||parsed!=null?()=>Navigator.pop(context,
              publication?{'published':!product.published}:{'base_price':parsed}):null,
              child:const Text('تأكيد الحفظ')),
          ],
        );
      }));
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>reviewing=false);
    if(change==null)return;
    setState((){busy=true;notice=null;});
    String message;
    try{
      await widget.service.changeCatalog(widget.company,product,change);
      message='تم حفظ التعديل في أودو.';
    }catch(_){message='لم يتأكد التعديل. راجع بيانات أودو المحدثة قبل إعادة المحاولة.';}
    if(!mounted||token!=generation||!foreground)return;
    setState(()=>busy=false);
    await load();
    if(mounted&&foreground)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
  }
  Future<void> openStock() async{
    final service=widget.service;
    if(busy||reviewing||!foreground||service is! StockAdminService)return;
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>
      StockAdminPanel(service:service as StockAdminService,company:widget.company)));
  }
  Future<void> scanSearch() async{
    if(busy||reviewing||!foreground)return;
    final value=await scanCatalogBarcode(context);
    if(!mounted||!foreground||value==null)return;
    query.text=value;
    setState(()=>status='all');
    await load();
  }
  Future<void> openSaleUnits(CatalogAdminProduct product) async{
    final service=widget.service;
    if(busy||reviewing||!foreground||!product.canEditUnits||service is! CatalogSaleUnitService)return;
    await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>CatalogSaleUnitsPanel(
      service:service as CatalogSaleUnitService,company:widget.company,product:product)));
    if(mounted&&foreground)await load();
  }
  Future<void> openImage(CatalogAdminProduct product) async{
    final service=widget.service;
    if(busy||reviewing||!foreground||service is! CatalogImageService)return;
    final result=await Navigator.of(context).push<CatalogAdminProduct>(MaterialPageRoute(
      builder:(_)=>CatalogImagePanel(service:service as CatalogImageService,
        company:widget.company,product:product)));
    if(!mounted||!foreground)return;
    await load();
    if(result!=null&&mounted&&foreground)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('تم تأكيد حفظ صورة الصنف في أودو.')));
  }
  Future<void> create() async{
    final service=widget.service;
    if(busy||reviewing||!foreground||service is! CatalogCreateService)return;
    final result=await Navigator.of(context).push<CatalogAdminProduct>(MaterialPageRoute(
      builder:(_)=>CatalogCreatePanel(service:service as CatalogCreateService,company:widget.company)));
    if(!mounted||!foreground||result==null)return;
    query.text=result.code;
    setState(()=>status='all');
    await load();
    if(mounted&&foreground)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('تم التحقق من الصنف في أودو. يمكنك نشره بعد مراجعته.')));
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);query.dispose();scroll.dispose();super.dispose();}
  @override
  Widget build(BuildContext context){
    final actions=<Widget>[
      if(widget.service is StockAdminService)
        IconButton(tooltip:'مخزون البقالة',onPressed:busy||reviewing?null:openStock,
          icon:const Icon(Icons.warehouse_outlined)),
      IconButton(tooltip:'بحث بالباركود',onPressed:busy||reviewing?null:scanSearch,icon:const Icon(Icons.qr_code_scanner)),
      IconButton(tooltip:'تحديث الأصناف',onPressed:busy||reviewing?null:()=>load(),icon:const Icon(Icons.refresh)),
    ];
    final content=Column(children:[
      if(widget.embedded)Wrap(spacing:4,children:[
        ...actions,
        if(widget.service is CatalogCreateService)FilledButton.tonalIcon(
          onPressed:busy||reviewing||!foreground?null:create,
          icon:const Icon(Icons.add),label:const Text('إضافة صنف')),
      ]),
      Padding(padding:const EdgeInsets.all(12),child:TextField(controller:query,maxLength:100,enabled:!busy&&!reviewing,
        onSubmitted:(_)=>load(),decoration:InputDecoration(labelText:'اسم الصنف أو رمزه',
          prefixIcon:const Icon(Icons.search),counterText:'',
          suffixIcon:IconButton(tooltip:'بحث',onPressed:busy||reviewing?null:()=>load(),icon:const Icon(Icons.arrow_forward))))),
      Wrap(spacing:8,children:[for(final f in filters.entries)
        ChoiceChip(label:Text(f.value),selected:status==f.key,onSelected:busy||reviewing?null:(v){
          if(v){setState(()=>status=f.key);load();}
        })]),
      Padding(padding:const EdgeInsets.fromLTRB(12,8,12,0),child:Row(children:[
        if(page!=null)ScreenPill('${page!.rows.length} صنف في الصفحة',icon:Icons.inventory_2_outlined),
        const Spacer(),const Flexible(child:Text('السعر الأساسي',style:TextStyle(fontSize:11))),
      ])),
      if(busy)const LinearProgressIndicator(),
      if(notice!=null)Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:ScreenNotice(notice!,error:true,actionLabel:'إعادة المحاولة',onAction:()=>load())),
      Expanded(child:RefreshIndicator(onRefresh:()=>load(),child:ListView(controller:scroll,physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.fromLTRB(12,8,12,86),children:[
        if(page?.rows.isEmpty==true)const ScreenEmpty('لا توجد أصناف مطابقة.',icon:Icons.search_off),
        for(final item in page?.rows??const <CatalogAdminProduct>[])
          Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              CircleAvatar(radius:18,backgroundColor:Theme.of(context).colorScheme.primaryContainer,child:const Icon(Icons.inventory_2_outlined,size:19)),const SizedBox(width:8),
              Expanded(child:Text(item.name,style:Theme.of(context).textTheme.titleMedium)),
              ScreenPill(item.published?'منشور':'مخفي',color:item.published?const Color(0xff117257):const Color(0xff64748b)),
            ]),
            const SizedBox(height:8),
            Text('${formatOdooQuantity(item.price)} ${item.currency} / ${item.unit}',style:Theme.of(context).textTheme.titleMedium?.copyWith(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w800)),
            if(item.code.isNotEmpty)Text('الرمز: ${item.code}'),
            if(item.barcode.isNotEmpty)Text('الباركود: ${item.barcode}'),
            Text(item.owned?(item.published?'منشور للعملاء':'غير منشور'):'صنف مشترك — عرض فقط'),
            Wrap(spacing:8,children:[
              if(widget.service is CatalogImageService&&(item.hasImage||item.canEditImage))
                OutlinedButton.icon(onPressed:busy||reviewing?null:()=>openImage(item),
                  icon:const Icon(Icons.image_outlined),label:Text(item.hasImage?'الصورة':'إضافة صورة')),
              if(widget.service is CatalogSaleUnitService&&item.canEditUnits)
                OutlinedButton.icon(onPressed:busy||reviewing?null:()=>openSaleUnits(item),
                  icon:const Icon(Icons.straighten_outlined),label:const Text('وحدات البيع')),
              if(item.canEditPrice)FilledButton.tonalIcon(onPressed:busy||reviewing?null:()=>edit(item,publication:false),
                icon:const Icon(Icons.edit_outlined),label:const Text('تعديل السعر')),
              if(item.canPublish)OutlinedButton(onPressed:busy||reviewing?null:()=>edit(item,publication:true),
                child:Text(item.published?'إخفاء':'نشر')),
            ]),
          ]))),
        if(page!=null&&(page!.next!=null||trail.previous!=null))PageControls(number:trail.number,
          previous:busy||reviewing||trail.previous==null?null:()=>load(after:trail.previous!,back:true),
          next:busy||reviewing||page!.next==null?null:()=>load(after:page!.next!)),
      ]))),
    ]);
    if(widget.embedded)return content;
    return Scaffold(appBar:AppBar(title:const Text('أصناف البقالة'),actions:actions),
      floatingActionButton:widget.service is CatalogCreateService?FloatingActionButton.extended(
        onPressed:busy||reviewing||!foreground?null:create,icon:const Icon(Icons.add),label:const Text('إضافة صنف')):null,
      body:SafeArea(child:content));
  }
}
