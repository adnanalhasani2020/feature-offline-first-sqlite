import 'package:flutter/material.dart';
import '../ui/screen_parts.dart';
import '../chat/catalog_admin_panel.dart';
import '../chat/mobile_tools.dart' show ToolPage, approve, ask;
import '../chat/odoo_discuss.dart' show OdooDiscuss, MobileTools, ChatFailure;
import '../chat/stock_admin_panel.dart';
import 'store_setup.dart';
import 'setup_records_page.dart';
import 'order_settings_page.dart';
import '../auth/identity_page.dart';

Widget storeSetupPage(OdooDiscuss api, int company) {
  final setup = api.storeSetup(company);
  return ToolPage(
    title: 'تجهيز المتجر',
    load: (_, cursor) => setup.profile(),
    content: (state, data) {
      final store = data as StoreProfile;
      final city = store.text('city');
      final place = [city, store.country].where((s) => s.isNotEmpty).join('، ');
      final theme = Theme.of(state.context);
      Widget tile(IconData icon, String title, String detail, Widget Function() page) =>
        Card(elevation: 0, child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          leading: CircleAvatar(backgroundColor: theme.colorScheme.primaryContainer,
            child: Icon(icon, color: theme.colorScheme.onPrimaryContainer)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(detail),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => state.open(page()),
        ));
      Widget heading(String label) => ScreenSection(label);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(colors: [Color(0xff103e42), Color(0xff09695d)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.storefront_outlined, color: Colors.white, size: 30),
            const SizedBox(height: 12),
            Text(store.text('name'), style: theme.textTheme.headlineSmall?.copyWith(
              color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text([if (place.isNotEmpty) place, 'العملة · ${store.currency}'].join('   •   '),
              style: const TextStyle(color: Colors.white)),
          ]),
        ),
        Card(margin:const EdgeInsets.only(top:8),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          const Text('حالة تجهيز المتجر',style:TextStyle(fontWeight:FontWeight.w800)),const SizedBox(height:8),
          Wrap(spacing:6,runSpacing:6,children:[
            ScreenPill(store.listed?'ظاهر في الدليل':'مخفي عن الدليل',icon:store.listed?Icons.visibility:Icons.visibility_off,color:store.listed?const Color(0xff117257):const Color(0xff986200)),
            ScreenPill(store.text('phone').isNotEmpty?'هاتف مضاف':'هاتف غير مضاف',icon:Icons.phone_outlined),
            ScreenPill(place.isNotEmpty?'الموقع محدد':'الموقع غير محدد',icon:Icons.location_on_outlined),
          ]),
          if(store.admin&&!store.listed)TextButton.icon(onPressed:()=>state.open(StoreEditor(setup:setup,store:store,directory:true)),icon:const Icon(Icons.storefront_outlined),label:const Text('إتاحة المتجر للعملاء')),
        ]))),
        heading('بيانات المنشأة'),
        tile(Icons.verified_user_outlined, 'حسابي وهويتي', 'توثيق رقم الجوال أو تغييره',
          () => IdentityPage.forApi(api)),
        tile(Icons.business_outlined, 'الاسم والعنوان والتواصل',
          store.text('phone').isEmpty ? 'لم يُسجّل هاتف للمنشأة' : store.text('phone'),
          () => StoreEditor(setup: setup, store: store)),
        if (store.admin)
          tile(Icons.manage_search, 'دليل المتاجر وطلبات الحسابات',
            '${store.activity} · ${store.listed ? "ظاهر في الدليل" : "مخفي عن الدليل"}',
            () => StoreEditor(setup: setup, store: store, directory: true))
        else
          const ScreenNotice('تعديل المنشأة وإعدادات الدليل متاح لمسؤول إعدادات أودو.'),
        heading('الأصناف والمخزون'),
        tile(Icons.category_outlined, 'مجموعات الأصناف', 'تصنيف الأصناف وربطها بالمجموعات',
          () => preparationPage(setup,store,SetupKind.categories)),
        tile(Icons.straighten_outlined, 'الوحدات والعبوات', 'الوحدات الأساسية ومعاملات التحويل',
          () => preparationPage(setup,store,SetupKind.units)),
        tile(Icons.warehouse_outlined, 'المستودعات', 'مراجعة المستودعات وإضافة مستودع',
          () => warehousePage(setup, store)),
        tile(Icons.sell_outlined, 'الأصناف والأسعار', 'إضافة صنف وتحديد وحدته وسعره',
          () => CatalogAdminPanel(service: api, company: company)),
        tile(Icons.inventory_2_outlined, 'المخزون والجرد', 'اختيار المستودع ثم مراجعة الكميات والاستلام',
          () => StockAdminPanel(service: api, company: company)),
        tile(Icons.local_shipping_outlined, 'الموردون', 'إضافة الموردين وبيانات التواصل',
          () => preparationPage(setup,store,SetupKind.suppliers)),
        if(store.admin)...[
          heading('البيع عن بُعد'),
          tile(Icons.shopping_cart_checkout, 'الطلبات والدفع والتوصيل', 'استقبال الطلبات وخيارات الدفع والاستلام',
            () => orderSettingsPage(setup,()=>CatalogAdminPanel(service:api,company:company))),
        ],
        heading('التجهيز المالي'),
        tile(Icons.account_balance_wallet_outlined, 'الصناديق والبنوك واليوميات',
          'إنشاء يوميات القبض والصرف ومراجعتها', () => journalPage(setup, store)),
        tile(Icons.currency_exchange, 'العملات وأسعار الصرف', 'مراجعة العملات وتنشيطها وتسجيل سعر بتاريخ',
          () => preparationPage(setup,store,SetupKind.currencies)),
        tile(Icons.calculate_outlined, 'الأرصدة الافتتاحية', 'مراجعة الأرصدة وإعداد مسودة القيد',
          () => preparationPage(setup,store,SetupKind.opening)),
        if(store.admin)...[
          heading('إدارة المنشأة'),
          tile(Icons.manage_accounts_outlined, 'الموظفون والصلاحيات', 'تفويض إدارة حسابات المتجر',
            () => preparationPage(setup,store,SetupKind.staff)),
        ],
        const Padding(padding: EdgeInsets.all(10),
          child: Text('تظهر البيانات المتاحة لحسابك في أودو. لكل عملية صلاحياتها.')),
      ]);
    },
  );
}

