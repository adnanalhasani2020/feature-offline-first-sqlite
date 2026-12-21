import 'package:flutter/material.dart';
import 'mobile_tools.dart';
import 'odoo_discuss.dart';
import 'merchant_chat.dart' show merchantRequestKey;
import 'remote_catalog_panel.dart' show parseOdooQuantity;

typedef FamilyCall = Future<dynamic> Function(MobileAction action, Params params);

int _id(dynamic value) {
  if (value is! int || value <= 0) throw const FormatException();
  return value;
}
String _text(dynamic value) {
  if (value is! String || value.trim().isEmpty) throw const FormatException();
  return value;
}
num _money(dynamic value) {
  if (value is! num || !value.isFinite || value < 0) throw const FormatException();
  return value;
}
String _moneyLabel(dynamic value, String currency) => '${amount(_money(value))} $currency';

/// The member-facing service never represents a quote or consent as a purchase.
Map familyInquiry(dynamic row, {int? expectedId, int? supplier}) {
  if (row is! Map || row['family_inquiry'] != true || row['sponsor_acceptance_required'] != true ||
      row['purchase_authorization_available'] != false || row['credit_reserved'] != false) throw const FormatException();
  final id = _id(row['id']);
  if (expectedId != null && expectedId != id) throw const FormatException();
  if (supplier != null && _id(row['supplier_id']) != supplier) throw const FormatException();
  _text(row['number']); _text(row['currency']); _text(row['stage']); _text(row['state']); _money(row['total']);
  if (row['family_approval_required'] is! bool || row['offer_current'] is! bool) throw const FormatException();
  for (final line in records(row['lines'])) {
    _id(line['product_id']); _text(line['name']); _text(line['unit']);
    final quantity = line['quantity'];
    if (quantity is! num || !quantity.isFinite || quantity <= 0) throw const FormatException();
    _money(line['price_unit']); _money(line['total']);
  }
  return row;
}

Map familyConsent(dynamic row, int grant, {int? order}) {
  if (row is! Map || row['grant_id'] != grant) throw const FormatException();
  _id(row['id']); _text(row['member']); _text(row['merchant']); _text(row['currency']);
  _money(row['amount']); _text(row['state']); _text(row['expires_at']);
  final reference = _text(row['reference']);
  if (order != null && (reference != 'sale.order:$order' || row['authorization_available'] != false || row['credit_reserved'] != false)) {
    throw const FormatException();
  }
  for (final p in records(row['products'])) { _id(p['id']); _text(p['name']); }
  if (row['details'] is! Map) throw const FormatException();
  return row;
}

const inquiryStates = {'requested':'بانتظار عرض التاجر','offered':'عرض سعر متاح',
  'accepted':'وافق رب الأسرة على العرض','confirmed':'تم تأكيد الطلب في أودو',
  'withdrawn':'مسحوب','rejected':'مرفوض','cancelled':'ملغى','expired':'منتهي'};
const consentStates = {'missing':'لم يُطلب الإذن','pending':'بانتظار موافقة رب الأسرة','approved':'تمت الموافقة',
  'rejected':'مرفوض','withdrawn':'مسحوب','expired':'منتهي الصلاحية','obsolete':'لم يعد صالحًا',
  'stale':'تغير العرض','consumed':'استُخدم الإذن','not_required':'الإذن غير مطلوب',
  'offer_unavailable':'العرض غير متاح','invalid_decision':'موافقة غير صالحة'};

