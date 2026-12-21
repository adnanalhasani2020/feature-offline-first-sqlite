import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/family_external.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

const inquiry = {'id': 12,'number':'S12','supplier_id': 6,'supplier':'المورد','currency':'YER','total':500,
  'stage':'offered','state':'sent','offer_current':true,'family_approval_required':true,
  'family_inquiry':true,'sponsor_acceptance_required':true,'purchase_authorization_available':false,'credit_reserved':false,
  'lines':[{'product_id':7,'name':'أرز','unit':'كيس','quantity':2,'price_unit':250,'total':500}],
  'family_purchase_approval':{'status':'missing'}};
const consent = {'id':8,'grant_id':5,'member':'أحمد','merchant':'متجر الأسرة','currency':'YER','amount':500,
  'state':'pending','reference':'sale.order:12','expires_at':'2027-01-01 00:00:00','products':[{'id':7,'name':'أرز'}],
  'details':{'lines':[{'name':'أرز','quantity':2,'unit':'كيس','unit_price':250,'total':500}]}};

void main(){
  test('family requests and approval responses must be scoped and not authorize payment',(){
    expect(familyInquiry(inquiry,supplier:6)['id'],12);
    expect(()=>familyInquiry(inquiry,supplier:7),throwsFormatException);
    expect(()=>familyInquiry({...inquiry,'credit_reserved':true}),throwsFormatException);
    expect(()=>familyInquiry({...inquiry,'purchase_authorization_available':true}),throwsFormatException);
    expect(()=>familyConsent(consent,6),throwsFormatException);
    expect(()=>familyConsent(consent,5,order:12),throwsFormatException);
    expect(familyConsent({...consent,'authorization_available':false,'credit_reserved':false},5,order:12)['id'],8);
  });
  testWidgets('owner only decides requests for the active grant after confirmation',(tester)async{
    final calls=<MobileAction>[];
    var approved=false;
    await tester.pumpWidget(MaterialApp(home:familyPurchaseApprovals((action,params)async{
      calls.add(action);
      if(action==MobileAction.familyApprovals)return {'rows':[
        {...consent,'state':approved?'approved':'pending'}, {...consent,'id':9,'grant_id':11,'member':'عضو آخر'}], 'next_before_id':null};
      expect(action,MobileAction.familyApprovalDecide);
      expect(params,{'request_id':8,'accept':true});
      approved=true;
      return {...consent,'state':'approved'};
    },5,true)));
    await tester.pumpAndSettle();
    expect(find.textContaining('عضو آخر'),findsNothing);
    await tester.ensureVisible(find.text('موافقة'));
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    expect(calls,[MobileAction.familyApprovals]);
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(calls,[MobileAction.familyApprovals,MobileAction.familyApprovalDecide,MobileAction.familyApprovals]);
    expect(find.textContaining('تمت الموافقة'),findsOneWidget);
  });
  testWidgets('member cannot approve their own consent',(tester)async{
    await tester.pumpWidget(MaterialApp(home:familyPurchaseApprovals((_,__)async=>
      {'rows':[consent],'next_before_id':null},5,false)));
    await tester.pumpAndSettle();
    expect(find.text('موافقة'),findsNothing);
    expect(find.text('سحب الإذن'),findsOneWidget);
  });
}