class StoreEditor extends StatefulWidget {
  final StoreSetup setup;
  final StoreProfile store;
  final bool directory;
  const StoreEditor({super.key, required this.setup, required this.store, this.directory = false});
  @override
  State<StoreEditor> createState() => _StoreEditorState();
}

class _StoreEditorState extends State<StoreEditor> {
  late final Values draft = Map.of(widget.store.values);
  bool busy = false, uncertain = false;
  String? error;

  Future<void> save() async {
    if (busy || uncertain) return;
    final store = widget.store;
    try {
      final patch = store.changes(draft);
      if (patch.isEmpty) {
        setState(() => error = 'لم تتغير البيانات.');
        return;
      }
      final visible = draft[requestsKey] == true;
      final location = draft[locationKey] == true;
      final summary = [
        if (!widget.directory) 'ستُعدّل بيانات الشركة نفسها في أودو وقد تظهر في مستنداتها.',
        if (visible) 'سيظهر اسم المنشأة ونشاطها في الدليل وستستقبل طلبات فتح الحساب.',
        if (visible && location) 'ستظهر المدينة والدولة في الدليل أيضًا.',
        if (!visible && widget.directory) 'سيبقى المتجر خارج الدليل ولن يستقبل طلبات جديدة منه.',
        if (patch[notifyKey] == true) 'سيُفعّل أودو إشعارات نشاط الحسابات.',
      ].join('\n');
      if (!await approve(context, 'حفظ إعدادات ${store.text("name")}؟', summary) || !mounted) return;
      setState(() {busy = true; error = null;});
      await widget.setup.save(store, draft);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('حُفظت البيانات في أودو.')));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        uncertain = busy;
        busy = false;
        error = e is ChatFailure ? e.message : 'تعذّر تأكيد الحفظ.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final enabled = store.admin && !busy && !uncertain;
    Widget field(String key, String label, IconData icon, [TextInputType? type]) =>
      Padding(padding: const EdgeInsets.only(bottom: 14), child: TextFormField(
        initialValue: store.text(key), readOnly: !enabled, keyboardType: type,
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        onChanged: (value) => draft[key] = value,
      ));
    Widget toggle(String key, String title, String subtitle) => SwitchListTile(
      contentPadding: EdgeInsets.zero, title: Text(title), subtitle: Text(subtitle),
      value: draft[key] == true,
      onChanged: !enabled ? null : (value) => setState(() => draft[key] = value),
    );
    return PopScope(canPop: !busy, child: Scaffold(
      appBar: AppBar(title: Text(widget.directory ? 'الدليل والطلبات' : 'بيانات المنشأة')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(18), children: [
        if (widget.directory && store.admin) ...[
          Text(store.text('name'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: draft[activityKey] == false ? '' : draft[activityKey] as String,
            isExpanded: true, decoration: const InputDecoration(labelText: 'النشاط التجاري'),
            items: [const DropdownMenuItem(value: '', child: Text('غير محدد')),
              for (final entry in activities.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value))],
            onChanged: !enabled ? null : (v) => setState(() => draft[activityKey] =
                v == null || v.isEmpty ? false : v),
          ),
          toggle(requestsKey, 'الظهور في دليل المتاجر',
            'يستطيع العملاء تقديم طلب فتح حساب. يحتاج الطلب إلى موافقتك.'),
          toggle(locationKey, 'إظهار المدينة والدولة',
            'يُطبّق عند ظهور المتجر في الدليل. لا يُعرض الشارع أو الهاتف فيه.'),
          toggle(notifyKey, 'إشعارات نشاط الحسابات', 'وفق تفضيلات الإشعارات في أودو.'),
          const Divider(),
          const Text('معاينة دليل العملاء', style: TextStyle(fontWeight: FontWeight.bold)),
          Card(child: ListTile(leading: const Icon(Icons.store_outlined),
            title: Text(draft[requestsKey] == true ? store.text('name') : 'المتجر مخفي'),
            subtitle: draft[requestsKey] != true ? null : Text([
              if (activities.containsKey(draft[activityKey])) activities[draft[activityKey]]!,
              if (draft[locationKey] == true) ...[store.text('city'), store.country],
            ].where((s) => s.isNotEmpty).join(' · ')))),
        ] else ...[
          field('name', 'اسم المنشأة', Icons.store_outlined),
          field('phone', 'هاتف المنشأة', Icons.phone_outlined, TextInputType.phone),
          field('email', 'البريد الإلكتروني', Icons.email_outlined, TextInputType.emailAddress),
          field('city', 'المدينة', Icons.location_city_outlined),
          field('street', 'الشارع', Icons.place_outlined),
          Text('الدولة · ${store.country.isEmpty ? "غير محددة" : store.country}'),
          Text('العملة · ${store.currency}'),
          const Text('تُراجع الدولة والعملة من إعدادات أودو المحاسبية.'),
        ],
        const SizedBox(height: 18),
        if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (uncertain) ...[
          const Text('راجع البيانات من أودو قبل تكرار المحاولة.'),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('العودة وتحديث البيانات')),
        ] else if (store.admin)
          FilledButton.icon(onPressed: busy ? null : save, icon: const Icon(Icons.save_outlined),
            label: Text(busy ? 'جارٍ التحقق…' : 'حفظ في أودو')),
      ])),
    ));
  }
}