Widget familyPartnerSettings(FamilyCall call, int grant, String merchant) => ToolPage(
  title: 'صلاحيات الشراء من الشركاء', load: (_, __) async => true,
  content: (s, _) {
    Future<void> change(MobileAction action, bool enabled, String label, String detail) => s.run(label, detail, () async {
      final result = await call(action, {'grant_id': grant, 'enabled': enabled});
      if (result is! Map || result['grant_id'] != grant || result['enabled'] != enabled ||
          (action == MobileAction.familyPartnerBrowsing ? result['purchase_authorization_available'] != false : result['authorization_available'] != false)) {
        throw const FormatException();
      }
      return enabled ? 'تم التفعيل في أودو.' : 'تم الإيقاف في أودو.';
    });
    Widget setting(String title, String detail, MobileAction action) => Card(child: Padding(padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(s.context).textTheme.titleMedium), Text(detail),
        Wrap(spacing: 8, children: [
          FilledButton(onPressed: () => change(action, true, 'تفعيل $title؟', '$merchant\n$detail'), child: const Text('تفعيل')),
          OutlinedButton(onPressed: () => change(action, false, 'إيقاف $title؟', '$merchant\nسيمنع العضو من متابعة هذه العملية وفق سياسة أودو.'), child: const Text('إيقاف')),
        ]),
      ])));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(merchant, style: Theme.of(s.context).textTheme.headlineSmall),
      const Text('هذه إعدادات للتفويض الحالي، ولا تسمح بالشراء أو تجاوز سقف الأسرة. لا تُرجع خدمة التفويض الحالة الحالية لهذين الإعدادين؛ اختر الإجراء المطلوب.'),
      setting('تصفح الشركاء', 'يتيح للعضو تصفح أصناف الشركاء المسموح بها.', MobileAction.familyPartnerBrowsing),
      setting('طلبات عروض الشركاء', 'يتيح إرسال استعلام غير ملزم بعد تفعيل التصفح.', MobileAction.familyPartnerSetting),
    ]);
  });

Widget familyPartners(FamilyCall call, int grant, String merchant) => ToolPage(title:'شركاء $merchant',
  load: (_, cursor) async {
    final data = await call(MobileAction.familyPartners, {'grant_id': grant, 'after_id': cursor ?? 0});
    if (data is! Map || data['family_browsing_only'] != true || data['purchase_authorization_available'] != false) throw const FormatException();
    return data;
  }, content: (s,d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('تظهر المتاجر والأصناف المسموح بها بحسب تفويض الأسرة. لا يوجد شراء مباشر.'),
    s.rows(records(d['rows']), (s,r) => ListTile(leading: const Icon(Icons.storefront_outlined),
      title: Text(_text(r['merchant'])), subtitle: Text(r['stockout_only'] == true ? 'بدائل للأصناف النافدة' : 'استعراض وطلب عرض'),
      trailing: const Icon(Icons.chevron_left), onTap: () => s.open(familyPartnerCatalog(call, grant, merchant, r))),
      next: d['next_after_id'], empty:'لا يوجد شركاء متاحون في هذه الصفحة.'),
  ]));

Widget familyPartnerCatalog(FamilyCall call, int grant, String merchant, Map partner) {
  final scope = {'grant_id': grant, 'agreement_id': _id(partner['agreement_id'])};
  final supplier = _id(partner['merchant_id']);
  final keys = <String,String>{};
  return ToolPage(title:_text(partner['merchant']),search:'البحث في الأصناف المسموح بها',
    load: (query,cursor) async {
      final data=await call(MobileAction.familyPartnerCatalog, {...scope, 'query':query,'after_id':cursor??0});
      if (data is! Map || data['family_browsing_only'] != true || data['purchase_authorization_available'] != false ||
          data['availability_guaranteed'] != false) throw const FormatException();
      return data;
    }, content:(s,d)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text('حساب رب الأسرة لدى $merchant · التوفر تقديري والأسعار تحدد في عرض أودو.'),
      s.rows(records(d['rows']),(s,p)=>info(_text(p['name']),
        'الوحدة · ${_text(p['unit'])}${p['available_quantity'] is num ? " · ${amount(p['available_quantity'] as num)} متاحة تقديريًا" : ""}',
        actions:[option('طلب عرض سعر',()async{
          final product=_id(p['id']);
          final input=await ask(s.context,'الكمية · ${p["unit"]}',number:true);
          if(input==null||!s.mounted)return;
          final quantity=parseOdooQuantity(input,15);
          if(quantity==null){await s.reload(message:'أدخل كمية موجبة صالحة.');return;}
          await s.run('إرسال طلب عرض غير ملزم؟', '${p["name"]} · $quantity ${p["unit"]}\n'
            'المورد ${partner["merchant"]} · يحتاج الطلب إلى موافقة رب الأسرة والتاجر، ولا يحجز رصيدًا.',()async{
            final line='$product/$quantity';
            final key=keys.putIfAbsent(line,merchantRequestKey);
            final r=familyInquiry(await call(MobileAction.familyPartnerRequest,{...scope,'key':key,
              'lines':[{'product_id':product,'quantity':quantity}]}),supplier:supplier);
            keys.remove(line);
            return 'أُرسل الطلب ${r["number"]}. راجع سجل طلبات الشركاء.';
          });
        })]),next:d['next_after_id'],empty:'لا توجد أصناف متاحة ومسموح بها في هذه الصفحة.'),
    ]));
}

