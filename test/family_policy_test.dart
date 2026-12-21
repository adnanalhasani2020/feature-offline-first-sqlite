import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/family_policy.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

const period={'limit':1000,'used':200,'remaining':800,'starts_at':'2026-12-21','ends_at':'2026-12-22'};
const grant={'id':5,'merchant':'متجر الأسرة','currency':'YER','limit':10000,'used':200,'revoked':false,
  'periods':{'daily':period,'weekly':period,'monthly':period},
  'purchase_limits':{'per_purchase_limit':null,'daily_purchase_count':2,'daily_used_count':1,'daily_remaining_count':1},
  'single_purchase':{'enabled':false,'consumed':false,'available':true}};
const request={'id':8,'grant_id':5,'kind':'daily','merchant':'متجر الأسرة','member':'أحمد','currency':'YER',
  'old_limit':1000,'requested_limit':1500,'reason':'احتياجات المنزل','state':'pending','expires_at':'2026-12-22'};

void main(){
  test('limits accept only positive monetary values and scoped increase requests',(){
    expect(parsePolicyCap('0'),isNull);
    expect(parsePolicyCap('-1'),isNull);
    expect(parsePolicyCap('1500'),1500);
    expect(limitRequestSnapshot(request,5)['requested_limit'],1500);
    expect(()=>limitRequestSnapshot(request,7),throwsFormatException);
    expect(()=>limitRequestSnapshot({...request,'requested_limit':500},5),throwsFormatException);
  });
  test('report period is inclusive and capped at 366 UTC calendar days',(){
    expect(validReportRange(DateTime(2024,1,1),DateTime(2024,12,31)),isTrue);
    expect(validReportRange(DateTime(2024,1,1),DateTime(2025,1,1)),isFalse);
    expect(validReportRange(DateTime(2024,1,2),DateTime(2024,1,1)),isFalse);
    expect(reportDate(DateTime(2026,2,3)),'2026-02-03');
  });
  testWidgets('member cannot edit period policies',(tester)async{
    await tester.pumpWidget(MaterialApp(home:familyGrantPolicy((op,params)async{
      expect(op,MobileAction.grants);expect(params,{'family_id':2});return [grant];
    },2,5,false)));
    await tester.pumpAndSettle();
    expect(find.text('تعديل الحد'),findsNothing);
    expect(find.text('تعديل حدود العمليات'),findsNothing);
    expect(find.text('السقف اليومي'),findsOneWidget);
  });
  testWidgets('owner approves a scoped request only after confirmation',(tester)async{
    var approved=false;final actions=<MobileAction>[];
    await tester.pumpWidget(MaterialApp(home:familyLimitRequests((op,params)async{
      actions.add(op);
      if(op==MobileAction.grants)return [grant];
      if(op==MobileAction.familyLimitRequests)return {'rows':[{...request,'state':approved?'approved':'pending'}, {...request,'id':9,'grant_id':7,'member':'عضو آخر'}],'next_before_id':null};
      expect(op,MobileAction.familyLimitDecide);expect(params,{'request_id':8,'accept':true});approved=true;return {...request,'state':'approved'};
    },2,5,true)));
    await tester.pumpAndSettle();
    expect(find.textContaining('عضو آخر'),findsNothing);
    await tester.ensureVisible(find.text('قبول'));
    await tester.tap(find.text('قبول'));await tester.pumpAndSettle();
    expect(actions.contains(MobileAction.familyLimitDecide),isFalse);
    await tester.tap(find.text('تأكيد'));await tester.pumpAndSettle();
    expect(actions.contains(MobileAction.familyLimitDecide),isTrue);
    expect(find.textContaining('مقبول'),findsOneWidget);
  });
}
