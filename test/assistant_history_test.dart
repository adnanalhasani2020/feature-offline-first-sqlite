import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/assistant_chat.dart';
import 'package:matjari_merchant/chat/assistant_history.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

class _Api extends OdooDiscuss {
  _Api():super('http://127.0.0.1:8070');
  bool signedIn=true;
  String? raw;
  int requests=0;
  @override AssistantHistory? get assistantHistory=>!signedIn?null:
    AssistantHistory('test',()=>signedIn,()async=>raw,(value)async{raw=value;});
  @override Future<AssistantReply> askAssistant(String question)async{
    requests++;
    return const AssistantReply('balance','بيانات خاصة',balance:978654,accountId:12876,
      merchant:'متجر خاص',date:'2026-12-21',currency:'YER');
  }
}

void main(){
  const entry=SavedChat(123,'أغراض',[ (question:true,text:'أريد سكر') ]);
  test('isolates histories and rejects stale sessions and invalid snapshots',()async{
    final scopes={
      AssistantHistory.scope('https://a','db',1,3),AssistantHistory.scope('https://b','db',1,3),
      AssistantHistory.scope('https://a','db2',1,3),AssistantHistory.scope('https://a','db',2,3),
      AssistantHistory.scope('https://a','db',1,4),
    };
    expect(scopes.length,5);
    final api=_Api();
    final store=api.assistantHistory!;
    await store.change((items)=>items.add(entry));
    expect((await store.load()).single.matches('اريد'),true);
    final raw=api.raw;
    api.signedIn=false;
    await expectLater(store.change((items)=>items.clear()),throwsStateError);
    await expectLater(store.load(),throwsStateError);
    expect(api.raw,raw);
    api.signedIn=true;
    api.raw='[{}]';
    await expectLater(store.change((items)=>items.add(entry)),throwsFormatException);
    expect(api.raw,'[{}]');
  });

  test('concurrent saves keep both versions and do not evict on overflow',()async{
    final store=_Api().assistantHistory!;
    await Future.wait([store.change((items)=>items.add(entry)),
      store.change((items)=>items.add(const SavedChat(124,'آخر',[(question:true,text:'طلب')])) )]);
    expect((await store.load()).length,2);
    await expectLater(store.change((items)=>items.addAll(List.filled(20,entry))),throwsA(isA<HistoryFull>()));
    expect((await store.load()).length,2);
  });

  testWidgets('explicit save redacts balances, searches, pins, restores without calls and deletes',(tester)async{
    final api=_Api();
    await tester.pumpWidget(MaterialApp(home:AssistantChatPage(service:api)));
    Future<void> tap(Finder hit)async{
      await tester.ensureVisible(hit);
      await tester.tap(hit);
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byType(TextField),'كم علي عند البقالة؟');
    await tap(find.byTooltip('إرسال السؤال'));
    expect(api.raw,isNull);
    await tap(find.byTooltip('المحادثات المحفوظة'));
    await tap(find.text('حفظ المحادثة الحالية'));
    await tester.enterText(find.byType(TextField),'مراجعة');
    await tap(find.text('حفظ على الجهاز'));
    expect(api.raw,contains('البقالة'));
    for(final secret in ['978654','12876','متجر خاص','بيانات خاصة']){
      expect(api.raw, isNot(contains(secret)));
    }
    await tester.enterText(find.byType(TextField),'غائب');
    await tester.pumpAndSettle();
    expect(find.text('لا توجد نتائج مطابقة.'),findsOneWidget);
    await tester.enterText(find.byType(TextField),'البقّالة');
    await tester.pumpAndSettle();
    await tap(find.byTooltip('تثبيت المحادثة'));
    expect((await api.assistantHistory!.load()).single.pinned,true);
    await tap(find.text('مراجعة'));
    await tap(find.text('متابعة المحادثة'));
    await tap(find.text('استبدال ومتابعة'));
    expect(api.requests,1);
    expect(find.textContaining('تم عرض الرصيد.'),findsOneWidget);
    await tap(find.byTooltip('مسح المحادثة'));
    await tap(find.byTooltip('المحادثات المحفوظة'));
    await tap(find.text('مراجعة'));
    await tap(find.byTooltip('حذف النسخة'));
    await tap(find.text('تأكيد الحذف'));
    expect(api.raw,isNull);
  });
}
