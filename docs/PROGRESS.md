# سجل التقدم (الأحدث في الأعلى)

> يُحدَّث بعد **كل** مهمة. لا تحذف مدخلات قديمة.

## NEXT — الخطوة التالية بدقة
- **تحسين الشكل**: الدفعتان 1 و2 منفّذتان؛ انتظر رأي المستخدم بعد تجربة النسخة، ثم الوضع الداكن اختيارياً.
- انتظر ملاحظات المستخدم بعد تجربة المثبّت: P9-01 (تشغيل تجريبي ببيانات حقيقية) **يقوم به المستخدم** وفق `docs/PARALLEL_RUN.md`؛ عالج أي خطأ يُبلَّغ به أولاً (أولوية قصوى).
- معلّق: **P4-10** تفاصيل الإيصال (اسأله ما هي)، **P9-00** استضافة التحديثات (يحتاج موافقته؛ بدائل: لا شيء/نسخ يدوي للمثبّت، أو GitHub Release عام للثنائيات فقط)، المزامنة السحابية مؤجلة (D-048).
- أفكار لاحقة إن طلب: توقيع المثبّت، تقارير فترة مخصّصة، تصدير التقارير PDF/Excel، صلاحيات أدق.

---

## قالب المدخل
```
### [التاريخ] — [المهام المنفذة: P?-??]
- ما تم:
- الملفات المتأثرة:
- الاختبارات: (نجحت/فشلت وما الفشل)
- قرارات/ملاحظات:
- Commit: <hash>
```

---

### 2026-12-29 — P10-02 تحسين الشكل، الدفعة 2
- ما تم: لوحة المالك: بطاقات بأيقونات وألوان (أخضر للربح، أزرق للنقد، برتقالي للآجل/المرتجع، أحمر للمصروف/الإتلاف) + رسم أعمدة لصافي مبيعات آخر 7 أيام (`WeekChart` بلا حزم)؛ ويدجت `EmptyState` (أيقونة+رسالة) في الأصناف والحسابات والفواتير المعلّقة. النصوص والمفاتيح كما هي.
- الاختبارات: CI نجح.
- مؤجل: وضع داكن (اختياري)، تحسين الجداول الأخرى.

### 2026-12-29 — تحسين الشكل، الدفعة 1 (D-051)
- ما تم: خط Cairo مدمج (400/500/700) كخط التطبيق؛ قائمة جانبية بأيقونات ومجموعات (العمل اليومي/المخزن/الإدارة) وتمييز العنصر المحدد؛ شاشة البيع: إجمالي كبير، صفوف سلة أوسع بأيقونات وشريط تحديد، زر دفع بارز، سلة فارغة بأيقونة؛ ثيم عام (بطاقات/حقول/أزرار بحواف مدورة). كل مفاتيح `nav_*` و`cart_*` و`pos_*` بلا تغيير.
- الاختبارات: CI نجح (349). محاولة أولى فشلت لأن عنوان القائمة «المخزون» تعارض مع بحث نصي في اختبار ← «المخزن».
- التالي: ملاحظات المستخدم على نسخة ويندوز، ثم الدفعة 2 (لوحة المالك: ألوان/أيقونات/رسم 7 أيام، الجداول وحالات الفراغ).

### 2026-12-28 — مراجعة أمنية/منطقية (D-050)
- أُصلح: تشفير النسخ القديمة، تحصين المحدّث (تحويلات/اسم/حجم)، تحقق مالي داخل `SaleRepository.complete`. اختبارات جديدة لكلٍّ. CI: 349 اختباراً.
- مفتوح للقرار: من يرى لوحة المالك (الصيدلاني يملك report.view)، توقيع التحديثات، تدوير pre-restore.
- Commit: (انظر git log)

### 2026-12-27 — P9-02/P9-03
- ما تم: `installer/pharmacy.iss` + خطوة المثبّت في windows.yml (نجح؛ ~14MB)، `docs/USER_GUIDE.md`، `docs/PARALLEL_RUN.md`. D-049. (محاولتان: Inno موجود مسبقاً؛ MSYS يحوّل `/D` كمسار.)
- Commit: (انظر git log)

### 2026-12-27 — P8-06 (نهاية P8)
- ما تم: `range`، `topProducts`، `deadStock` + قسم «أداء الفترة» (اليوم/7/30): مبيعات وأرباح الفترة، الأكثر مبيعاً بالإيراد، الراكد بقيمة التكلفة.
- الاختبارات: CI نجح — 343 اختباراً. نسخة ويندوز بُنيت بعد هذه المهمة.
- Commit: (انظر git log)

### 2026-12-27 — P8-05
- ما تم: `ReportRepository.balances` + قسم «الديون وقيمة المخزون»: ديون العملاء، مستحقات الموردين، قيمة المخزون بالتكلفة، وأكبر 5 مدينين/موردين.
- الاختبارات: CI نجح — 342 اختباراً.
- Commit: (انظر git log)

### 2026-12-22 — P8-04
- ما تم: `ReportRepository.shifts` + قسم «الورديات المغلقة» في لوحة المالك بحسب اليوم المختار: المتوقع/المعدود/الفرق مع تلوين العجز والزيادة وإجمالي كل منهما.
- الاختبارات: CI نجح — 341 اختباراً.
- Commit: (انظر git log)

