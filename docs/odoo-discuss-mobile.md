# محادثات متجري — Odoo 20

هذا الفرع يربط Flutter مباشرة بجلسة أودو. لا ينشئ قاعدة رسائل SQLite ولا يعتمد على مفاتيح API أو حساب إداري. ملفات SQLite التاريخية لم تُغيّر.

## المتوفر
- دخول باسم المستخدم/رقم الجوال (إذا فعّلت إضافة الهوية وربطت الاسم)، قاعدة البيانات وعنوان HTTPS.
- صندوق محادثات العضو، قراءة عداد غير المقروء، تصفية الفردية والمجموعات والقنوات، بحث في النتائج المحملة وترقيم الصفحات.
- إنشاء محادثة فردية أصلية وإعادة فتحها، وإنشاء مجموعة باسم وأعضاء محددين (حتى 20 زميلاً). البحث محصور في المستخدمين الداخليين النشطين ذوي المؤسسة الأساسية نفسها، مع إعادة التحقق قبل الإنشاء. هذه مرحلة محدودة وليست سياسة عزل تجار على الخادم.
- تاريخ الرسائل النصية وتحديد القراءة وإرسال نص عادي. الردود الأصلية عبر parent_id، وتعديل/إزالة محتوى رسائل النص الخاصة بالمستخدم فقط (دون مرفقات) مع تأكيد الحذف. تعرض مكتبة المرفقات الاسم والنوع والحجم عبر أودو؛ وتدعم اختيار ملف واحد وإرساله مع تعليق أو رد، وحفظ المرفقات الثنائية عبر نافذة النظام. الحد الأولي 8 MiB للملف؛ تتوفر معاينة الصور النقطية والتكبير وتشغيل الملفات الصوتية المدعومة من مكتبة المرفقات. يمكن تسجيل رسالة صوتية AAC/M4A أحادية القناة حتى دقيقتين ومراجعتها وإرسالها بعد تأكيد منفصل. الصوت يرسل كمرفق قياسي، لا كنوع voice مخصص في Discuss بعد.
- اتصال WebSocket أصلي بـ Odoo Bus في الواجهة الأمامية، مع إعادة اتصال متدرجة، وإعادة تحميل مرخصة عند إشعارات تغيّر الرسائل. يبقى التحديث الدوري 20 ثانية للمحادثة الحديثة و30 ثانية للصندوق احتياطياً؛ عند عرض صفحات قديمة لا تُستبدل تلقائياً. مؤشر الكتابة يرسل أحداثاً محدودة التكرار ويختفي تلقائياً. لا إشعارات دفع في الخلفية.
- لا حفظ دائم للجلسة أو الرسائل؛ لا إعادة تلقائية لإرسال طلب غير مؤكد.

- تفاعلات بستة رموز مع عداد ومؤشر تفاعل المستخدم، وجلب المجموعات من Discuss Store دون قراءة reaction_ids الخاصة بالمدير. مفضلة المحادثات شخصية، وتثبيت الرسائل مشترك مع أعضاء القناة بعد تأكيد المستخدم. تعرض شاشة المثبتات أول 50 رسالة مرتبة حسب وقت التثبيت.

- شاشة معلومات المحادثة وأعضائها، وحالة الحضور بحسب آخر تحديث أتاحه الخادم (غير متاح عند غياب القيمة)، وإدارة المجموعة للمشرف/المالك، وترقية العضو إلى مشرف أو إلغاء إشرافه للمالك فقط. الإضافة للزملاء الداخليين في المؤسسة نفسها؛ لا إدارة للضيوف أو نقل ملكية.

