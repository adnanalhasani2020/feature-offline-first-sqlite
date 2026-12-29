import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/assistant_chat.dart';
import 'package:matjari_merchant/chat/assistant_intents.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/remote_catalog_panel.dart';
import 'discuss_test.dart' show FakeShoppingAssistant;

class _Cart extends FakeShoppingAssistant implements RemoteOrderService {
  final searches=<String>[];
  @override Future<RemoteCatalogPage> remoteCatalog(int account,String query,{int after=0})async{
    searches.add(query);
    return const RemoteCatalogPage([AssistantProduct(8,'سكر','كيلو','available')],null);
  }
  @override Future<RemoteOrderOptions> remoteOrderOptions(int account)=>throw StateError('unexpected review');
  @override Future<String> submitRemoteOrder(int account,String key,Map<int,num> quantities,
    {String fulfillment='pickup',String paymentMethod='credit'})=>throw StateError('unexpected write');
}

class _External extends OdooDiscuss {
  _External():super('http://127.0.0.1:8070');
  final sent=<String>[];
  @override Future<Object?> composeAssistant(String text, List<String> contextLines) async =>
    {'text':'مساعدة محلية', 'fields':[], 'actions':[]};
  @override Future<Object?> gemini(String text, {bool shopping = false}) async {
    sent.add(text);
    return {'text':'هل تريد فتح إدارة الأسرة؟', 'fields':[], 'actions':['family']};
  }
}

void main(){
  test('Arabic shopping list is a suggestion and preserves catalog search text',(){
    final items=shoppingHints('أشتي اثنين كيلو سكر وثلاث حبات حليب');
    expect(items.map((e)=>e.name),['سكر','حليب']);
    expect(items.map((e)=>e.quantity),[2,3]);
    expect(items.first.matchesUnit('كجم'),isTrue);
    expect(items.first.matchesUnit('حبة'),isFalse);
    expect(shoppingHints('أريد ٢ كيلو أرز، ٣ علب تونة').first.name,'أرز');
    expect(shoppingHints('أريد ٠ كيلو سكر'),isEmpty);
    expect(shoppingHints('اشتي 1.5 كيلو سكر'),isEmpty);
    expect(shoppingHints('احذف ٢ كيلو سكر'),isEmpty);
    expect(balanceMerchant('كم علي عند بقالة النور؟'),'بقالة النور');
  });
  test('a model can suggest only supported registered tools',(){
    final service=_Cart();
    expect(assistantSuggestion('shopping',service),MerchantAssistantTool.shopping);
    expect(assistantSuggestion('profitSummary',service),isNull);
    expect(assistantSuggestion('submitRemoteOrder',service),isNull);
    expect(assistantSuggestion('/web/dataset/call_kw',service),isNull);
  });
  testWidgets('typed shopping list is editable and needs a merchant before looking up stock',(tester)async{
    final api=_Cart();
    await tester.pumpWidget(MaterialApp(home:AssistantChatPage(service:api)));
    await tester.enterText(find.byType(TextField), 'أشتي كيلو سكر');
    await tester.enterText(find.byType(TextField), 'أشتي ٢ كيلو سكر وثلاث حبات حليب');
    expect(api.searches,isEmpty);
    await tester.tap(find.byTooltip('إرسال السؤال'));await tester.pumpAndSettle();
    expect(find.text('2 كيلو سكر'),findsOneWidget);
    expect(find.text('3 حبات حليب'),findsOneWidget);
    expect(api.searches,isEmpty);expect(api.question,isNull);
  });
  testWidgets('selecting a hint searches, but only a user tap puts quantity in the cart',(tester)async{
    final api=_Cart();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:RemoteCatalogPanel(service:api,account:12,
      autoLoad:true,hints:shoppingHints('أشتي ٢ كيلو سكر وثلاث حبات حليب'),close:(){}))));
    await tester.pumpAndSettle();
    expect(api.searches,['سكر']);
    expect(find.text('الأصناف المختارة'),findsNothing);
    await tester.tap(find.text('إضافة 2 كيلو من سكر'));await tester.pumpAndSettle();
    expect(find.text('2 كيلو'),findsOneWidget);
    await tester.tap(find.text('3 حبات حليب'));await tester.pumpAndSettle();
    expect(api.searches,['سكر','حليب']);
    expect(find.text('إضافة 3 كيلو من سكر'),findsNothing);
    expect(find.text('2 كيلو'),findsOneWidget);
  });

  testWidgets('narrow Arabic chat prompts before external use and waits for a tool tap',(tester)async{
    tester.view.physicalSize=const Size(320,640);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api=_External();
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:AssistantChatPage(service:api))));
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
    await tester.enterText(find.byType(TextField),'ساعدني في إدارة شؤون البيت');
    await tester.tap(find.byTooltip('إرسال السؤال'));await tester.pumpAndSettle();
    expect(api.sent,isEmpty);
    await tester.tap(find.text('Gemini'));await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));await tester.pumpAndSettle();
    expect(api.sent,isEmpty);
    await tester.enterText(find.byType(TextField),'رسالة محلية بعد الإلغاء');
    await tester.tap(find.byTooltip('إرسال السؤال'));await tester.pumpAndSettle();
    expect(api.sent,isEmpty);
    await tester.tap(find.text('Gemini'));await tester.pumpAndSettle();
    await tester.tap(find.text('تفعيل'));await tester.pumpAndSettle();
    expect(api.sent,isEmpty);
    await tester.enterText(find.byType(TextField),'ساعدني في إدارة شؤون البيت');
    await tester.tap(find.byTooltip('إرسال السؤال'));await tester.pumpAndSettle();
    expect(api.sent,['ساعدني في إدارة شؤون البيت']);
    await tester.tap(find.text('Gemini ✓'));await tester.pumpAndSettle();
    expect(find.text('فتح أسرتي'),findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, 'أسرتي'));await tester.pumpAndSettle();
    expect(find.text('فتح أسرتي'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
