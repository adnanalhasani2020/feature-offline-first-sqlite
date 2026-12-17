import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/voucher_service.dart';
import 'package:matjari_merchant/chat/voucher_recovery.dart';
import 'voucher_panel_test.dart' as fixtures;

class MemoryStore implements VoucherJournalStore {
  final data=<String,String>{};
  bool failWrite=false;
  @override
  Future<String?> read(String key)async=>data[key];
  @override
  Future<void> write(String key,String value)async{
    if(failWrite)throw StateError('storage unavailable');
    data[key]=value;
  }
  @override
  Future<void> delete(String key)async{data.remove(key);}
}

PendingVoucher request({String key='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',int? original,int? revision})=>
  PendingVoucher(account:4,company:null,key:key,original:original,revision:revision,
    draft:const VoucherDraft(kind:'receipt',amount:'250.5',date:'2026-12-17',
      method:'cash',currency:VoucherCurrency(1,'YER',0.5)));

void main(){
  test('durable recovery after lost response uses exact same key and payload',()async{
    final store=MemoryStore();
    final scope=voucherJournalScope('https://odoo.example','matjari',7,4,null);
    final pending=request();
    final sent=<Map<String,dynamic>>[];
    Future<Object?> send(String path,Map<String,dynamic> data)async{
      expect(path,'/vouchers/v1/submit');
      expect(store.data[scope],pending.encode());
      sent.add(data);
      if(sent.length==1)throw StateError('lost response after commit');
      return {...fixtures.row(proposer:'customer'),'payment_date':'2026-12-17',
        'amount':250.5,'reference':'','note':''};
    }
    await expectLater(VoucherJournal(store).submit(scope,pending,send,authorized:()=>true),throwsStateError);
    final reopened=VoucherJournal(store);
    final restored=await reopened.read(scope,4,null);
    expect(restored!.key,pending.key);
    expect(restored.payload,pending.payload);
    await expectLater(reopened.submit(scope,request(key:'b'*32),send,authorized:()=>true),throwsStateError);
    expect(sent.length,1);
    expect(await reopened.read(voucherJournalScope('https://odoo.example','matjari',8,4,null),4,null),isNull);
    final row=await reopened.submit(scope,restored,send,authorized:()=>true,recovery:true);
    expect(row.id,8);
    expect(sent[0],sent[1]);
    expect(await reopened.read(scope,4,null),isNull);
  });
  test('read-only status preserves absent journal and clears only verified recorded request',()async{
    final store=MemoryStore();
    final scope=voucherJournalScope('https://odoo.example','matjari',7,4,null);
    final pending=request(),journal=VoucherJournal(store);
    await store.write(scope,pending.encode());
    final absent=await journal.check(scope,pending,(data)async{
      expect(data,{'account_id':4,'request_key':pending.key});
      return {'found':false,'voucher':null};
    },authorized:()=>true);
    expect(absent,isNull);
    expect(store.data[scope],pending.encode());
    await expectLater(journal.check(scope,pending,(data)async=>{'found':true,'voucher':{
      ...fixtures.row(proposer:'customer'),'account_id':5,
    }},authorized:()=>true),throwsFormatException);
    expect(store.data[scope],pending.encode());
    final row=await journal.check(scope,pending,(data)async=>{'found':true,'voucher':{
      ...fixtures.row(proposer:'customer'),'payment_date':'2026-12-17',
      'amount':250.5,'reference':'','note':'',
    }},authorized:()=>true);
    expect(row?.id,8);
    expect(await journal.read(scope,4,null),isNull);
  });

  test('failure to persist or changed session never sends request',()async{
    final store=MemoryStore()..failWrite=true;
    final scope=voucherJournalScope('https://odoo.example','matjari',7,4,null);
    var calls=0;
    Future<Object?> send(String path,Map<String,dynamic> data)async{calls++;return null;}
    await expectLater(VoucherJournal(store).submit(scope,request(),send,authorized:()=>true),throwsStateError);
    expect(calls,0);
    store.failWrite=false;
    await expectLater(VoucherJournal(store).submit(scope,request(),send,authorized:()=>false),throwsStateError);
    expect(calls,0);
    await expectLater(VoucherJournal(store).submit(scope,request(),send,authorized:()=>true,recovery:true),throwsStateError);
    expect(calls,0);
  });
  test('replacement retry retains original ID and revision and rejects different scope',(){
    final pending=request(original:8,revision:3);
    final restored=PendingVoucher.decode(pending.encode(),4,null);
    expect(restored.path,'/vouchers/v1/replace');
    expect(restored.payload['voucher_id'],8);
    expect(restored.payload['revision'],3);
    expect(restored.payload.containsKey('kind'),isFalse);
    expect(()=>PendingVoucher.decode(pending.encode(),5,null),throwsFormatException);
    expect(()=>PendingVoucher.decode(pending.encode(),4,2),throwsFormatException);
  });
}