## عقود أودو التي راجعناها
في فرع 20.0: addons/web/controllers/session.py و dataset.py، addons/mail/controllers/thread.py و discuss/channel.py، ونماذج discuss.channel و discuss.channel.member و mail.message.
- POST /web/session/authenticate و /web/session/destroy
- POST /web/dataset/call_kw : search_read على العضويات والقنوات والرسائل.
- POST /mail/store : fetch_params = [[handler, params, 1]]، واستخراج channel من DataResponse المطابق. handler = /discuss/get_or_create_chat (partners_to) أو /discuss/create_group (users_to, name). لا يُعاد طلب إنشاء مجموعة تلقائياً إذا غاب التأكيد.
- POST /mail/message/post : thread_model=discuss.channel, thread_id, post_data، و parent_id للرد بعد التحقق من أن الرسالة في القناة نفسها.
- POST /mail/message/update_content : message_id, update_data.body؛ حذف النص يرسل نصاً فارغاً دون حذف سجل الرسالة أو المساس بمرفقاتها.
- POST /discuss/channel/attachments : channel_id, limit, before. نعرض بيانات الوصف فقط ولا نحتفظ برموز الوصول الدائم.
- GET /odoo للحصول على CSRF من قالب أودو الأصلي، ثم POST /mail/attachment/upload بصيغة multipart وis_pending=true. يتحقق العميل من attachment_id وownership_token المطابقين، ثم يرسل attachment_ids وattachment_tokens عبر /mail/message/post. لا تخزين دائم للرمز، ولا حذف تلقائي لمرفق قد يكون نُشر عند غياب التأكيد. قد يبقى مرفق pending يتطلب تنظيف أودو.
- GET /web/content/<id>?download=true بعد التحقق من العضوية وقراءة بيانات ir.attachment المقيدة بالقناة وtype=binary. لا استخدام لرابط عام أو تجاوز ACL. يتحقق من الحد والحجم قبل الحفظ. التنزيل ينتظر اختيار المستخدم لمسار الحفظ؛ لا فتح تلقائي للملف.
- POST /discuss/channel/mark_as_read : channel_id, last_message_id.
- POST /mail/store مع handler /discuss/channel/messages لإحضار تجميع reactions (content,count,partners,message). نعتمد على العضوية ونتحقق من تطابق معرف الرسالة. POST /mail/message/reaction لإضافة/إزالة تفاعل المستخدم نفسه.
- POST /mail/store مع handler /discuss/channel/favorite لتحديث is_favorite على العضوية الذاتية. يعاد قراءة القيمة للتأكيد.
- POST /web/dataset/call_kw على discuss.channel.set_message_pin ثم إعادة قراءة pinned_at للتأكد؛ لا يعتبر هذا تثبيتاً شخصياً أو تعديل صلاحيات. 
يعتمد كل طلب على قواعد وصول أودو، ويعيد العميل التحقق من العضوية قبل قراءة الرسائل/الإرسال. يجب اختبار عزل العملاء والتجار وحسابات portal على خادم فعلي؛ قد ترفض ACL بعض قراءات ORM. لا تتجاوز ACL ولا تستخدم sudo أو API key مشتركة لتجاوزها؛ إن لزم، أضف واجهة ضيقة ومراجعة أمنيًا إلى إضافة مستقلة.

## تشغيل Android
Flutter stable. إذا كانت ملفات Android غير موجودة نفّذ من جذر المستودع:
flutter create --platforms=android --org com.matjari .
أضف android.permission.INTERNET وandroid.permission.RECORD_AUDIO داخل manifest الرئيسي قبل بناء الإصدار. اضبط minSdk إلى 23 على الأقل، واختبر طلب إذن الميكروفون وقت التشغيل. عند استهداف iOS يجب إضافة NSMicrophoneUsageDescription. يجب استخدام HTTPS بشهادة صحيحة في الإنتاج. يسمح كود الاتصال بـ HTTP على loopback فقط لاختبار محلي، وقد يمنعه إعداد Android. لا تعطل TLS.
flutter pub get
flutter analyze --no-fatal-infos lib test
flutter test
flutter run

