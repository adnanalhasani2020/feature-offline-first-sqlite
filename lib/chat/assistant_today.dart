part of 'assistant_chat.dart';

/// Current open queues, not totals for a calendar day.
class MerchantBrief {
  final String company;
  final int companyId, incoming;
  final int? requested, accepted, expiry;
  final VoucherCounts? vouchers;
  const MerchantBrief._(this.company,this.companyId,this.incoming,this.requested,
    this.accepted,this.expiry,this.vouchers);

  factory MerchantBrief.read(int companyId,Map data){
    int count(dynamic value){
      if(value is! int||value<0)throw const FormatException();
      return value;
    }
    final name=data['company'],orders=data['orders'],vouchers=data['vouchers'];
    if(companyId<=0||data['company_id']!=companyId||name is! String||name.trim().isEmpty||
        (orders!=null&&orders is! Map)||(vouchers!=null&&vouchers is! VoucherCounts)){
      throw const FormatException();
    }
    return MerchantBrief._(name,companyId,count(data['incoming']),
      orders is Map?count(orders['requested']??0):null,
      orders is Map?count(orders['accepted']??0):null,
      data['stock']==true&&data['expiry']!=null?count(data['expiry']):null,
      vouchers as VoucherCounts?);
  }
}

class _TodayCard extends StatefulWidget {
  final OdooDiscuss api;
  final void Function(MerchantAssistantTool,String?) open;
  final List<String> fields;
  const _TodayCard({super.key,this.fields = briefFields,required this.api,required this.open});
  @override State<_TodayCard> createState()=>_TodayCardState();
}

class _TodayCardState extends State<_TodayCard> {
  MerchantBrief? brief;
  bool loading=false;
  String? error;
  @override void initState(){super.initState();refresh();}
  Future<void> refresh()async{
    if(loading||!mounted)return;
    setState((){loading=true;brief=null;error=null;});
    try{
      final company=await widget.api.merchantCompany();
      if(!mounted)return;
      if(company==null||company<=0){
        setState(()=>error='ملخص المتجر متاح لحساب تاجر مخوّل.');
        return;
      }
      final data=await loadMerchantToday(widget.api,company);
      final snapshot=MerchantBrief.read(company,data);
      if(mounted)setState(()=>brief=snapshot);
    }catch(_){
      if(mounted)setState(()=>error='تعذّرت قراءة المتجر. راجع الاتصال والصلاحيات.');
    }finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> visit(Widget page)async{
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>page));
    if(mounted)await refresh();
  }
  @override Widget build(BuildContext context){
    final data=brief;
    final colors=Theme.of(context).colorScheme;
    Widget metric(String label,int count,VoidCallback onTap)=>ListTile(
      contentPadding:EdgeInsets.zero,onTap:onTap,
      leading:CircleAvatar(backgroundColor:count>0?colors.primaryContainer:colors.surfaceContainerHighest,
        child:FittedBox(child:Padding(padding:const EdgeInsets.all(5),child:Text('$count',
          style:TextStyle(color:count>0?colors.onPrimaryContainer:colors.onSurface))))),
      title:Text(label),trailing:const Icon(Icons.chevron_left));
    return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          Expanded(child:Text(data?.company??'ملخص المتجر',style:Theme.of(context).textTheme.titleLarge)),
          IconButton(onPressed:loading?null:refresh,tooltip:'تحديث ملخص المتجر',icon:const Icon(Icons.refresh)),
        ]),
        if(loading)const LinearProgressIndicator(),
        if(error!=null)Text(error!,style:TextStyle(color:colors.error)),
        if(data!=null)...[
          const Text('المهام المفتوحة حاليًا في أودو'),
          for (final field in widget.fields)
            switch (field) {
              'requested' when data.requested != null => metric('طلبات جديدة', data.requested!,
                () => widget.open(MerchantAssistantTool.orders, 'requested')),
              'accepted' when data.accepted != null => metric('طلبات وافق عليها العملاء', data.accepted!,
                () => widget.open(MerchantAssistantTool.orders, 'accepted')),
              'incoming' => metric('طلبات فتح حساب واردة', data.incoming,
                () => visit(accountRequests(widget.api, company: data.companyId))),
              'review' when data.vouchers != null => metric('سندات تحتاج ردك', data.vouchers!.review,
                () => visit(voucherQueue(widget.api, data.companyId, false))),
              'accounting' when data.vouchers != null => metric('سندات تنتظر المحاسبة', data.vouchers!.accounting,
                () => visit(voucherQueue(widget.api, data.companyId, true))),
              'expiry' when data.expiry != null => metric('أرصدة تحتاج مراجعة الصلاحية خلال 30 يومًا', data.expiry!,
                () => widget.open(MerchantAssistantTool.expiry, null)),
              _ => const Text('هذا المؤشر غير متاح حاليًا.'),
            },
        ],
      ])));
  }
}
