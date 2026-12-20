import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/mobile_tools.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

void main(){
  test('amount groups the integer part only',(){
    expect(amount(1234567.123456),'1,234,567.123456');
    expect(amount(-1000.5),'-1,000.5');
    expect(amount(5.0),'5');
  });
  test('only fixed versioned service paths are exposed',(){
    final paths=MobileAction.values.map((a)=>a.path).toSet();
    expect(paths.length,MobileAction.values.length);
    for(final path in paths){
      expect(path,matches(RegExp(r'^/[a-z_]+/v1/[a-z_/-]+$')));
    }
    expect(()=>records([{},1]),throwsFormatException);
  });
  testWidgets('an ambiguous result hides the action until refreshed',(tester)async{
    var sent=0;
    await tester.pumpWidget(MaterialApp(home:ToolPage(title:'اختبار',load:(_,cursor)async=>true,
      content:(s,data)=>option('إرسال',()=>s.run('مراجعة','طلب',()async{
        sent++;
        throw const FormatException();
      })))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال'));
    await tester.pumpAndSettle();
    expect(sent,0);
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(sent,1);
    expect(find.text('إرسال'),findsNothing);
    await tester.tap(find.text('تحديث الحالة'));
    await tester.pumpAndSettle();
    expect(find.text('إرسال'),findsOneWidget);
    expect(sent,1);
  });
}