## نقاط الربط التالية
1. توسيع إنشاء المحادثات إلى العملاء والتجار والأسرة عبر قواعد علاقة موثقة على الخادم؛ لا يجوز الاعتماد على فلاتر Flutter كضمان أمني. اختبار صلاحيات portal وعزل التجار ومنع المحادثات غير المخولة.
2. اختبار Odoo Bus الحقيقي على الخادم مع proxy وWebSocket، تحسين تحديث الصفحات القديمة، وتحديث الحضور بشكل لحظي وفق صلاحيات أودو وسجل الإشعارات وإشعارات الجهاز في الخلفية.
3. اختبار الرفع والتنزيل الحقيقيين وCSRF وملكية المرفقات وانتهاء الجلسة مع حسابين، وبخاصة حسابات portal التي قد ترفض /odoo أو قراءة ir.attachment. اختبار معاينة الصور والصوت على Android، وإضافة عرض مباشر داخل فقاعات الرسائل ووسم الصوت الأصلي والملفات المتعددة وإدارة المرفقات المعلقة. المكالمات الصوتية والمرئية WebRTC مرحلة مستقلة.
4. odooapps/om_whatsapp_base و om_whatsapp: إعداد Meta Cloud API وWebhook من جانب الخادم، عرض القنوات المصرح بها في Discuss، ثم اختبار الإرسال والقوالب والردود. لا أسرار Meta في Flutter. لا نفترض أن كل قناة WhatsApp تظهر تلقائياً في ORM أو تقبل post العادي؛ نراجع عقد الإضافة أولاً.
5. matjari-ai: خدمة مصادقة مستقلة تستعمل جلسة أودو الحالية؛ تبدأ بأداة استعلام الرصيد، مع قيود الشركة والملكية. لا تنفيذ مالي دون مراجعة صريحة من المستخدم وصلاحيات الخادم.
6. openui/feature/matjari-interactive-ui: واجهة مساعد الويب الحالية مستقلة. نضيف Flutter renderer لعقد مكونات محدود بعد فحص العقد، لا نشغل كوداً عشوائياً من النموذج.
7. اختبار OTP عبر odoo-phone-identity، إدارة جلسة موحدة للتطبيق، ثم بناء APK.

## بوابات القبول
لا تعتبر هذه المرحلة جاهزة للإنتاج قبل نجاح Flutter CI، واختبار حقيقي بحسابين على الأقل، ورفض قراءة/إرسال محادثة لا يملك المستخدم عضويتها، والتحقق من حالة القراءة وانتهاء الجلسة. لا يوجد تحقق خادم حي في هذا الفرع حتى الآن.

تستخدم نافذة الملفات file_picker 8.x المتوافق مع قيد Dart 3.4 الحالي. اختيار الملفات قد ينشئ نسخة مؤقتة من خلال المكون الأصلي؛ لا توجد آلية تخزين مشفر للمرفقات في هذا الفرع. لا يُعد حفظ الملف أو رفعه ناجحاً على جهاز فعلي قبل اختبار Android والخادم.

## الوسائط الصوتية والصور

تستخدم التسجيلات record 5.2.1 والتشغيل audioplayers 6.1.0. لا يبدأ الميكروفون إلا بزر صريح، ويُوقف التسجيل عند انتقال التطبيق للخلفية أو بلوغ 120 ثانية. يُحذف ملف التسجيل المؤقت عند الإنهاء قدر الإمكان، وتبقى المسودة في الذاكرة حتى الإرسال أو الإلغاء. لا تشغيل تلقائي للصوت أو فتح لروابط خارجية. مكتبات النظام قد تنشئ ملفات مؤقتة أثناء التشغيل؛ يلزم اختبار دورة حياتها على Android. ملفات SVG/HTML غير قابلة للمعاينة؛ الصور المعاينة مقيدة بالحجم الحالي ودقة فك الترميز. لا توجد شهادة اختبار صوت فعلي في CI.

## Odoo Bus
- من نتيجة /web/session/authenticate يتم الحصول على bus_info.worker_version وlast_id، ثم الاتصال بـ /websocket?version=... باستخدام Cookie للجلسة وOrigin للخادم نفسه.
- الاشتراك event_name=subscribe وdata={channels:[],last,check_outdated}. أودو يضيف العضويات من جانب الخادم. لا يطلب التطبيق قنوات غير مصرح بها.
- الإشعارات بصيغة [{id,message:{type,payload}}]؛ الرسائل الداخلية تعالج bus/last_id_reset وbus/subscription_outdated. لا تُعرض محتويات الرسائل من الحزمة مباشرة؛ تستخدم كإشارة لإعادة القراءة عبر صلاحيات أودو. استبعاد إشعارات إيصالات القراءة من إعادة التحميل لتجنب حلقة تحديث.
- POST /discuss/channel/notify_typing مع channel_id وis_typing، بعد التحقق من العضوية. تُعرض إشارة الكتابة للعضو الآخر فقط مع انتهاء تلقائي بعد 8 ثوانٍ. لا يتم إرسال حضور online وهمي باستمرار.
- WebSocket متصل في مقدمة التطبيق فقط. يجب توجيه /websocket إلى خدمة Odoo المناسبة في إعدادات reverse proxy. نجاح CI لا يعني اختبار الاتصال على خادم حي.