### 2026-12-22 — P8-03
- ما تم: `ReportRepository.expiring` + قسم «رادار الصلاحية» (منتهٍ بالمخزون، 30/60/90 بالعدد والقيمة، أقرب 12 تشغيلة) و«النواقص» (أول 10 مع الاقتراح) في لوحة المالك.
- الاختبارات: CI نجح — 340 اختباراً (محاولة: بيانات اختبار تخالف CHECK).
- Commit: (انظر git log)

### 2026-12-22 — P8-02 (+ D-048)
- ما تم: تأجيل المزامنة السحابية بقرار المستخدم (Supabase محجوب عنه) D-048؛ `ReportRepository.day` وتبويب «لوحة المالك» (`report.view`): صافي المبيعات، الربح الإجمالي/الصافي، كاش، تحويلات، آجل، مرتجعات، مصروفات، إتلاف، مع التنقل بين الأيام. تفريغ الطابور عند إيقاف المزامنة وإعادة ملئه عند تفعيلها.
- الملفات: lib/data/repositories/report_repository.dart, lib/ui/reports/reports_screen.dart, lib/ui/home/{home_tab,home_shell}.dart, lib/services/sync_service.dart, test/data/report_repository_test.dart
- الاختبارات: CI نجح — 339 اختباراً.
- Commit: (انظر git log)

### 2026-12-22 — P7-03
- ما تم: `fetch` في النقل (مؤشر مركّب)، `pullAll`/`syncOnce` (سحب ثم رفع)، `fromCloudRow`، حل التعارض بـ`updated_at`، تبنّي معرّفات الأدوار، المستخدمون بلا PIN. D-047.
- الملفات: lib/services/sync_service.dart, lib/data/sync/sync_schema.dart, tests services/{fake_cloud,sync_pull_test,sync_service_test}
- الاختبارات: CI نجح — 337 اختباراً بجهازين فعليين على سحابة وهمية مشتركة (محاولات: import ناقص، خطأ FK يظهر عند commit فصار يُسمّى باسم الجدول).
- Commit: (انظر git log)

### 2026-12-20 — P7-02
- ما تم: schema v8 (triggers الطابور + تعبئة الموجود)، `sync_schema.dart` (ترتيب الجداول وتحويل الصفوف)، `SyncService` (رفع بالترتيب/دفعات/استئناف)، `SupabaseTransport`، `SyncRunner`، `SyncConfigStore`، قسم «المزامنة السحابية» في الإعدادات، دليل `docs/SUPABASE_SETUP.md`. D-046.
- الملفات: lib/data/sync/sync_schema.dart, lib/data/db/app_database.dart, lib/services/sync_service.dart, lib/ui/settings/{sync_section,settings_screen}.dart, lib/data/app_providers.dart, lib/main.dart, tests data/outbox + services/sync_service (+ تحديث sales_tables/app_database tests)
- الاختبارات: CI نجح — 329 اختباراً (محاولات: ترقية قديمة بلا sync_outbox → `createTable` قبل triggers؛ اختبارات كانت تفترض outbox فارغاً).
- Commit: (انظر git log)

### 2026-12-20 — P7-01
- ما تم: مولّد `tool/gen_supabase_sql.py` ← `supabase/migrations/0001_init.sql` (25 جدولاً مطابقة للمحلي، `server_updated_at`، RLS: جهاز/مالك)، اختبار `supabase/tests/rls_test.sql`، workflow `supabase.yml`. D-045.
- الاختبارات: جُرّب محلياً على Postgres 16 حقيقي (RLS OK)؛ CI يعيد ذلك.
- Commit: (انظر git log)

### 2026-12-20 — P6-05
- ما تم: `restore_service.dart` (فحص النسخة + استبدال آمن مع نسخة `pre-restore`)، `rekeyInPlace`، حوار «استعادة نسخة احتياطية» في الإعدادات، شاشة إدخال مفتاح الاستعادة عند بدء التشغيل إن فُقد المفتاح، `main()` غير متزامن مع فحص مسبق. D-044.
- الملفات: lib/services/restore_service.dart, lib/data/db/{encryption,app_database}.dart, lib/ui/settings/{restore_dialog,settings_screen}.dart, lib/ui/auth/key_recovery_screen.dart, lib/main.dart, tests services/restore_service + ui/key_recovery
- الاختبارات: CI نجح — 316 اختباراً، analyze نظيف.
- Commit: (انظر git log)

### 2026-12-20 — P6-04
- ما تم: `AppVersion` + `lib/app_version.dart` (يطابق pubspec باختبار)، `UpdateService` (فحص manifest، تنزيل مع تقدّم، تحقق SHA-256، رفض http)، `launchInstaller`، قسم «تحديث التطبيق» في الإعدادات. D-043. أُضيفت P9-00 (استضافة التحديثات).
- الملفات: lib/domain/app_version.dart, lib/app_version.dart, lib/services/update_service.dart, lib/ui/settings/settings_screen.dart, providers, tests domain/app_version + services/update_service + ui/update_flow
- الاختبارات: CI نجح — 310 اختبارات (محاولات: import زائد؛ flutter_test يحجب HTTP الحقيقي فاستُعملت خدمة مزيّفة في اختبار الواجهة).
- Commit: fa4abd2

