# سجل التقدم (الأحدث في الأعلى)

> يُحدَّث بعد **كل** مهمة. لا تحذف مدخلات قديمة.

## NEXT — الخطوة التالية بدقة
- المراحل P0..P3 مكتملة (98 اختباراً). ابدأ **P4-01** هيكل شاشة البيع:
  1. حوّل `lib/ui/home/home_shell.dart` إلى هيكل بشريط تنقّل جانبي (NavigationRail): «البيع» (شاشة POS الجديدة) و«الوردية» (`ShiftPanel` الحالي). أخفِ ما لا يملك المستخدم صلاحيته.
  2. شاشة `lib/ui/pos/pos_screen.dart`: لا تعمل بلا وردية مفتوحة (`currentShiftProvider`)؛ إن لم توجد اعرض بطاقة «افتح وردية أولاً» تنقل لتبويب الوردية. فيها شريط بحث بتركيز تلقائي، سلة فارغة، ولوحة الإجمالي.
  3. **طبقة اختصارات مركزية** `lib/ui/shortcuts/app_shortcuts.dart`: Intents + `Shortcuts`/`Actions` على مستوى HomeShell لـ F1 دليل، F2 بدائل، F3/Tab تبديل الوحدة، F4 تعليق، F8 دفع، **F9 إغلاق الوردية** (مؤجل من P3-03؛ يستدعي نفس تدفق الإغلاق، فانقل `_closeShift` من ShiftPanel إلى دالة/مزوّد قابل لإعادة الاستخدام)، F12 كاش سريع، Esc يعيد التركيز لشريط البحث. اختبرها بـ `tester.sendKeyEvent` بعد إعطاء التركيز صراحةً (FocusNode.requestFocus) ولا تعتمد على autofocus.
  4. اختبارات واجهة تتبع نمط `test/ui/shift_flow_test.dart` (استخدم `test/ui/test_helpers.dart`: settle/pumpApp/tapKey/enterKey، والعناصر بـ Key).
- ثم P4-02 البحث (باركود/اسم/مادة فعالة) عبر `ProductRepository`، P4-03 السلة، P4-04 البدائل، P4-05 التعليق (+ إلغاء المعلّقة ليسمح بإغلاق الوردية)، P4-06 الدفع، **P4-07 حفظ البيع في معاملة واحدة** (`SalesRepository.completeSale` يستخدم `requireOpenShift` و`allocateFefo` و`costOfIssue` و`computeInvoice`؛ ترقيم الفواتير فريد وبادئة جهاز لتفادي التعارض عند تعدد الأجهزة)، P4-08 المرتجعات، P4-09 الطباعة.
- ملاحظة: لا توجد بيانات منتجات بعد؛ P5-01 (إدارة الأصناف) مطلوب عملياً قبل تجربة البيع. يمكن تقديم نسخة مبسطة منه (إضافة صنف + تشغيلة) قبل P4-02 إن لزم للاختبار اليدوي، ودوّن ذلك في السجل.
- أخطاء/عوائق معلّقة: لا شيء.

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
