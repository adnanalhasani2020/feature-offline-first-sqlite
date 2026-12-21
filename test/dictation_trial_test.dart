import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/dictation_trial.dart';

void main(){
  testWidgets('standalone Arabic test updates locally without Odoo or microphone',(tester)async{
    tester.view.physicalSize=const Size(320,640);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:DictationTrial())));
    expect(find.text('سكر'),findsOneWidget);
    expect(find.text('تونة'),findsOneWidget);
    await tester.enterText(find.byType(TextField),'أريد ٣ أكياس دقيق');
    await tester.pumpAndSettle();
    expect(find.text('دقيق'),findsOneWidget);
    expect(find.text('3'),findsOneWidget);
    expect(find.text('تونة'),findsNothing);
    await tester.tap(find.text('استعادة المثال'));await tester.pumpAndSettle();
    expect(find.text('تونة'),findsOneWidget);
  });
}
