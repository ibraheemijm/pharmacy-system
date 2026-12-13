# سجل التقدم (الأحدث في الأعلى)

> يُحدَّث بعد **كل** مهمة. لا تحذف مدخلات قديمة.

## NEXT — الخطوة التالية بدقة
- قيد التنفيذ: **P3-02..P3-04** (ShiftRepository، ExpenseRepository، لوحة الوردية في `lib/ui/shift/`). إن وجدت التزاماً `WIP:` فأكمله. تحقق من نتيجة CI لآخر commit قبل أي شيء.
- بعدها P4 (شاشة البيع): P4-01 هيكل الشاشة + **طبقة اختصارات مركزية** (F1..F12, Esc، ومنها F9 لإغلاق الوردية المؤجل من P3-03).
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
