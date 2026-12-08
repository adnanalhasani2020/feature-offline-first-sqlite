# متجري — تطبيق التاجر

مشروع Flutter مستقل لتطبيق التاجر المرتبط بمنصة Odoo. يتضمن المستودع هيكل التطبيق وقاعدة SQLite محلية بمخطط إصدار 30 (قيد الاختبار)، وقالب تاريخي بإصدار 7. ربط القاعدة أثناء تشغيل التطبيق واختبارها مع الخادم مرحلة لاحقة.

[تنزيل القالب التاريخي V7](https://raw.githubusercontent.com/adnanalhasani2020/feature-offline-first-sqlite/main/database/matjari_v7.sqlite3) · [مطابقة الحقول والترحيل والاختبارات](docs/sqlite-v2.md)

## المراحل
1. تأسيس التطبيق والتنقل والبنية الطبقية.
2. تصميم SQLite بعد التحقق من نماذج Odoo الفعلية.
3. تشغيل المنصة واختبار إجراءات العمل في الويب.
4. تطوير واجهات الجوال وفق نتائج الاختبار.

لا توجد بيانات تجريبية محاسبية أو اتصال فعلي بالخادم في هذه المرحلة.

## التشغيل
بعد تثبيت Flutter، نفذ `flutter create --platforms=android --org com.matjari .` لتوليد ملفات Android إذا لم تكن موجودة، ثم `flutter pub get` و`flutter run`.

## ترقية المخزون إلى الإصدار 3

طبّق `assets/database/migrate_v2_to_v3.sql` مرة واحدة بعد الوصول إلى الإصدار 2. يحتوي القالب الجديد على 43 جدولًا. فعّل المفاتيح الخارجية في كل اتصال وتراجع عن المعاملة عند حدوث خطأ. ملف القالب للتهيئة الجديدة فقط.

تربط `stock_picking.return_id` مستند المرتجع بالمستند الأصلي، وتربط `stock_move.origin_returned_move_id` حركة الصنف بالحركة الأصلية. يشير `backorder_id` إلى المستند السابق عند تقسيم التنفيذ. لتتبع الدفعات والكميات الفعلية اقرأ `stock_move_line` مع وحدة السطر وموقعي المصدر والوجهة. اعتمدت جداول أنواع العمليات والعبوات والمستندات والحركات وبنودها وعلاقة تسلسل الحركات على [نماذج المخزون](https://github.com/adnanalhasani2020/odoo/tree/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/stock/models). حقلا ربط الحركة ببند البيع وبند الشراء مشروطان بتثبيت [امتداد البيع](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/sale_stock/models/stock.py) و[امتداد الشراء](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/purchase_stock/models/stock_move.py) على التوالي.

## ترقية المدفوعات إلى الإصدار 4

طبّق `assets/database/migrate_v3_to_v4.sql` على الإصدار 3. يضم القالب 49 جدولًا. خزّن سند القبض أو الصرف وطريقة الدفع ويوميتها كما يعيدها Odoo. يمكن ربط السند بفاتورة قبل توفر قيده أو تسويته. تأتي مبالغ التخصيص من طرفَي التسوية الجزئية على بنود القيود، مع الاحتفاظ بمبلغ عملة الشركة ومبلغ كل طرف بعملته. حدّث حالة التسوية والأرصدة من الخادم في المعاملة نفسها. بعد الترقية أعد قراءة حقول الفواتير وبنودها المضافة حتى للسجلات القديمة التي لم يتغير تاريخ تعديلها.

[سندات الدفع](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/account/models/account_payment.py) · [طرق الدفع](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/account/models/account_payment_method.py) · [التسوية الجزئية](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/account/models/account_partial_reconcile.py) · [التسوية الكاملة](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/account/models/account_full_reconcile.py)

## ترقية أسعار الموردين وضرائب الأصناف إلى الإصدار 5

طبّق `assets/database/migrate_v4_to_v5.sql` بعد الإصدار 4. يضم القالب 52 جدولًا. لكل عرض مورد سجل مستقل يحمل وحدة الشراء والعملة والحد الأدنى للكمية وفترة السريان والخصم ومدة التوريد. يشير العرض إلى قالب الصنف، ويمكن تخصيصه لمتغير بعينه أو مؤسسة بعينها. يحفظ `price` سعر وحدة المورد، بينما يحفظ `price_discounted` القيمة التي حسبها Odoo بعد تحويل السعر إلى وحدة الصنف وتطبيق الخصم. عند مقارنة العروض راعِ وحدة الكمية والعملة والتاريخ والمؤسسة. [تعريف أسعار الموردين](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/product/models/product_supplierinfo.py)

لكل قالب صنف قائمتان مستقلتان لضرائب البيع والشراء الافتراضية، ويمكن أن تكون إحداهما فارغة. عند المزامنة استبدل روابط كل قائمة بالقيم الكاملة المسموح بها في نطاق المؤسسة، واحفظ الضرائب الفعلية لبند الفاتورة كما يعيدها الخادم. تعيد الترقية ضبط مؤشر قوالب الأصناف لجلب الروابط القديمة. [تعريف ضرائب الأصناف](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/account/models/product.py)

## الجرد وتتبع الأصناف في الإصدار 6

تضاف حقول الجرد إلى رصيد الصنف في الموقع والدفعة عبر `assets/database/migrate_v5_to_v6.sql`. عند مزامنة الرصيد، احفظ الكمية المعدودة وعلامة إدخال العد والفرق والموعد المقرر وتاريخ آخر عد وعلامة تغيّر الرصيد منذ العد ومعرّف المستخدم المكلّف كما يعيدها Odoo. إذا كانت علامة العد 1 والكمية صفرًا فهذا عد فعلي. تعني العلامة 0 أن العد غير معيّن، وتعني NULL في السجلات المرقّاة أن بيانات الجرد لم تصل بعد. تُرسل تسوية المخزون إلى الخادم عند تنفيذ الربط؛ حقول SQLite هنا لحفظ اللقطة فقط. [نموذج الجرد](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/stock/models/stock_quant.py)

بعد قراءة الصنف من الخادم، يُحفظ التتبع بالدفعة بالقيمة lot، وبالرقم التسلسلي بالقيمة serial. القيمة الفارغة من Odoo تعني التتبع بالكمية للصنف القابل للتخزين. قبل إعادة جلب الأصناف المرقّاة، اعتبر طريقة التتبع غير معروفة. تعيد الترقية ضبط مؤشري الأصناف والأرصدة لهذا الغرض. [تعريف التتبع](https://github.com/adnanalhasani2020/odoo/blob/b08abc76c8ba3bb31fa4490fd70220c455a9a92b/addons/stock/models/product.py)

## ترقية v7

تضيف الترقية خصائص المتغيرات، وأسعار الصرف المؤرخة، والجهة التجارية وبلد وعنوان الفرع، والأوضاع الضريبية وتوزيع الضرائب، وأسباب الهالك. اقرأ أسعار الصرف والحقول المعتمدة على المؤسسة في سياق المؤسسة النشطة. يجلب التطبيق القيم والتوزيعات الضريبية من الخادم. [كشف المطابقة](docs/sqlite-v7-coverage.md)

شغّل ملف الترقية على اتصال بقاعدة v6 مع التراجع عن المعاملة عند الخطأ. إذا ظهر خطأ missing_quant_reference، تبقى القاعدة بإصدار 6. اجلب سجلات العبوات والملاك المشار إليها من الخادم بصلاحيات المستخدم وأعد الترقية. لا تستبدل معرّفاتها بقيم فارغة. يعرض الاستعلام التالي المراجع الناقصة.

```sql
SELECT q.id, q.package_id, q.owner_id
FROM stock_quant q
LEFT JOIN stock_package p ON p.id = q.package_id
LEFT JOIN res_partner o ON o.id = q.owner_id
WHERE (q.package_id IS NOT NULL AND p.id IS NULL)
   OR (q.owner_id IS NOT NULL AND o.id IS NULL);
```

## التحقق من الإصدارات الحديثة

نجحت اختبارات V16 وعددها 19، وأنتجت [قالب V16 المختبر](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48155752484/artifacts/16211894607). راجع [مطابقة V17](docs/sqlite-v17-migration.md) و[نتائج الاختبارات الحديثة](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions). لا تستخدم القالب الأحدث قبل نجاح الاختبارات.

نجح تشغيل اختبارات V17: [النتائج](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48156883477). يضيف V18 [المحاسبة التحليلية](docs/sqlite-v18-migration.md).

نجح [اختبار V18](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48157707500). يضيف V19 [المصروفات](docs/sqlite-v19-migration.md).

نجح [اختبار V19](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48159354945). يضيف V20 [استراتيجيات الصرف والتخزين](docs/sqlite-v20-migration.md).

نجح [اختبار V20](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48159816693). يضيف V21 [إعدادات نقاط البيع](docs/sqlite-v21-migration.md).

نجح [اختبار V21](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48160485735). يضيف V22 [الأصناف المركبة وتجهيز الطلبات](docs/sqlite-v22-migration.md).

نجح [اختبار V22](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48161046877). يضيف V23 [التجارة الإلكترونية والتوصيل](docs/sqlite-v23-migration.md).

نجح [اختبار V23](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48161776226). يضيف V24 [المدفوعات الإلكترونية](docs/sqlite-v24-migration.md).

نجح [اختبار V24](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48162549321). يضيف V25 [المحادثات والأنشطة](docs/sqlite-v25-migration.md).

نجح [اختبار V25](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48163456208). يضيف V26 [إدارة علاقات العملاء والتسويق](docs/sqlite-v26-migration.md).

نجح [اختبار V26](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48164386291). يضيف V27 [المشاريع والخدمات وساعات العمل](docs/sqlite-v27-migration.md).

نجح [اختبار V27](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48165115587). يضيف V28 [استكمال الباركود والأصناف والأرصدة](docs/sqlite-v28-migration.md). الأولوية للبقالات وتجار الجملة والتجزئة؛ لا توسع في الأنظمة الإدارية غير الضرورية، مع حفظ العمل السابق.

نجح [اختبار V28](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48165994663). يضيف V29 [الديون والأقساط والأرصدة](docs/sqlite-v29-migration.md).

نجح [اختبار V29](https://github.com/adnanalhasani2020/feature-offline-first-sqlite/actions/runs/48166427828). يضيف V30 [الأسعار وهوامش الربح](docs/sqlite-v30-migration.md).