### 2026-12-20 — P6-03
- ما تم: `clock_guard.dart` (منطق نقي)، `ClockGuardRepository` (علامة أعلى وقت، تسجيل مرة واحدة، تأكيد المالك)، شريط تحذير `ClockBanner`، منع البيع وفتح الوردية، فحص كل دقيقة في `main()`. D-042.
- الملفات: lib/domain/clock_guard.dart, lib/data/repositories/clock_guard_repository.dart, lib/ui/home/{clock_banner,home_shell}.dart, lib/ui/{pos/pos_actions,shift/shift_actions}.dart, lib/main.dart, tests domain/clock_guard + data/clock_guard_repository + ui/clock_guard_flow
- الاختبارات: CI نجح — 300 اختبار (محاولة: استيراد `clockOkOrWarn` ناقص).
- Commit: 63c670c

### 2026-12-20 — P6-02
- ما تم: تشفير القاعدة بـ sqlite3mc (hook في pubspec)، `encryption.dart` (مفتاح، كشف الملف القديم، تشفير في المكان بأمان، فحص المفتاح)، `DbKeyStore` (مخزن ويندوز الآمن)، `AppDatabase.open()` عبر `LazyDatabase`، النسخ الاحتياطية مشفّرة، وزر «عرض مفتاح استعادة التشفير» في الإعدادات. D-041.
- الملفات: lib/data/db/{encryption,app_database}.dart, lib/services/{db_key_store,backup_service}.dart, lib/data/app_providers.dart, lib/ui/settings/settings_screen.dart, pubspec.yaml (hooks + flutter_secure_storage + sqlite3), test/data/encryption_test.dart
- الاختبارات: CI نجح — 289 اختباراً، analyze نظيف؛ بناء ويندوز (release + اختبارات القاعدة على ويندوز) نجح.
- Commit: e9c8a52

### 2026-12-19 — P6-01
- ما تم: `BackupService` (VACUUM INTO + تدوير 14 + فشل آمن)، إعدادات `last_backup_at/last_backup_error/backup_dir`، تشغيل عند البدء وكل 6 ساعات في `main()`، قسم «النسخ الاحتياطي» في الإعدادات. D-040. أُضيفت مهمة P6-05 (الاستعادة).
- الملفات: lib/services/backup_service.dart, lib/main.dart, lib/data/app_providers.dart, lib/ui/settings/settings_screen.dart, tests services/backup_service + ui/backup_settings, test_helpers (`overrides`)
- الاختبارات: CI نجح — 284 اختباراً (محاولة: استيرادان زائدان و`Override` من `flutter_riverpod/misc.dart`).
- Commit: 4858fdb

### 2026-12-19 — P5-08 (نهاية P5)
- ما تم: `barcode_kind.dart`، `label_pdf.dart` (ملصق لكل صفحة أو ترتيب على A4)، `label_printer.dart`، حوار «ملصق باركود» من قائمة المنتجات. D-039. وسّعت workflow التشخيص ليرسم ملصقاً ويفحصه.
- الملفات: lib/domain/barcode_kind.dart, lib/services/{label_pdf,label_printer}.dart, lib/ui/products/{label_dialog,products_screen}.dart, tests domain/barcode_kind + services/label_pdf + ui/label_flow
- الاختبارات: CI نجح — 277 اختباراً من أول محاولة؛ التشخيص أكّد المقاس والرسم.
- Commit: f993ede

### 2026-12-19 — P5-07
- ما تم: `product_csv.dart` (محلّل)، `ProductImportRepository` (تخطّي المكرر)، حوار «استيراد CSV» مع `file_picker`، وإصلاح تحذير Drift (`@ReferenceName` لعمود approvedBy). D-038.
- الملفات: lib/services/product_csv.dart, lib/data/repositories/product_import_repository.dart, lib/ui/products/{import_dialog,products_screen}.dart, pubspec.yaml (file_picker ^10), tests services/product_csv + data/product_import + ui/import_flow
- الاختبارات: CI نجح — 271 اختباراً من أول محاولة.
- Commit: 634ce9b

### 2026-12-16 — P5-06
- ما تم: `reorder_math.dart`، `ShortageRepository`، شاشة «النواقص»، والقائمة الجانبية صارت قابلة للتمرير (تجاوزت ارتفاع النافذة الصغيرة). D-037.
- الملفات: lib/domain/reorder_math.dart, lib/data/repositories/shortage_repository.dart, lib/ui/stock/shortages_screen.dart, home_shell/home_tab, tests domain/reorder_math + data/shortage + ui/shortages_flow
- الاختبارات: CI نجح — 260 اختباراً (محاولة: overflow في auth_flow_test بسبب طول القائمة الجانبية → ListView).
- Commit: 34fdaa2