Widget warehousePage(StoreSetup setup, StoreProfile store) => ToolPage(
  title: 'المستودعات',
  load: (_, cursor) => setup.warehouses(cursor ?? 0),
  content: (state, data) {
    final rows = data.items as List<WarehouseInfo>;
    Future<void> addWarehouse() async {
      final result = await showDialog<({String name, String code})>(
        context: state.context, builder: (_) => const _WarehouseDialog());
      if (result == null || !state.mounted) return;
      await state.run('إضافة مستودع إلى ${store.text("name")}؟',
        '${result.name} · ${result.code}\nسينشئ أودو مواقع التخزين ومسارات الاستلام والتسليم. قد يُفعّل تعدد المواقع. لا تُضاف كميات.',
        () async {
          await setup.createWarehouse(result.name, result.code);
          return 'أُضيف المستودع ${result.name} في أودو.';
        });
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(store.text('name'), style: Theme.of(state.context).textTheme.titleMedium),
      if (rows.isEmpty) const Text('لا توجد مستودعات نشطة متاحة في هذه الصفحة.'),
      for (final row in rows)
        Card(child: ListTile(leading: const Icon(Icons.warehouse_outlined),
          title: Text(row.name), subtitle: Text('الرمز · ${row.code}'),
          trailing:data.manager==true?IconButton(tooltip:'تعديل اسم المستودع',icon:const Icon(Icons.edit_outlined),
            onPressed:()async{
              final name=await ask(state.context,'تعديل اسم المستودع',hint:row.name);
              if(name==null||!state.mounted)return;
              await state.run('تعديل اسم المستودع؟','${row.name} ← $name. قد يحدّث أودو أسماء المواقع والمسارات.',()async{
                await setup.renameWarehouse(row,name);return 'تم تحديث اسم المستودع.';
              });
            }):null)),
      if (data.next != null)
        OutlinedButton(onPressed: () => state.reload(cursor: data.next as int),
          child: const Text('الصفحة التالية')),
      if (data.manager == true)
        FilledButton.icon(onPressed: addWarehouse, icon: const Icon(Icons.add),
          label: const Text('إضافة مستودع'))
      else const Text('إضافة المستودعات متاحة لمدير المخزون.'),
    ]);
  },
);

class _WarehouseDialog extends StatefulWidget {
  const _WarehouseDialog();
  @override
  State<_WarehouseDialog> createState() => _WarehouseDialogState();
}

class _WarehouseDialogState extends State<_WarehouseDialog> {
  final form = GlobalKey<FormState>();
  String name = '', code = '';
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true, title: const Text('مستودع جديد'),
    content: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextFormField(maxLength: 100, autofocus: true,
        decoration: const InputDecoration(labelText: 'اسم المستودع'),
        validator: (v) => (v ?? '').trim().isEmpty ? 'أدخل اسم المستودع' : null,
        onChanged: (v) => name = v.trim()),
      TextFormField(maxLength: 5, textDirection: TextDirection.ltr,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: 'الرمز المختصر', hintText: 'WH2',
          helperText: 'حتى ٥ أحرف إنجليزية أو أرقام أو - أو _'),
        validator: (v) => validWarehouseCode(v ?? '') ? null : 'راجع الرمز المختصر',
        onChanged: (v) => code = v.trim().toUpperCase()),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: () {
        if (form.currentState!.validate()) Navigator.pop(context, (name: name, code: code));
      }, child: const Text('مراجعة')),
    ],
  );
}

Widget journalPage(StoreSetup setup, StoreProfile store) =>
    preparationPage(setup,store,SetupKind.journals);
