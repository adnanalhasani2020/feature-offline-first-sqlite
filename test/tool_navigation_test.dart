import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/mobile_tools.dart';

void main() {
  testWidgets('search, clear, and return to previous cursor', (tester) async {
    final loads = <(String, int?)>[];
    await tester.pumpWidget(MaterialApp(home: ToolPage(title: 'قائمة',search: 'بحث بالاسم',
      load: (query, cursor) async { loads.add((query, cursor)); return cursor ?? 0; },
      content: (s, data) => Column(children: [Text('نتيجة $data'),
        if (data == 0) OutlinedButton(onPressed: () => s.reload(cursor: 5), child: const Text('الصفحة التالية'))]),
    )));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'أرز');
    await tester.tap(find.byTooltip('بحث'));
    await tester.pumpAndSettle();
    expect(loads.last, ('أرز', null));
    await tester.tap(find.text('الصفحة التالية'));
    await tester.pumpAndSettle();
    expect(loads.last, ('أرز', 5));
    expect(find.text('نتيجة 5'), findsOneWidget);
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();
    expect(loads.last, ('أرز', 5));
    expect(find.text('نتيجة 5'), findsOneWidget);
    await tester.tap(find.text('الصفحة السابقة'));
    await tester.pumpAndSettle();
    expect(loads.last, ('أرز', null));
    expect(find.text('الصفحة السابقة'), findsNothing);
    await tester.tap(find.byTooltip('مسح البحث'));
    await tester.pumpAndSettle();
    expect(loads.last, ('', null));
  });
  testWidgets('failed refresh keeps the current search and page for retry', (tester) async {
    var fail=false;
    final loads=<(String,int?)>[];
    await tester.pumpWidget(MaterialApp(home:ToolPage(title:'قائمة',search:'بحث',
      load:(query,cursor)async{
        loads.add((query,cursor));
        if(fail)throw const FormatException();
        return cursor??0;
      },
      content:(s,data)=>Column(children:[
        Text('نتيجة $data'),
        if(data==0)OutlinedButton(onPressed:()=>s.reload(cursor:5),child:const Text('الصفحة التالية')),
      ]),
    )));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField),'أرز');
    await tester.tap(find.byTooltip('بحث'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الصفحة التالية'));
    await tester.pumpAndSettle();
    fail=true;
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();
    expect(find.text('نتيجة 5'),findsNothing);
    fail=false;
    await tester.tap(find.text('تحديث الحالة'));
    await tester.pumpAndSettle();
    expect(loads.last,('أرز',5));
    expect(find.text('نتيجة 5'),findsOneWidget);
    await tester.tap(find.text('الصفحة السابقة'));
    await tester.pumpAndSettle();
    expect(loads.last,('أرز',null));
  });
}