## معلومات المجموعة
- /mail/store handler /discuss/channel/members يسترجع أعضاء القناة وأدوارهم من Store بحد 100 في الصفحة، وليس قراءة حقل channel_role المقيد بالمدير. نربط معرفات res.partner وres.users لعرض الاسم والحضور إذا ورد.
- /discuss/channel/add_members في Store و/discuss/channel/remove_member و/discuss/channel/member/set_role وdiscuss.channel.channel_rename في ORM، مع تحقق العضوية والدور قبل الكتابة وإعادة قراءة النتيجة. أودو يظل صاحب القرار في صلاحيات العملية؛ فلاتر التطبيق ليست ضمان عزل على الخادم.
- لا إزالة المالك أو تغيير ملكيته، ولا تعديل الأعضاء في المحادثات الثنائية. لا دعوات خارج المؤسسة أو ضيوف، ولا استنتاج حضور من اتصال التطبيق بالخادم. بعد تغيير الاسم يتحدث صندوق المحادثات عند الرجوع.

## محادثات الحساب التجاري (تجريبية)
من صندوق المحادثات زر محادثات العملاء والتجار. يعرض حسابات state=active من /merchant/v1/accounts/list. وضع التاجر يستخدم المؤسسة الأساسية للحساب الداخلي ويعتمد على صلاحيات مدير التاجر في الخادم. المحادثة الخاصة بالحساب تستخدم /merchant/v1/chat/messages و /merchant/v1/chat/send مع request_key؛ تعاد المحاولة بالمفتاح نفسه والنص نفسه أثناء بقاء الشاشة. لا حفظ دائم للمفتاح عند الخروج. تحديث دوري فقط، ونصوص فقط. تحتاج الإضافة المستقلة matjari_merchant_accounts_chat على فرع feature/merchant-account-chat من odoo-merchant-accounts (PR #3). تستخدم mail.thread على علاقة الحساب الأصلية، وليس Discuss channel؛ هذا يمنع منح عضوية دائمة لمجرد وجود حساب تجاري. لا يضمن ذلك عزل جميع مسارات mail.message الأصلية حتى تكتمل اختبارات أودو الحية. لا تستخدم للإنتاج. محادثات الأسرة والواتساب والذكاء الاصطناعي لم تربط بعد.

## مساعد متجري (تجريبي)
يتصل زر مساعد متجري بخدمة /matjari/v1/assistant/chat في إضافة matjari_ai_chat (matjari-ai PR #1). تقرأ الإضافة الأرصدة عبر أداة lookup_balance الموجودة أصلاً وبجلسة المستخدم نفسها. يتعرف الإصدار الأول على صيغ عربية محددة للاستعلام، ويعرض بطاقة الرصيد الموثق مع العملة والتاريخ ورقم الحساب، أو قائمة اختيار عند تطابق الأسماء. لا يُرسل شيء إلى نموذج خارجي ولا ينفذ معاملات مالية. لا تخزين محلي للمحادثة وتزال البطاقات عند الانتقال إلى الخلفية. يلزم تثبيت الحزمة Python في بيئة Odoo ثم الإضافة الاختيارية، واختبار التكامل الفعلي. ربط LLM وOpenUI وWhatsApp لاحق.


## Grocery camera integration

- `mobile_scanner 7.2.0`: uses the bundled Android ML Kit model by default.
  Keep the bundled mode for offline scanning. The scan screen returns only a
  single allowed native product barcode, preserving leading zeroes; it never
  follows QR URLs or creates a product automatically.
- `image_picker 1.2.1`: capture a product photo with the system camera,
  limiting dimensions to 1600 and validating the existing JPEG/PNG 2 MiB
  upload limit. Preview and explicit save reuse the native product image service.
- Android host must use API 24 or newer and include the camera permission
  through the scanner manifest merge. Verify the generated Android app
  manifest, Gradle dependencies, camera-denied path and release APK on a phone.
- If building for iOS, add the camera and photo-library usage descriptions in
  the host Info.plist and use the stricter minimum version of the dependencies.
- Android process death during external camera capture is not yet recovered:
  do not attach orphaned capture data to a different product. Reopen the
  product and capture again if needed. No automatic upload is performed.
- Flutter analyzer and widget tests do not exercise real camera hardware;
  native build, camera permissions and low-memory behavior remain separate
  acceptance checks.

