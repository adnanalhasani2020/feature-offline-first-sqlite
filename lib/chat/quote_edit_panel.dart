import 'package:flutter/material.dart';
import 'package:matjari_a2ui/matjari_a2ui.dart';
import 'odoo_discuss.dart';
import 'remote_catalog_panel.dart';

class QuoteEditPanel extends StatefulWidget {
  final QuoteEditService service;
  final int account,company;
  final Map row;
  final VoidCallback close,saved;
  const QuoteEditPanel({super.key,required this.service,required this.account,
    required this.company,required this.row,required this.close,required this.saved});
  @override
  State<QuoteEditPanel> createState()=>_QuoteEditPanelState();
}

class _QuoteEditPanelState extends State<QuoteEditPanel>{
  Map? line;
  AssistantProduct? product;
  RemoteCatalogPage? catalog;
  String? action,error;
  String quantity='',price='',term='';
  bool busy=false,attempted=false;
  int generation=0;
  int? get precision {
    final value=widget.row['quantity_precision'];
    return value is int&&value>=0&&value<=15?value:null;
  }
  List<Map> get lines=>(widget.row['lines'] as List).cast<Map>();
  int get order=>widget.row['id'] as int;
  String get digest=>widget.row['preview_digest'] as String;

  void selectLine(Map item,String mode){
    if(busy||attempted)return;
    setState((){
      line=item;product=null;action=mode;error=null;
      quantity=formatOdooQuantity(item['quantity'] as num);
      price=formatOdooQuantity(item['price_unit'] as num);
    });
  }

  Future<void> search({int after=0}) async{
    if(busy||attempted)return;
    final token=++generation;
    setState((){busy=true;error=null;catalog=null;product=null;});
    try{
      final page=await widget.service.quoteEditCatalog(widget.account,widget.company,order,digest,term,after:after);
      if(mounted&&token==generation)setState(()=>catalog=page);
    }catch(_){
      if(mounted&&token==generation)setState(()=>error='تعذر تحميل الأصناف. حدّث العرض إذا تغير في أودو.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }

  Map<String,dynamic>? change(){
    if(action=='remove'&&line!=null&&lines.length>1){
      return {'action':'remove','line_id':line!['line_id']};
    }
    final qty=parseOdooQuantity(quantity,precision);
    if(qty==null)return null;
    if(action=='add'&&product!=null){
      return {'action':'add','product_id':product!.id,'quantity':qty};
    }
    final unitPrice=parseOdooQuantity(price,15,maximum:1000000000000,allowZero:true);
    if(action=='update'&&line!=null&&unitPrice!=null){
      return {'action':'update','line_id':line!['line_id'],'quantity':qty,'price_unit':unitPrice};
    }
    return null;
  }

  Future<void> save() async{
    final payload=change();
    if(busy||attempted||payload==null)return;
    final token=++generation;
    setState((){busy=true;attempted=true;error=null;});
    try{
      await widget.service.editQuote(widget.account,widget.company,order,digest,payload);
      if(mounted&&token==generation)widget.saved();
    }catch(_){
      if(mounted&&token==generation)setState(()=>error=
        'لم يتأكد حفظ التعديل. ارجع وحدّث الطلب قبل محاولة أخرى. قد تكون بيانات العرض تغيرت.');
    }finally{
      if(mounted&&token==generation)setState(()=>busy=false);
    }
  }

  @override
  void dispose(){generation++;super.dispose();}

  @override
  Widget build(BuildContext context){
    final selected=line;
    return Column(children:[
      Row(children:[
        Expanded(child:TextButton(onPressed:busy?null:widget.close,child:const Text('العودة للعرض'))),
        if(busy)const Padding(padding:EdgeInsets.all(8),child:SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2))),
      ]),
      Expanded(child:ListView(padding:const EdgeInsets.all(12),children:[
        MatjariQuoteSummary(number:'${widget.row["number"]}',status:'تعديل الطلب',
          total:'${widget.row["total"]} ${widget.row["currency"]}'),
        const Text('التعديل يحفظ في عرض أودو الأصلي ويلغي الموافقة السابقة. يجب نشر العرض المعدل مجدداً.'),
        if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
        if(action==null)...[
          for(final item in lines)if(item["is_delivery"]!=true)
            Card(child:ListTile(title:Text('${item["name"]}'),
              subtitle:Text('${formatOdooQuantity(item["quantity"] as num)} ${item["unit"]} · ${item["price_unit"]} ${widget.row["currency"]} / الوحدة'),
              trailing:Wrap(spacing:2,children:[
                IconButton(tooltip:'تعديل ${item["name"]}',onPressed:busy||attempted?null:()=>selectLine(item,'update'),
                  icon:const Icon(Icons.edit_outlined)),
                IconButton(tooltip:'حذف ${item["name"]}',onPressed:busy||attempted||lines.length<=1?null:()=>selectLine(item,'remove'),
                  icon:const Icon(Icons.delete_outline)),
              ]))),
          FilledButton.icon(onPressed:busy||attempted||lines.length>=50?null:(){
            setState((){action='add';error=null;quantity='1';term='';});
            search();
          },icon:const Icon(Icons.add),label:const Text('إضافة صنف من الكتالوج')),
        ]else...[
          if(action=='add'&&product==null)...[
            TextFormField(initialValue:term,maxLength:100,enabled:!busy,
              onChanged:(v)=>term=v,onFieldSubmitted:(_)=>search(),
              decoration:const InputDecoration(labelText:'بحث في أصناف البقالة')),
            OutlinedButton(onPressed:busy?null:()=>search(),child:const Text('بحث عن صنف')),
            if(catalog!=null)
              for(final item in catalog!.products)
                if(!lines.any((l)=>l['product_id']==item.id))
                  ListTile(title:Text(item.name),subtitle:Text(item.unit),
                    trailing:const Icon(Icons.add_circle_outline),
                    onTap:busy?null:()=>setState((){product=item;quantity='1';})),
            if(catalog?.next!=null)TextButton(onPressed:busy?null:()=>search(after:catalog!.next!),
              child:const Text('أصناف أخرى')),
          ],
          if(selected!=null||product!=null)...[
            Text(selected==null?product!.name:'${selected["name"]}',style:Theme.of(context).textTheme.titleMedium),
            if(action=='remove')const Text('سيتم حذف هذا السطر من الطلب الحالي.'),
            if(action!='remove')
              TextFormField(key:ValueKey('qty:${selected?["line_id"]??product?.id}'),
                initialValue:quantity,maxLength:32,enabled:!busy&&!attempted,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:InputDecoration(labelText:'الكمية — ${selected?["unit"]??product?.unit}'),
                onChanged:(v)=>setState(()=>quantity=v)),
            if(action=='update')
              TextFormField(initialValue:price,maxLength:32,enabled:!busy&&!attempted,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:InputDecoration(labelText:'سعر الوحدة — ${widget.row["currency"]}'),
                onChanged:(v)=>setState(()=>price=v)),
            if(action=='add')const Text('أودو يحدد السعر والضرائب وفق قائمة الأسعار الأصلية.'),
            FilledButton(onPressed:busy||attempted||change()==null?null:save,
              child:Text(action=='remove'?'تأكيد حذف الصنف':'حفظ التعديل في أودو')),
          ],
          if(!attempted)TextButton(onPressed:busy?null:()=>setState((){
            action=null;line=null;product=null;catalog=null;error=null;
          }),child:const Text('تراجع')),
        ],
      ])),
    ]);
  }
}