Widget familyPartnerRequests(FamilyCall call,int grant) => ToolPage(title:'طلبات عروض الشركاء',
  load:(_,cursor)=>call(MobileAction.familyPartnerRequests,{'grant_id':grant,if(cursor!=null)'before_id':cursor}),
  content:(s,d)=>s.rows(records(d['rows']),(s,raw){
    final r=familyInquiry(raw), id=_id(r['id']), currency=_text(r['currency']);
    final state=r['stage'], approval=r['family_purchase_approval'];
    final status=approval is Map?approval['status']:null;
    final pending=['requested','offered','accepted'].contains(state)&&['draft','sent'].contains(r['state']);
    final current=r['offer_current']==true;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      info(_text(r['number']), '${r["supplier"]??"المورد"} · ${inquiryStates[state]??"راجع الحالة"}'),
      Text('${current?"العرض الحالي":"قيمة تقديرية أو تاريخية"} · ${_moneyLabel(r["total"],currency)}'),
      for(final line in records(r['lines']))ListTile(contentPadding:EdgeInsets.zero,title:Text(_text(line['name'])),
        subtitle:Text('${amount(line["quantity"] as num)} ${line["unit"]} · ${_moneyLabel(line["total"],currency)}')),
      if(status!=null)Text('إذن الشراء · ${consentStates[status]??"قيد التحقق"}'),
      if(state!='confirmed')const Text('لا يعني العرض أو الإذن تأكيد الشراء أو حجز الائتمان.'),
      Wrap(spacing:8,children:[
        if(pending&&current&&r['family_approval_required']==true&&status=='missing')option('طلب إذن الشراء',()=>s.run(
          'طلب موافقة رب الأسرة؟','${r["number"]} · ${_moneyLabel(r["total"],currency)}\nلا يتم تنفيذ البيع.',()async{
            final response=familyConsent(await call(MobileAction.familyPartnerApproval,{'grant_id':grant,'order_id':id}),grant,order:id);
            return 'حالة الإذن · ${consentStates[response["state"]]??"قيد التحقق"}';
          })),
        if(pending)option('سحب الطلب',()=>s.run('سحب طلب ${r["number"]}؟','يُسحب الطلب غير المنفذ وفق تحقق أودو.',()async{
          final result=familyInquiry(await call(MobileAction.familyPartnerWithdraw,{'grant_id':grant,'order_id':id}),expectedId:id);
          if(result['stage']!='withdrawn'||result['state']!='cancel')throw const FormatException();
          return 'تم سحب الطلب.';
        })),
      ]),
    ]);
  },next:d['next_before_id'],empty:'لا توجد طلبات في هذه الصفحة.'));

