import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/team_page.dart';
import 'package:matjari_merchant/chat/work_page.dart';

class _Api implements OdooDiscuss {
  @override
  Future<Map> projectWork(Map<String, dynamic> values) async => {
    'rows': [
      {'id': 1, 'title': 'مراجعة المخزون', 'project': 'مشروع تجهيز الفرع الجديد في السوق المركزي',
       'people': 'فريق المتجر', 'finish': false},
    ],
  };

  @override
  Future<List<Map>> team(Map<String, dynamic> values) async => [
    for (final state in ['pending', 'done'])
      {'id': state, 'state': state, 'deadline': '2030-12-01 12:00:00',
       'name': 'المتجر', 'task': state == 'done' ? 'الجرد' : 'التوصيل'},
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget app(Widget page) => MaterialApp(home: Directionality(
  textDirection: TextDirection.rtl, child: page));

void main() {
  testWidgets('Narrow employee view keeps read-only tasks visible', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(WorkPage(_Api(), 1, 'متجر', embedded: true)));
    await tester.pumpAndSettle();
    expect(find.text('مراجعة المخزون'), findsOneWidget);
    expect(find.text('تأكيد الإنجاز'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('History separates closed from pending invitations', (tester) async {
    await tester.pumpWidget(app(TeamPage(_Api(), null, null)));
    await tester.pumpAndSettle();
    expect(find.text('التوصيل'), findsOneWidget);
    await tester.tap(find.text('السجل'));
    await tester.pumpAndSettle();
    expect(find.text('الجرد'), findsOneWidget);
    expect(find.text('التوصيل'), findsNothing);
    expect(find.text('قبول'), findsNothing);
  });
}
