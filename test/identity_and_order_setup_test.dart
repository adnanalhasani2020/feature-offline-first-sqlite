import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/auth/identity_page.dart';
import 'package:matjari_merchant/auth/phone_identity.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart' show ChatFailure;
import 'package:matjari_merchant/setup/store_setup.dart';

const token='<input name="csrf_token" value="token"/>';
String start({bool signed=true})=>'<form action="/platform/start">$token${signed?'<input name="password"/>':''}</form>';
String check(String n)=>'<form action="/platform/check">$token<label for="otp"><b>$n</b></label></form>';
String finish({bool signed=true})=>'<form action="/platform/finish">$token${signed?'':'<input name="confirm"/><input name="password"/>'}</form>';
String page(String content,{String? identity})=>'<section dir="rtl">${identity==null?'':'<p><strong>M-00000009</strong><strong>$identity</strong></p>'}$content</section>';

class Orders {
  int company=7;
  bool admin=true;
  final flags={for(final k in orderFlags)k:false};
  final writes=<Values>[];
  late final service=StoreSetup(7,9,()async=>company,rpc);
  Future<dynamic> rpc(String path,Values p)async{
    expect(path,'/web/dataset/call_kw');
    expect(p['kwargs']['context']['allowed_company_ids'],[7]);
    switch('${p['model']}.${p['method']}'){
      case 'res.users.has_group':
        expect(p['args'],[[9],'base.group_system']);return admin;
      case 'res.company.read':
        expect(p['args'],[[7]]);
        return [{'id':7,'active':true,...flags,'matjari_remote_product_ids':[1,2]}];
      case 'res.company.write':
        expect((p['args'] as List).first,[7]);
        final patch=(p['args'] as List).last as Values;
        writes.add(patch);
        flags.addAll(patch.cast<String,bool>());
        return true;
      default:fail('Unexpected RPC');
    }
  }
}

void main(){
  test('Phone portal rejects anonymous enrollment and conflicting account',(){
    expect(()=>IdentitySnapshot.parse(page(start(signed:false)),9),throwsA(isA<ChatFailure>()));
    expect(()=>IdentitySnapshot.parse(page(finish(signed:false)),9),throwsA(isA<ChatFailure>()));
    expect(()=>IdentitySnapshot.parse(page(start(signed:false),identity:'+967700000000'),7),throwsA(isA<ChatFailure>()));
  });

  test('Link existing account with password, OTP and native confirmation',()async{
    const target='+967700000000';
    final calls=<String>[];
    final flow=PhoneIdentityFlow(9,(path,form)async{
      calls.add(path);
      if(path!='/platform')expect(form!['csrf_token'],'token');
      switch(path){
        case '/platform':return page(start());
        case '/platform/start':
          expect(form,{'number':target,'channel':'sms','password':'existing-password','csrf_token':'token'});
          return page(check(target)+start());
        case '/platform/check':
          expect(form!['code'],'123456');return page(finish());
        case '/platform/finish':
          expect(form,{'csrf_token':'token'});return page('',identity:target);
      }
      fail('Unexpected route');
    });
    await flow.refresh();
    expect(flow.snapshot!.verified,false);
    await flow.send(target,'sms','existing-password');
    await flow.verify('١٢٣٤٥٦');
    expect(flow.canConfirm,true);
    await flow.finish();
    expect(flow.snapshot!.phone,target);
    expect(flow.snapshot!.account,'M-00000009');
    expect(calls,['/platform','/platform/start','/platform/check','/platform/finish']);
  });

  test('Changing number verifies current and new numbers',()async{
    const old='+967700000000',target='+967700000001';
    var step=0;
    final flow=PhoneIdentityFlow(9,(path,form)async{
      switch(path){
        case '/platform':return page(start(signed:false),identity:old);
        case '/platform/start':
          expect(form!.containsKey('password'),false);
          return page(check(old)+start(signed:false),identity:old);
        case '/platform/check':
          return step++==0?page(check(target)+start(signed:false),identity:old):page(finish(),identity:old);
        case '/platform/finish':return page('',identity:target);
      }
      fail('Unexpected route');
    });
    await flow.refresh();await flow.send(target,'whatsapp','');
    expect(flow.snapshot!.destination,old);
    await flow.verify('123456');expect(flow.snapshot!.destination,target);
    await flow.verify('123456');await flow.finish();
    expect(flow.snapshot!.phone,target);
  });

  test('Uncertain writes require reload and resumed unknown target is not committed',()async{
    var calls=0;
    final flow=PhoneIdentityFlow(9,(path,form)async{
      if(path=='/platform')return page(finish());
      calls++;return page('');
    });
    await flow.refresh();
    expect(flow.canConfirm,false);
    await expectLater(flow.finish(),throwsA(isA<ChatFailure>()));
    expect(calls,0);
  });

  testWidgets('Identity page scrolls on small phone and requests no password on load',(tester)async{
    tester.view.physicalSize=const Size(320,480);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    final flow=PhoneIdentityFlow(9,(path,form)async{
      expect(path,'/platform');expect(form,null);return page(start());
    });
    await tester.pumpWidget(MaterialApp(home:IdentityPage(flow:flow)));
    await tester.pumpAndSettle();
    expect(find.text('حسابي وهويتي'),findsOneWidget);
    expect(find.text('كلمة مرور حسابك الحالي'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('Remote order settings write changed allowlisted flags only',()async{
    final s=Orders();
    final old=await s.service.orderSettings();
    expect(old.productCount,2);
    await s.service.saveOrderSettings(old,{...old.flags,orderEnabled:true,orderBank:true});
    expect(s.writes.single,{orderEnabled:true,orderBank:true});
    await expectLater(s.service.saveOrderSettings(old,{...old.flags,orderEnabled:true}),throwsA(isA<ChatFailure>()));
    expect(s.writes.length,1);
  });

  test('Reject wrong tenant, unprivileged access and unexpected fields',()async{
    final s=Orders();final old=await s.service.orderSettings();
    await expectLater(s.service.saveOrderSettings(old,{...old.flags,'other':true}),throwsA(isA<ChatFailure>()));
    s.admin=false;
    await expectLater(s.service.saveOrderSettings(old,{...old.flags,orderEnabled:true}),throwsA(isA<ChatFailure>()));
    s.admin=true;s.company=8;
    await expectLater(s.service.orderSettings(),throwsA(isA<ChatFailure>()));
    expect(s.writes,isEmpty);
  });
}
