import 'package:flutter/material.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'remote_catalog_panel.dart' show parseOdooQuantity;
import 'merchant_chat.dart' show merchantRequestKey;

Widget deliveryChoices(OdooDiscuss api,Params order)=>ToolPage(title:'ناقل التوصيل',
  load:(_,cursor)=>api.mobile(MobileAction.carriers,order),
  content:(s,d)=>s.rows(records(d['rows']),(s,r)=>info(r['name'] as String,
    'التكلفة التقديرية ${r["quoted_unit_price"]} ${r["currency"]}',actions:[
      option('اختيار الناقل',()=>s.run('تحديث عرض السعر',
        '${r["name"]} · راجع الرسم النهائي بعد احتساب الضرائب وقبل نشر العرض.',()async{
          final result=await api.mobile(MobileAction.carrier,{...order,'carrier_id':r['id']});
          if(result['id']!=order['order_id']||result['delivery_fee_configured']!=true)throw const FormatException();
          return 'تم حفظ الناقل. ارجع لمراجعة الإجمالي.';
        })),
    ]),empty:'لم تُضبط طرق توصيل متاحة لهذا الطلب.'));

const stages={'order_cancelled':'ألغي الطلب','awaiting_confirmation':'بانتظار تأكيد البيع',
  'no_outgoing_transfer':'لم يصدر إذن صرف','partial_or_review':'تسليم جزئي أو بحاجة للمراجعة',
  'warehouse_transfer_complete':'اكتمل الصرف من المخزن','transfers_cancelled':'ألغيت الحركات',
  'ready_for_warehouse_processing':'جاهز للتجهيز','preparing':'قيد التجهيز'};

Widget trackOrder(OdooDiscuss api,Params order)=>ToolPage(title:'التسليم والاستلام',
  load:(_,cursor)=>api.mobile(MobileAction.tracking,{...order,if(cursor!=null)'before_id':cursor}),
  content:(s,d){
    if(d['order_id']!=order['order_id'])throw const FormatException();
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      info(stages[d['status']]??'جارٍ التحقق','آخر قراءة ${d["as_of"]} UTC'),
      option('سجل المرتجعات',()=>s.open(ToolPage(title:'سجل المرتجعات',
        load:(_,cursor)=>api.mobile(MobileAction.returns,{...order,if(cursor!=null)'before_id':cursor}),
        content:(state,data)=>state.rows(records(data['rows']),(state,r)=>info(r['product'] as String,
          r['completed_quantity']==null?'لم يكتمل الاستلام':'أُعيد ${r["completed_quantity"]} ${r["unit"]}'),
          next:data['next_before_id'])))),
      s.rows(records(d['transfers']),(s,r)=>info('حركة رقم ${r["id"]}',
        r['acknowledgment_current']==true?'أقرّ العميل بالاستلام':
        r['state']=='done'?'اكتملت الحركة في أودو':'${r["scheduled_date"]??"الموعد غير محدد"}',
        actions:[if(r['can_acknowledge']==true&&order['company_id']==null&&r['completed_at'] is String)
          option('إقرار بالاستلام',()=>s.run('إقرار بالاستلام',
            'هل استلمت فعليًا بضاعة الحركة رقم ${r["id"]}؟',()async{
              final a=await api.mobile(MobileAction.acknowledge,{...order,'picking_id':r['id'],
                'completed_at':r['completed_at'],'accepted':true});
              if(a['picking_id']!=r['id']||a['acknowledgment_current']!=true)throw const FormatException();
              return 'سُجّل إقرارك.';
            }))]),next:d['next_before_id']),
    ]);
  });

Widget partners(OdooDiscuss api,int account,String merchant)=>ToolPage(title:'شركاء $merchant',
  load:(_,cursor)=>api.mobile(MobileAction.partners,{'account_id':account,'after_id':cursor??0}),
  content:(s,d)=>s.rows(records(d['rows']),(s,r)=>info(r['merchant'] as String,
    r['stockout_only']==true?'بدائل للأصناف النافدة فقط':'طلب عرض مبدئي لدى الشريك',
    actions:[option('تصفح الأصناف',()=>s.open(partnerItems(api,account,merchant,r)))]),
    next:d['next_after_id'],empty:'لا يوجد شركاء متاحون لهذا الحساب.'));

Widget partnerItems(OdooDiscuss api,int account,String merchant,Map partner){
  final scope={'account_id':account,'agreement_id':partner['agreement_id']};
  final keys=<String,String>{};
  return ToolPage(title:partner['merchant'] as String,search:'البحث في أصناف الشريك',
    load:(query,cursor)=>api.mobile(MobileAction.partnerStock,{...scope,'query':query,'after_id':cursor??0}),
    content:(s,d)=>s.rows(records(d['rows']),(s,p)=>info(p['name'] as String,
      'الوحدة · ${p["unit"]} · التوفر تقديري',actions:[
        option('طلب عرض',()async{
          final text=await ask(s.context,'الكمية · ${p["unit"]}',number:true);
          if(text==null)return;
          final quantity=parseOdooQuantity(text,15);
          if(quantity==null){await s.reload(message:'أدخل كمية صحيحة أكبر من صفر.');return;}
          final line='${p["id"]}/$quantity';
          await s.run('استعلام غير ملزم',
            '$quantity ${p["unit"]} · ${p["name"]}\nالمورّد ${partner["merchant"]}\nحسابك لدى $merchant\nلا يتم الشراء أو حجز الائتمان.',()async{
              final key=keys.putIfAbsent(line,merchantRequestKey);
              final result=await api.mobile(MobileAction.inquiry,{...scope,'key':key,
                'lines':[{'product_id':p['id'],'quantity':quantity}]});
              if(result['id'] is! int||result['agreement_id']!=scope['agreement_id']||
                result['intermerchant']!=true||result['purchase_authorization_available']!=false)throw const FormatException();
              keys.remove(line);
              return 'رقم الطلب ${result["number"]}. تابع الحالة في عروض الأسعار.';
            });
        }),
      ]),next:d['next_after_id'],empty:'لا توجد أصناف متاحة في هذه الصفحة.'));
}
