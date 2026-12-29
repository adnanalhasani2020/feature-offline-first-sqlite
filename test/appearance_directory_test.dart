import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/merchant_operations_page.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';
import 'package:matjari_merchant/chat/mobile_invoice.dart';
import 'package:matjari_merchant/main.dart';
import 'package:matjari_merchant/ui/appearance.dart';

class _Manager extends OdooDiscuss {
  _Manager() : super('http://127.0.0.1:8070') {
    workspace = (id: 7, name: 'متجر', manager: true, invoice: true);
  }

  @override
  Future<Map> saleList({bool customers = false, String query = '', int after = 0}) async =>
      {'company': 7, 'currency': 'YER', 'more': false, 'rows': customers
          ? [{'id': 5, 'name': 'عميل الاختبار'}]
          : [{'id': 1, 'name': 'طحين', 'stock': 6, 'category': 'مواد غذائية',
              'units': [{'id': 2, 'name': 'كيس', 'factor': 1, 'price': 100}]}]};

  bool purchasing = true;
  int calls = 0;

  @override
  Future<dynamic> mobile(MobileAction action, [Map<String, dynamic> params = const {}]) async {
    calls++;
    expect(action, MobileAction.operationsCapabilities);
    expect(params['company'], 7);
    return {'company_id': 7, 'purchase': purchasing, 'bills': false, 'suppliers': false,
      'ledger': false, 'cash': false, 'sales': false};
  }
}

Widget _app(Widget home) => AppearanceHost(builder: (mode) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: matjariTheme(Brightness.light),
  darkTheme: matjariTheme(Brightness.dark),
  themeMode: mode,
  home: home,
));

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('Theme follows the device, persists and keeps form and route state', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final platform = t.binding.platformDispatcher;
    platform.platformBrightnessTestValue = Brightness.dark;
    addTearDown(platform.clearPlatformBrightnessTestValue);

    final home = Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
        const Scaffold(body: _SettingsForm()))),
      child: const Text('فتح الحساب'))));
    Future<void> open() async {
      await t.pumpWidget(_app(home));
      await t.pumpAndSettle();
      await t.tap(find.text('فتح الحساب'));
      await t.pumpAndSettle();
    }
    Brightness theme() => Theme.of(t.element(find.byType(TextField))).brightness;
    Future<void> pick(String label) async {
      await t.tap(find.text('مظهر التطبيق'));
      await t.pumpAndSettle();
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await open();
    expect(theme(), Brightness.dark);
    await t.enterText(find.byType(TextField), 'اسم المتجر');
    await pick('فاتح');
    expect(theme(), Brightness.light);
    expect(find.text('اسم المتجر'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await open();
    expect(theme(), Brightness.light);
    expect(find.text('فاتح'), findsOneWidget);
    await pick('داكن');
    platform.platformBrightnessTestValue = Brightness.light;
    await t.pumpAndSettle();
    expect(theme(), Brightness.dark);
    await pick('حسب الجهاز');
    expect(theme(), Brightness.light);
    expect(t.takeException(), isNull);
  });

  testWidgets('Night invoice and customer picker use dark surfaces', (t) async {
    t.view.physicalSize = const Size(1080, 2280);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = _Manager();
    addTearDown(api.close);
    await t.pumpWidget(MaterialApp(theme: matjariTheme(Brightness.dark),
      home: Directionality(textDirection: TextDirection.rtl, child: MobileInvoice(api))));
    await t.pumpAndSettle();
    expect(Theme.of(t.element(find.text('طحين'))).brightness, Brightness.dark);
    expect(t.widget<Scaffold>(find.byType(Scaffold)).backgroundColor!.computeLuminance(),
      lessThan(.2));
    await t.tap(find.text('اسم العميل'));
    await t.pumpAndSettle();
    final client = find.text('عميل الاختبار');
    expect(Theme.of(t.element(client)).brightness, Brightness.dark);
    await t.tap(client);
    await t.pumpAndSettle();
    expect(find.text('عميل الاختبار'), findsOneWidget);
    await t.longPress(find.text('طحين'));
    await t.pumpAndSettle();
    expect(find.text('كيس'), findsOneWidget);
    expect(t.widget<AlertDialog>(find.byType(AlertDialog)).backgroundColor!.computeLuminance(),
      lessThan(.2));
    expect(t.takeException(), isNull);
  });

  testWidgets('Merchant search stays local and respects capability changes in RTL', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = _Manager();
    addTearDown(api.close);
    await t.pumpWidget(_app(MediaQuery(data: const MediaQueryData(
        textScaler: TextScaler.linear(1.35), size: Size(320, 568)),
      child: merchantOperations(api, 7))));
    await t.pumpAndSettle();
    expect(find.text('أوامر الشراء'), findsOneWidget);
    expect(find.text('فواتير الموردين'), findsNothing);
    expect(find.text('تقرير المبيعات'), findsNothing);
    expect(find.text('التقارير'), findsNothing);
    await t.enterText(find.byType(TextField), 'اَوَامر   الشراء');
    await t.pumpAndSettle();
    expect(find.text('أوامر الشراء'), findsOneWidget);
    expect(find.text('حدود المخزون'), findsNothing);
    await t.enterText(find.byType(TextField), 'الإيرادات');
    await t.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'الإيرادات'), findsNothing);
    await t.tap(find.text('عرض كل الأدوات'));
    await t.pumpAndSettle();
    final chip = find.widgetWithText(ChoiceChip, 'الأصناف والعروض');
    await t.ensureVisible(chip);
    await t.pumpAndSettle();
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(find.text('أوامر الشراء'), findsNothing);
    expect(find.text('حدود المخزون'), findsOneWidget);
    expect(api.calls, 1);
    api.purchasing = false;
    await t.tap(find.byTooltip('تحديث'));
    await t.pumpAndSettle();
    expect(api.calls, 2);
    expect(find.text('أوامر الشراء'), findsNothing);
    expect(find.textContaining('تحتاج خدمات الموردين'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

class _SettingsForm extends StatelessWidget {
  const _SettingsForm();

  @override
  Widget build(BuildContext context) => ListView(children: const [
    AppearanceSetting(), TextField(),
  ]);
}