### 2026-12-16 — P5-05
- ما تم: `ExpiryWriteoffRepository` (`expired`, `writeOff`)، شاشة «المنتهية» بتحديد وتأكيد، تبويب بصلاحية stockAdjust. D-036.
- الملفات: lib/data/repositories/expiry_writeoff_repository.dart, lib/ui/stock/expired_screen.dart, home_shell/home_tab, tests data/expiry_writeoff + ui/expired_flow
- الاختبارات: CI نجح — 251 اختباراً (محاولة: اختبار ArgumentError متزامن).
- Commit: f641761

### 2026-12-16 — P5-04
- ما تم: جدولا الجرد (Migration v7)، `count_math.dart`، `StockCountRepository` (بدء/إدخال الفعلي/مقارنة/اعتماد/إلغاء)، شاشة «الجرد» (بحث، فرق وقيمته، حوار اعتماد). D-035. سُجّلت ملاحظات الإيصال كمهمة P4-10 مؤجلة.
- الملفات: lib/data/db/{app_database,tables/inventory_tables}.dart, lib/data/repositories/stock_count_repository.dart, lib/domain/count_math.dart, lib/ui/stock/stock_count_screen.dart, lib/ui/home/{home_shell,home_tab}.dart, tests: domain/count_math, data/stock_count, ui/stock_count_flow
- الاختبارات: CI نجح — 245 اختباراً، analyze نظيف (محاولات: `isNull` ملتبس بين drift وflutter_test، ومعرّف مستخدم غير موجود يخالف FK في الاختبار).
- Commit: 19b4a88

### 2026-12-15 — إصلاح مقاس الطباعة (P4-09)
- ما تم: المستخدم أبلغ أن الإيصال يخرج لكن مقاسه لا يتناسب مع الورقة. `buildReceiptPdf` يقبل `target` (الورقة المختارة)، و`printReceipt` يعيد بناء الـPDF في `onLayout` مع `usePrinterSettings`. D-034.
- الملفات: lib/services/{receipt_pdf,receipt_printer}.dart, test/services/receipt_pdf_test.dart
- Commit: 3208cdd+

### 2026-12-15 — إصلاح P4-09 (إيصال مطبوع فارغ)
- ما تم: أضفت workflow تشخيصي يدوي `receipt-diagnostic.yml` + `tool/receipt_dump_test.dart` (يولّد PDF ويفحصه بـ poppler: نص، حجم، بكسلات). الملف سليم. غيّرت الطباعة لتمرير الارتفاع الفعلي (`receiptFormatFromPdf`) بدل `infinity`.
- الملفات: lib/services/{receipt_pdf,receipt_printer}.dart, test/services/receipt_pdf_test.dart, tool/receipt_dump_test.dart, .github/workflows/receipt-diagnostic.yml
- الاختبارات: CI نجح — 228 اختباراً، analyze نظيف.
- قرارات/ملاحظات: D-033. بانتظار تجربة المستخدم على الطابعة الحقيقية بعد إعادة بناء ويندوز.
- Commit: cfabc31

### 2026-12-15 — P5-03
- ما تم: `SupplierRepository` (إنشاء/تعديل/بحث مع الرصيد/كشف حساب/دفع)، `CustomerRepository.statement/receivePayment`، تبويب «الحسابات» (عملاء/موردون، إجمالي الدين، كشف حساب، تسديد، إضافة)، `party_dialogs.dart` (حوار طرف جديد وحوار تسديد يملكان وحدات التحكم)، وإعادة استخدام حوار العميل الجديد في حوار الدفع.
- الملفات: lib/data/repositories/{supplier,customer}_repository.dart, lib/ui/accounts/{accounts_screen,party_dialogs}.dart, lib/ui/pos/payment_dialog.dart, lib/ui/home/{home_shell,home_tab}.dart, test/data/accounts_test.dart, test/ui/accounts_flow_test.dart
- الاختبارات: CI نجح — 228 اختباراً، analyze بلا ملاحظات (أربع محاولات: استيراد غير مستخدم، ترتيب كشف الحساب عند تساوي الثواني، واستخدام controller بعد dispose — فصار قاعدة في D-032).
- قرارات/ملاحظات: D-032.
- Commit: 90e78ea

