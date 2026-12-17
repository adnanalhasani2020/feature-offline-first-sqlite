import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'bounded_image_picker.dart';
import 'catalog_admin.dart';
import 'catalog_camera.dart';

class CatalogImagePanel extends StatefulWidget {
  final CatalogImageService service;
  final int company;
  final CatalogAdminProduct product;
  final Future<Uint8List?> Function() pick;
  const CatalogImagePanel({super.key,required this.service,required this.company,
    required this.product,this.pick=pickBoundedImage});
  @override
  State<CatalogImagePanel> createState()=>_CatalogImagePanelState();
}

class _CatalogImagePanelState extends State<CatalogImagePanel> with WidgetsBindingObserver{
  MemoryImage? current,preview;
  Uint8List? selected;
  bool busy=false,picking=false,foreground=true,remove=false,attempted=false,loaded=false;
  int generation=0;
  String? notice;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  void clear(){current?.evict();preview?.evict();current=null;preview=null;selected=null;remove=false;}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(!mounted||picking)return;
    if(!foreground){
      generation++;
      setState((){clear();busy=false;loaded=false;});
    }else if(!attempted){load();}
  }
  Future<void> load()async{
    if(busy||picking||attempted||!foreground)return;
    final token=++generation;
    setState((){busy=true;clear();loaded=false;notice=null;});
    try{
      final bytes=await widget.service.catalogImage(widget.company,widget.product);
      if(mounted&&token==generation&&foreground)setState((){loaded=true;if(bytes!=null)current=MemoryImage(bytes);});
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='تعذر تحميل صورة الصنف. حدّث القائمة.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  Future<void> choose({bool camera=false})async{
    if(busy||picking||attempted||!loaded||!foreground||!widget.product.canEditImage)return;
    final token=++generation;
    setState((){picking=true;notice=null;});
    try{
      final bytes=await (camera?captureCatalogImage():widget.pick());
      if(!mounted||token!=generation||bytes==null)return;
      setState((){preview?.evict();selected=bytes;preview=MemoryImage(bytes);remove=false;});
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='اختر صورة JPEG أو PNG لا تتجاوز 2 ميجابايت.');
    }finally{
      if(mounted&&token==generation)setState(()=>picking=false);
    }
  }
  Future<void> save()async{
    if(busy||picking||attempted||!loaded||!foreground||!widget.product.canEditImage||
      (!remove&&selected==null))return;
    final bytes=remove?null:selected;
    final token=++generation;
    setState((){busy=true;attempted=true;notice=null;});
    try{
      final result=await widget.service.changeCatalogImage(widget.company,widget.product,bytes);
      if(mounted&&token==generation&&foreground)Navigator.of(context).pop(result);
    }catch(_){
      if(mounted&&token==generation)setState(()=>notice='لم يتأكد حفظ الصورة. ارجع وحدّث الصنف قبل المحاولة.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }
  @override
  void dispose(){generation++;WidgetsBinding.instance.removeObserver(this);clear();super.dispose();}
  Widget image(MemoryImage value)=>Image(image:value,height:200,fit:BoxFit.contain,
    errorBuilder:(_,__,___)=>const Text('تعذر عرض الصورة'));
  @override
  Widget build(BuildContext context){
    final enabled=foreground&&!busy&&!picking&&!attempted&&loaded&&widget.product.canEditImage;
    return Scaffold(appBar:AppBar(title:Text(widget.product.name)),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        const Text('صورة الصنف في أودو'),
        if(busy||picking)const LinearProgressIndicator(),
        if(foreground&&loaded&&current!=null&&!remove&&preview==null)image(current!),
        if(foreground&&loaded&&current==null&&preview==null)const Center(child:Icon(Icons.image_outlined,size:80)),
        if(foreground&&preview!=null&&!remove)...[
          const Text('معاينة الصورة الجديدة'),image(preview!),
        ],
        if(remove)const Text('ستزال الصورة الحالية بعد التأكيد.'),
        if(notice!=null)Text(notice!),
        if(widget.product.canEditImage)...[
          FilledButton.tonalIcon(onPressed:enabled?()=>choose():null,icon:const Icon(Icons.photo_library_outlined),
            label:const Text('اختيار صورة')),
          OutlinedButton.icon(onPressed:enabled?()=>choose(camera:true):null,
            icon:const Icon(Icons.camera_alt_outlined),label:const Text('التقاط صورة بالكاميرا')),
          if(widget.product.hasImage)OutlinedButton(onPressed:enabled?()=>setState((){remove=true;selected=null;preview?.evict();preview=null;}):null,
            child:const Text('إزالة الصورة')),
          if(selected!=null||remove)...[
            TextButton(onPressed:enabled?()=>setState((){remove=false;selected=null;preview?.evict();preview=null;}):null,
              child:const Text('إلغاء التعديل')),
            FilledButton(onPressed:enabled?save:null,child:Text(remove?'تأكيد إزالة الصورة':'تأكيد حفظ الصورة')),
          ],
          const Text('JPEG أو PNG حتى 2 ميجابايت. تُحفظ في سجل المنتج الأصلي.'),
        ],
      ])));
  }
}
