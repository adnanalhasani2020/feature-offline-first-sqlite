import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'voucher_service.dart';

abstract class VoucherRecoveryService {
  Future<PendingVoucher?> pendingVoucher(int account,int? company);
  Future<VoucherRow> retryPendingVoucher(int account,int? company,PendingVoucher expected);
}

abstract class VoucherStatusService {
  Future<VoucherRow?> checkPendingVoucher(int account,int? company,PendingVoucher expected);
}

abstract class VoucherJournalStore {
  Future<String?> read(String key);
  Future<void> write(String key,String value);
  Future<void> delete(String key);
}

class SecureVoucherJournalStore implements VoucherJournalStore {
  final FlutterSecureStorage storage;
  const SecureVoucherJournalStore({this.storage=const FlutterSecureStorage(
    aOptions:AndroidOptions(resetOnError:false))});
  @override
  Future<String?> read(String key)=>storage.read(key:key);
  @override
  Future<void> write(String key,String value)=>storage.write(key:key,value:value);
  @override
  Future<void> delete(String key)=>storage.delete(key:key);
}

String voucherJournalScope(String origin,String database,int uid,int account,int? company){
  if(origin.isEmpty||database.isEmpty||uid<=0||account<=0||(company!=null&&company<=0)){
    throw const FormatException('Invalid voucher journal scope');
  }
  return 'matjari_voucher_v1_'+base64Url.encode(utf8.encode(jsonEncode([origin,database,uid,account,company])));
}

class PendingVoucher {
  final int account;
  final int? company,original,revision;
  final String key;
  final VoucherDraft draft;
  const PendingVoucher({required this.account,required this.company,required this.key,
    required this.draft,this.original,this.revision});

  String get path=>original==null?'/vouchers/v1/submit':'/vouchers/v1/replace';
  Map<String,dynamic> get payload {
    final data=voucherSubmitPayload(account,company,key,draft);
    if((original==null)!=(revision==null)||(original!=null&&(original!<=0||revision!<=0))){
      throw const FormatException('Invalid original voucher');
    }
    if(original==null)return data;
    data.remove('account_id');data.remove('kind');
    return {'voucher_id':original,'revision':revision,...data};
  }
  String encode(){
    final data=payload;
    return jsonEncode({'version':1,'account':account,'company':company,'original':original,
      'revision':revision,'kind':draft.kind,'code':draft.currency.code,'rounding':draft.currency.rounding,
      'currency_id':draft.currency.id,'key':key,'amount':data['amount'],
      'date':draft.date,'method':draft.method,'reference':data['reference'],'note':data['note']});
  }
  static PendingVoucher decode(String value,int account,int? company){
    if(value.length>16000)throw const FormatException('Invalid pending voucher');
    final raw=jsonDecode(value);
    if(raw is! Map||raw['version']!=1||raw['account']!=account||raw['company']!=company||
      raw['key'] is! String||raw['kind'] is! String||raw['code'] is! String||
      (raw['code'] as String).isEmpty||(raw['code'] as String).length>16||
      raw['rounding'] is! num||raw['currency_id'] is! int||raw['amount'] is! String||
      raw['date'] is! String||raw['method'] is! String||raw['reference'] is! String||raw['note'] is! String||
      (raw['original']!=null&&raw['original'] is! int)||(raw['revision']!=null&&raw['revision'] is! int)){
      throw const FormatException('Invalid pending voucher');
    }
    final pending=PendingVoucher(account:account,company:company,key:raw['key'] as String,
      original:raw['original'] as int?,revision:raw['revision'] as int?,
      draft:VoucherDraft(kind:raw['kind'] as String,amount:raw['amount'] as String,
        date:raw['date'] as String,method:raw['method'] as String,
        currency:VoucherCurrency(raw['currency_id'] as int,raw['code'] as String,raw['rounding'] as num),
        reference:raw['reference'] as String,note:raw['note'] as String));
    if(pending.encode()!=value)throw const FormatException('Noncanonical pending voucher');
    return pending;
  }
  VoucherRow parseResult(Object? raw){
    final row=parseVoucher(raw,account,company);
    if(row.origin!=(company==null?'customer':'merchant')||row.kind!=draft.kind||
      row.replacesId!=original||row.revision<(original==null?1:2)){
      throw const FormatException('Unconfirmed pending voucher');
    }
    if(row.revision==(original==null?1:2)&&(row.amount!=num.tryParse(draft.amount)||
      row.currency!=draft.currency.code||row.date!=draft.date||row.method!=draft.method||
      row.reference!=draft.reference.trim()||row.note!=draft.note.trim()||
      row.state!='pending'||row.paymentStatus!='unlinked')){
      throw const FormatException('Unconfirmed voucher data');
    }
    return row;
  }
}

class VoucherJournal {
  final VoucherJournalStore store;
  const VoucherJournal(this.store);
  static final _inFlight=<String>{};

  Future<PendingVoucher?> read(String scope,int account,int? company) async{
    final value=await store.read(scope);
    return value==null?null:PendingVoucher.decode(value,account,company);
  }

  Future<VoucherRow?> check(String scope,PendingVoucher expected,
      Future<Object?> Function(Map<String,dynamic>) lookup,
      {required bool Function() authorized}) async {
    if(!authorized()||!_inFlight.add(scope))throw StateError('Voucher journal unavailable');
    try{
      if(await store.read(scope)!=expected.encode()||!authorized()){
        throw StateError('Pending voucher changed');
      }
      final raw=await lookup({'account_id':expected.account,
        if(expected.company!=null)'company_id':expected.company,
        'request_key':expected.key,if(expected.original!=null)'original_id':expected.original});
      if(!authorized()||raw is! Map||raw['found'] is! bool){
        throw const FormatException('Unconfirmed submission status');
      }
      if(raw['found']==false){
        if(raw['voucher']!=null)throw const FormatException('Invalid submission status');
        return null;
      }
      final row=expected.parseResult(raw['voucher']);
      await store.delete(scope);
      return row;
    }finally{_inFlight.remove(scope);}
  }

  Future<VoucherRow> submit(String scope,PendingVoucher expected,
      Future<Object?> Function(String,Map<String,dynamic>) send,
      {required bool Function() authorized,bool recovery=false}) async{
    if(!authorized()||!_inFlight.add(scope))throw StateError('Voucher journal unavailable');
    try{
      final encoded=expected.encode();
      final saved=await store.read(scope);
      if(!authorized()||(recovery&&saved==null)||(saved!=null&&saved!=encoded)){
        throw StateError('Resolve existing pending voucher first');
      }
      if(saved==null){
        await store.write(scope,encoded);
        if(await store.read(scope)!=encoded)throw StateError('Pending voucher not durable');
      }
      if(!authorized())throw StateError('Session changed');
      final row=expected.parseResult(await send(expected.path,expected.payload));
      if(!authorized())throw StateError('Session changed');
      await store.delete(scope);
      return row;
    }finally{_inFlight.remove(scope);}
  }
}