### 2026-12-15 — P4-09
- ما تم: `ReceiptData`/`mergeReceiptLines` (نقية)، `SaleRepository.receiptFor`، `SettingsRepository` (+ مفاتيح)، فاتورة PDF للرول RTL بخط عربي مضمّن (`receipt_pdf.dart`)، `printReceipt` عبر `printing`، تبويب «الإعدادات» (الاسم، الهاتف، عبارة التذييل، عرض الورق، طباعة تلقائية)، زر «طباعة» في إشعار البيع وفي المرتجعات. `showSnack` يقبل إجراءً.
- الملفات: lib/domain/receipt.dart, lib/data/repositories/{settings,sale}_repository.dart, lib/services/{receipt_pdf,receipt_printer}.dart, lib/ui/settings/settings_screen.dart, lib/ui/pos/pos_actions.dart, lib/ui/returns/returns_screen.dart, lib/ui/home/{home_shell,home_tab}.dart, assets/fonts/*, pubspec.yaml, test/{domain/receipt,services/receipt_pdf,data/receipt_for}_test.dart
- الاختبارات: CI نجح من المحاولة الأولى — 222 اختباراً، analyze بلا ملاحظات؛ و«Windows build» نجح مع إضافة `printing`.
- قرارات/ملاحظات: D-031. لم تُختبر الطباعة على طابعة حقيقية.
- Commit: 89bdb33

### 2026-12-14 — P4-08
- ما تم: `findInvoice` و`returnItems` (مرتجع جزئي/متعدد بدون تسرب تقريب، عودة المخزون للتشغيلة الأصلية بتكلفتها، استرداد يخفض الدَين الآجل أولاً ثم دفعة نقدية سالبة)، شاشة «المرتجعات» (بحث برقم الفاتورة، كميات بوحدة البيع، سبب، رسائل عربية) وتبويبها لمن يملك `sale.return`.
- الملفات: lib/data/repositories/sale_repository.dart, lib/ui/returns/returns_screen.dart, lib/ui/home/{home_shell,home_tab}.dart, test/data/sale_return_test.dart, test/ui/returns_flow_test.dart
- الاختبارات: CI نجح — 215 اختباراً، analyze بلا ملاحظات (محاولتان: فهرس وحدة خاطئ في اختبار، واستثناء متزامن).
- قرارات/ملاحظات: D-030.
- Commit: 386465a

### 2026-12-14 — P4-07
- ما تم: `SaleRepository.complete` (FEFO متعدد التشغيلات، فاتورة مرقّمة INV-xxxxxx، أسطر لكل تشغيلة بلقطة الوحدة والتكلفة، حركات `sale` سالبة، مدفوعات نقد/بنك، آجل في دفتر العميل، audit، تراجع كامل عند أي خطأ)، `finishSale` في الواجهة (تفريغ السلة، تحديث المخزون والوردية، رسائل عربية لتغيّر السعر/المخزون/إغلاق الوردية).
- الملفات: lib/data/repositories/sale_repository.dart, lib/ui/pos/pos_actions.dart, test/data/sale_complete_test.dart, test/ui/pos_cart_test.dart
- الاختبارات: CI نجح — 206 اختبارات، analyze بلا ملاحظات (ثلاث محاولات: فهرس الوحدات مقلوب في الاختبار، ثم استثناء متزامن).
- قرارات/ملاحظات: D-029 (والترقيم يحتاج قراراً عند المزامنة P7).
- Commit: 703f5fa

### 2026-12-14 — P4-06
- ما تم: `payment_plan.dart` (`checkPayment`)، `CustomerRepository` (create/search/byId مع الرصيد)، حوار **F8** (خصم بمبلغ/نسبة لمن يملك الصلاحية، نقد/بنك، اختيار عميل أو إنشاؤه، ملخص حي وأخطاء عربية)، **F12** كاش سريع، زر «دفع» في شاشة البيع. الحفظ الفعلي مؤجل إلى P4-07 (`finishSale` مؤقت).
- الملفات: lib/domain/payment_plan.dart, lib/data/repositories/customer_repository.dart, lib/ui/pos/{payment_dialog,pos_actions,pos_screen}.dart, lib/ui/home/home_shell.dart, lib/data/app_providers.dart, test/{domain/payment_plan,data/customer_repository,ui/pos_cart}_test.dart
- الاختبارات: CI نجح — 196 اختباراً، analyze بلا ملاحظات (محاولتان فشلتا بأخطاء استيراد في ملف اختبار واحد).
- قرارات/ملاحظات: D-028. تذكير: التحذيرات (وليس infos) تفشل CI.
- Commit: f953dad

### 2026-12-14 — P4-05
- ما تم: تعليق الفاتورة واستدعاؤها (**F4**): `SaleRepository` (hold/listHeld/resume/discard)، ترحيل **v6** (`invoices.held_payload`)، `HeldDialog`، `holdOrResumeFlow`، `ProductRepository.hitsByIds`، `CartNotifier.loadLine`، تفريغ السلة عند تسجيل الخروج.
- الملفات: lib/data/{db/app_database,db/tables/sales_tables,repositories/sale_repository,repositories/product_repository,app_providers}.dart, lib/ui/pos/{held_dialog,pos_actions,cart}.dart, lib/ui/home/home_shell.dart, test/data/{sale_repository,migration_v6,migration_v5,app_database}_test.dart, test/ui/pos_cart_test.dart
- الاختبارات: CI نجح — 183 اختباراً، analyze بلا ملاحظات (محاولة أولى فشلت: خطوة v6 على قاعدة اختبار v4 المبنية يدوياً بلا جدول invoices → صارت تنشئه عند غيابه؛ واختباران قديمان يؤكدان رقم الإصدار حُدّثا).
- قرارات/ملاحظات: D-027.
- Commit: c8d2afa

### 2026-12-13 — P4-04
- ما تم: `ProductRepository.alternatives(id)` (نفس المادة الفعالة بعد التوحيد العربي/اللاتيني، فعّال فقط، المتوفر أولاً ثم الأرخص لكل وحدة أساسية ثم الاسم)، استخراج `_hitsForIds` من `search`، حوار **F2** (مصدره أعلى نتيجة لما كُتب في البحث وإلا السطر المحدد في السلة) مع إضافة البديل المختار، و`posQueryProvider` يتتبع نص البحث.
- الملفات: lib/data/repositories/product_repository.dart, lib/ui/pos/{alternatives_dialog,pos_actions,pos_providers,pos_screen}.dart, lib/ui/home/home_shell.dart, test/data/alternatives_test.dart, test/ui/pos_cart_test.dart
- الاختبارات: CI نجح — 175 اختباراً، analyze بلا ملاحظات (محاولة أولى فشلت بسبب بذر اختبار: البحث عن adol يطابق panadol أيضاً).
- قرارات/ملاحظات: لا قرار جديد.
- Commit: ad53f7f

### 2026-12-13 — P4-03
- ما تم: سلة البيع (`cart.dart`: إضافة، دمج نفس الصنف، كمية بحدود المخزون بالوحدة الأساسية، تبديل الوحدة، حذف، الإجمالي بـ `computeInvoice`)، قائمة السلة في شاشة البيع (وحدة/−/+/إجمالي السطر/حذف، تحديد سطر)، **Tab** داخل البحث و**F3** لتبديل الوحدة، **F1** دليل الأصناف، إزالة `posPickProvider` المؤقت. `pos_actions.dart` يجمع تدفقات POS.
- الملفات: lib/ui/pos/{cart,catalog_dialog,pos_actions,pos_screen,pos_providers}.dart, lib/ui/home/home_shell.dart, test/ui/{cart_test,pos_cart_test,pos_search_test,test_helpers}.dart
- الاختبارات: CI نجح — 169 اختباراً، analyze بلا ملاحظات. (محاولتان فشلتا قبلها: `ListTile.trailing` بعرض كامل يكسر التخطيط → استُبدل بـ Row؛ ونافذة الاختبار الافتراضية 800×600 صغيرة → صارت 1366×800.)
- قرارات/ملاحظات: D-026 (وجوب رفض السلة غير المسعّرة عند الدفع).
- Commit: 3de3aa1

### 2026-12-13 — P5-02
- ما تم: `PurchaseRepository.receive` (معاملة واحدة: مورد + فاتورة + بنود + تشغيلات + حركات مخزون + دفتر المورد + audit)، `parseExpiry` (12/2027 = آخر الشهر، أرقام عربية)، تبويب «المشتريات» (يظهر لمن يملك `purchase.manage`): مورد، بحث وإضافة أصناف، وحدة/كمية/تشغيلة/صلاحية/تكلفة لكل بند، مدفوع الآن، إجمالي حي، رسائل أخطاء عربية، وتفريغ النموذج بعد النجاح. المخزون يظهر فوراً في البحث وتبويب الأصناف.
- الملفات: lib/data/repositories/purchase_repository.dart, lib/domain/expiry_parse.dart, lib/ui/purchases/purchase_screen.dart, lib/ui/home/{home_shell,home_tab}.dart, lib/data/app_providers.dart, test/{domain/expiry_parse,data/purchase_repository,ui/purchase_flow}_test.dart
- الاختبارات: CI نجح — 158 اختباراً، analyze بلا أي ملاحظة (من أول محاولة).
- قرارات/ملاحظات: D-025 (المدفوع للمورد لا يخصم من الدرج حالياً).
- Commit: d524bd9

### 2026-12-13 — P5-01
- ما تم: `ProductRepository.details/update` (تحديث الوحدات بالـ id مع حذف ناعم لما أُزيل، الباركودات بالقيمة مع إحياء المحذوف ورفض باركود صنف آخر، تحديث search_key، audit `product.update`)، تبويب «الأصناف» (يظهر لمن يملك `product.manage`، المستخدم لا يهبط على تبويب غير مسموح)، قائمة وبحث تشمل غير الفعّال، نموذج إضافة/تعديل مع محرر وحدات وقالبين («علبة فقط»، «علبة + شريط + حبة») ورسائل تحقق بالعربية. `enterKey` في اختبارات الواجهة صار يجعل الحقل مرئياً قبل الكتابة.
- الملفات: lib/data/repositories/product_repository.dart, lib/ui/home/{home_shell,home_tab}.dart, lib/ui/products/{products_screen,product_form_dialog,products_providers}.dart, test/data/product_update_test.dart, test/ui/{products_flow_test,test_helpers}.dart
- الاختبارات: CI نجح — 143 اختباراً، analyze بلا أي ملاحظة.
- قرارات/ملاحظات: تعديل وحدات صنف لا يمس المخزون (الحركات بالوحدة الأساسية) ولا الفواتير القديمة (لقطات مجمّدة D-016). قوالب الوحدات أرقامها افتراضية (10 و100) قابلة للتعديل.
- Commit: 199dfeb

### 2026-12-13 — P4-02
- ما تم: `ProductRepository` (create + search)، توحيد النص العربي `normalizeSearch`، عمود `products.search_key` (ترحيل v5 مع ملء الصفوف القائمة)، نتائج البحث الحي في شاشة البيع (مخزون بالوحدات، أقرب صلاحية، وصفة/مراقب، «غير متوفر»)، Enter يختار أول نتيجة (قارئ الباركود)، `posPickProvider` مؤقت يُعرض كـ«المحدد: …» حتى P4-03.
- الملفات: lib/domain/search_text.dart, lib/data/repositories/product_repository.dart, lib/data/db/{app_database,tables/catalog_tables}.dart, lib/ui/pos/{pos_screen,pos_providers,product_hit_tile}.dart, test/{domain/search_text,data/product_repository,data/migration_v5,ui/pos_search}_test.dart
- الاختبارات: CI نجح — 129 اختباراً.
- قرارات/ملاحظات: D-024. F1 (دليل الأصناف) مؤجل إلى P4-03 لأنه يحتاج مستهلكاً للاختيار (السلة).
- Commit: 6f33fc3

### 2026-12-13 — P0-06 (بناء ويندوز)
- ما تم: workflow يدوي يبني النسخة ويرفعها artifact ويختبر القاعدة على ويندوز الحقيقي.
- الاختبارات: نجح على ويندوز (اختبارات data وdomain + البناء)، و`sqlite3.dll` مضمَّن في الحزمة.
- قرارات/ملاحظات: D-023. أول محاولتين فشلتا بسبب غياب `unzip` في صورة ويندوز (حُلّت بتثبيت Flutter عبر git).
- Commit: 7bb2d63

### 2026-12-13 — P4-01
- ما تم: هيكل الشاشة الرئيسية (تنقّل جانبي: البيع/الوردية)، شاشة POS الهيكلية (بوابة «افتح وردية أولاً»، شريط بحث، سلة فارغة، لوحة إجمالي، شريط الاختصارات)، طبقة الاختصارات المركزية مع **F9** (إغلاق الوردية من أي تبويب) و**Esc** (العودة للبحث). نُقلت تدفقات الوردية إلى `shift_actions.dart` لإعادة استخدامها.
- الملفات: lib/ui/shortcuts/app_shortcuts.dart, lib/ui/home/{home_shell,home_tab}.dart, lib/ui/pos/{pos_screen,pos_providers}.dart, lib/ui/shift/{shift_actions,shift_panel}.dart, test/ui/{pos_shell_test,test_helpers,shift_flow_test}.dart
- الاختبارات: CI نجح — 102 اختباراً، analyze بلا مشاكل (اختبارات F9/Esc بإعطاء التركيز صراحةً).
- قرارات/ملاحظات: D-022. اختبارا shift_flow القديمان عُدّلا ليفتحا تبويب الوردية صراحةً لأن الهبوط صار على «البيع». أُضيفت P0-06 (بناء ويندوز يدوي).
- Commit: 513d57d

### 2026-12-13 — P3-02, P3-03, P3-04 (اكتمال المرحلة P3)
- ما تم: ShiftRepository (فتح، `requireOpenShift`، أرقام الوردية من الدفاتر، إغلاق أعمى بمعاملة واحدة، منع الإغلاق مع فواتير معلّقة)، ExpenseRepository (إضافة وإلغاء ناعم ضمن وردية مفتوحة)، لوحة الوردية (فتح، مصروف، إغلاق، تقرير مطابقة)، `money.dart` (parseAmount/formatAmount)، إصلاح: PIN بالأرقام العربية.
- الملفات: lib/data/repositories/{shift,expense}_repository.dart + audit.dart, lib/domain/{money,expense_categories}.dart, lib/ui/shift/*, lib/data/app_providers.dart, test/data/{shift_repository,auth_arabic_digits}_test.dart, test/domain/money_test.dart, test/ui/{shift_flow_test,test_helpers}.dart
- الاختبارات: CI نجح — 98 اختباراً، analyze بلا مشاكل.
- قرارات/ملاحظات: D-020 (ورديات، إغلاق أعمى)، D-021 (الجنيه الكامل). اختصار F9 مؤجل إلى P4-01. صلاحية `shift.view_all` تُظهر المتوقع للمالك أثناء الوردية.
- Commit: 4452df4

### 2026-12-12 — P3-01
- ما تم: تشفير PIN (PBKDF2)، كتالوج الصلاحيات والأدوار الافتراضية (owner/pharmacist/cashier)، AuthRepository (seed، إنشاء مستخدم، دخول، قفل بعد 5 محاولات، سجل مراقبة)، شاشتا الإعداد الأول والدخول، AuthGate، Riverpod.
- الملفات: lib/domain/{pin_hash,permissions}.dart, lib/data/{app_providers,auth/session,repositories/auth_repository}.dart, lib/ui/{auth,home}/*, test/{domain/pin_hash,data/auth_repository,ui/auth_flow}_test.dart
- الاختبارات: CI نجح — 77 اختباراً (مع متجهات RFC لـ PBKDF2).
- قرارات/ملاحظات: D-019. أُضيفت crypto يدوياً إلى pubspec. اختبارات الواجهة تحتاج `settle()` (تبادل runAsync مع pump).
- Commit: 566ca54

### 2026-12-12 — P2-01..P2-06 (اكتمال المرحلة P2)
- ما تم: lib/domain/{units,fefo,invoice_math,shift_math,profit_math,expiry_radar}.dart دوال نقية: تحويل الوحدات وتنسيق الرصيد، توزيع FEFO، حساب الفاتورة والخصومات والآجل، مطابقة الوردية، تكلفة الصرف والربح الحقيقي، رادار الصلاحية والنواقص.
- الاختبارات: CI نجح — 58 اختباراً، analyze بلا مشاكل.
- قرارات/ملاحظات: D-018 (تكلفة الصرف من المتبقي، قاعدة الصلاحية الموحّدة).
- Commit: 595a14f

### 2026-12-12 — P1-07..P1-11 (اكتمال المرحلة P1)
- ما تم: shifts, invoices, invoice_items, payments, sales_returns(+items), expenses, customer_ledger, supplier_ledger, supplier_returns(+items), audit_log, sync_outbox؛ Views أرصدة العملاء والموردين؛ Triggers تمنع تعديل/حذف الجداول الدفترية؛ schemaVersion=4.
- الملفات: lib/data/db/tables/{sales,finance,system}_tables.dart, app_database.dart, test/data/{sales_tables,append_only}_test.dart
- الاختبارات: CI نجح — 28 اختباراً، analyze بلا مشاكل.
- قرارات/ملاحظات: D-017. أول محاولة فشلت لأن اختبار الـ Trigger كان على جدول فارغ (الـ Trigger يعمل لكل صف).
- Commit: ea20bdb

### 2026-12-12 — P1-05, P1-06
- ما تم: purchases, batches, purchase_items, stock_movements (append-only logic)، View `v_batch_stock`، دوال `batchStock/productStock` في AppDatabase؛ schemaVersion=3.
- الملفات: lib/data/db/tables/inventory_tables.dart, base_columns.dart (AppendOnlyColumns), app_database.dart, test/data/inventory_tables_test.dart
- الاختبارات: CI نجح — 18 اختباراً (الرصيد = مجموع الحركات، نوع حركة غير معروف مرفوض، كمية صفرية مرفوضة).
- قرارات/ملاحظات: D-016. `Batches` يحتاج @DataClassName('Batch').
- Commit: eb9639b

### 2026-12-12 — P1-01..P1-04
- ما تم: جداول roles, permissions, role_permissions, users, products, product_barcodes, product_units, suppliers, customers؛ BaseColumns (UUID، createdAt/updatedAt/deletedAt)؛ schemaVersion=2 مع ترحيل.
- الملفات: lib/data/db/tables/{base_columns,auth_tables,catalog_tables,party_tables}.dart, app_database.dart, test/data/catalog_tables_test.dart
- الاختبارات: CI نجح — 11 اختباراً (FK مفعّل، باركود فريد، معامل الوحدة > 0).
- قرارات/ملاحظات: Drift ينسخ تعبيرات clientDefault إلى الكود المولَّد، لذا الدالة يجب أن تكون عامة (newUuid) ومستوردة في app_database.dart. تعليق ignore لـ recursive_getters.
- Commit: 2fb60f9

### 2026-12-12 — P0-03, P0-04, P0-05 (اكتمال المرحلة P0)
- ما تم: الثيم (D-012) وRTL وعنوان عربي؛ CI يعمل على كل push؛ قاعدة Drift (`AppDatabase`، جدول `app_settings`، MigrationStrategy، PRAGMA foreign_keys).
- الملفات: lib/ui/theme/*, lib/main.dart, lib/data/db/app_database.dart, test/smoke_test.dart, test/data/app_database_test.dart
- الاختبارات: CI نجح — analyze بلا مشاكل، 4 اختبارات ناجحة.
- قرارات/ملاحظات: D-015. أُزيلت sqlite3_flutter_libs (EOL؛ drift_flutter يكفي). اختبار RTL يجب أن يستخدم Directionality.of(element) لا أول Directionality في الشجرة.
- Commit: 8892361

### 2026-12-12 — P0-01, P0-02
- ما تم: هيكل مشروع Flutter، مجلد windows، الحزم (riverpod, go_router, drift, drift_flutter, path_provider, path, uuid, intl, material_ui + dev: drift_dev, build_runner, flutter_lints)، سير عمل CI وbootstrap.
- الملفات: pubspec.yaml, analysis_options.yaml, lib/main.dart, test/smoke_test.dart, windows/*, .github/workflows/{ci,bootstrap}.yml
- الاختبارات: bootstrap run نجح (analyze بلا مشاكل، flutter test ناجح).
- قرارات/ملاحظات: D-014. مشكلتان حُلّتا: widget_test المولَّد يكسر التحليل؛ استيراد material.dart متقادم في هذه النسخة.
- Commit: 8254046 + commit البوت.

### 2026-12-12 — تأسيس الوثائق
- ما تم: إنشاء CLAUDE.md وPLAN.md وDECISIONS.md وPROGRESS.md.
- الملفات: CLAUDE.md, docs/*
- الاختبارات: لا ينطبق.
- ملاحظات: الخطة مبنية على النقاش السابق (Offline-First، FEFO، حركات المخزون، الآجل، الموردون، النسخ الاحتياطي).
