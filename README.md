# متجري — تطبيق التاجر

مشروع Flutter مستقل لتطبيق التاجر المرتبط بمنصة Odoo. يتضمن المستودع هيكل التطبيق وقاعدة SQLite محلية بإصدار 3. ربط القاعدة أثناء تشغيل التطبيق واختبارها مع الخادم مرحلة لاحقة.

[تنزيل قاعدة SQLite الفارغة](https://raw.githubusercontent.com/adnanalhasani2020/feature-offline-first-sqlite/main/database/matjari_v3.sqlite3) · [مطابقة الحقول والترحيل والاختبارات](docs/sqlite-v2.md)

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