Widget familyPurchaseApprovals(FamilyCall call,int grant,bool owner) => ToolPage(title:owner?'مراجعة أذونات الشراء':'أذونات الشراء الخاصة بي',
  load:(_,cursor)=>call(MobileAction.familyApprovals,{if(cursor!=null)'before_id':cursor}),
  content:(s,d)=>s.rows(records(d['rows']).where((r)=>r['grant_id']==grant).toList(),(s,raw){
    final r=familyConsent(raw,grant), id=_id(r['id']), currency=_text(r['currency']);
    final details=r['details'] as Map;
    final lines=details['lines'] is List?records(details['lines']):const <Map>[];
    final status=r['state'];
    Future<void> decide(bool accept)=>s.run(accept?'الموافقة على الإذن؟':'رفض الإذن؟',
      '${r["member"]} · ${r["merchant"]}\n${_moneyLabel(r["amount"],currency)} · ${r["reference"]}\n'
      'هذا إذن شراء مرتبط بالمستند، وليس شراءً أو دفعًا.',()async{
        final result=familyConsent(await call(MobileAction.familyApprovalDecide,{'request_id':id,'accept':accept}),grant);
        if(result['id']!=id||result['reference']!=r['reference']||result['state']!=(accept?'approved':'rejected'))throw const FormatException();
        return accept?'تم تسجيل الموافقة.':'تم رفض الإذن.';
      });
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      info(_text(r['merchant']), '${r["member"]} · ${consentStates[status]??"قيد التحقق"}'),
      Text(_moneyLabel(r['amount'],currency),style:Theme.of(s.context).textTheme.titleLarge),
      Text('ينتهي · ${r["expires_at"]} UTC'),Text('المستند · ${r["reference"]}'),
      if(lines.isEmpty)for(final p in records(r['products']))Text('• ${p["name"]}'),
      for(final line in lines)ListTile(contentPadding:EdgeInsets.zero,title:Text(_text(line['name'])),
        subtitle:Text([
          '${line["quantity"]??""} ${line["unit"]??""}',
          if(line['unit_price'] is num || line['price'] is num) 'سعر الوحدة ${_moneyLabel(line["unit_price"]??line["price"],currency)}',
          if(line['discount'] is num && line['discount']!=0) 'خصم ${amount(line["discount"] as num)}٪',
          if(line['total'] is num) 'الإجمالي ${_moneyLabel(line["total"],currency)}',
        ].join(' · '))),
      Wrap(spacing:8,children:[
        if(owner&&status=='pending')...[
          FilledButton(onPressed:()=>decide(true),child:const Text('موافقة')),
          OutlinedButton(onPressed:()=>decide(false),child:const Text('رفض')),
        ],
        if(!owner&&['pending','approved'].contains(status))option('سحب الإذن',()=>s.run('سحب إذن الشراء؟','${r["reference"]} · ${r["merchant"]}',()async{
          final result=familyConsent(await call(MobileAction.familyApprovalWithdraw,{'request_id':id}),grant);
          if(result['id']!=id||result['state']!='withdrawn')throw const FormatException();
          return 'تم سحب الإذن.';
        })),
      ]),
    ]);
  },next:d['next_before_id'],empty:'لا توجد أذونات لهذا التفويض في الصفحة الحالية.'));

Widget familySpendHistory(FamilyCall call,int grant) => ToolPage(title:'سجل إنفاق التفويض',
  load:(_,cursor)=>call(MobileAction.familyHistory,{'grant_id':grant,if(cursor!=null)'before_id':cursor}),
  content:(s,d)=>s.rows(records(d['rows']),(s,r){
    final currency=_text(r['currency']);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      info(_text(r['reference']), '${const {"reserved":"محجوز","posted":"مرحل","released":"محرر"}[r["state"]]??"راجع الحالة"} · ${r["created_at"]} UTC'),
      Text('${_moneyLabel(r["amount"],currency)} · المسترد ${_moneyLabel(r["refunded_amount"],currency)}'),
      Text('الصافي · ${_moneyLabel(r["net_amount"],currency)}',style:Theme.of(s.context).textTheme.titleMedium),
      for(final p in records(r['products']))Text('• ${_text(p["name"])}'),
    ]);
  },next:d['next_before_id'],empty:'لا توجد عمليات إنفاق مسجلة.'));
