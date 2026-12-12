# القرارات المعمارية (لا تُخالَف إلا بقرار لاحق يلغيها)

## D-001 — Offline-First
قاعدة محلية SQLite عبر Drift هي المرجع أثناء التشغيل. السحابة (Supabase/PostgreSQL) نسخة متزامنة للمتابعة. البيع لا يتوقف أبداً عند انقطاع الإنترنت.

## D-002 — المنصة
Flutter لتطبيق ويندوز (الكاشير). لوحة المالك: Flutter Web أو صفحة ويب خفيفة تقرأ من Supabase.

## D-003 — المعرّفات
كل الجداول تستخدم UUID (v4/v7) كمفتاح أساسي، مولَّداً على الجهاز، لتجنب تعارض الأرقام التسلسلية عند المزامنة.

## D-004 — المخزون يُحسب ولا يُخزَّن
رصيد كل تشغيلة = مجموع حركات `stock_movements` (موجب/سالب). لا يوجد حقل رصيد يُحدَّث مباشرة. يمكن إنشاء View أو جدول كاش يُعاد بناؤه من الحركات.

## D-005 — الحركات لا تُعدَّل
`stock_movements` و`payments` و`audit_log`: إضافة فقط. التصحيح بحركة معاكسة، لا تعديل ولا حذف.

## D-006 — النقود
أعداد صحيحة بأصغر وحدة (integer) لا double. العملة الجنيه السوداني (SDG). كل فاتورة تحفظ سعر الوحدة وقت البيع ولا يُعاد حسابها.

## D-007 — الحذف الناعم
لا حذف فعلي. كل جدول فيه `deleted_at` (nullable) و`updated_at` و`created_by`.

## D-008 — معاملة واحدة للبيع
إنشاء الفاتورة + بنودها + حركات المخزون + الدفعات داخل Transaction واحدة، حتى لا تبقى فاتورة ناقصة عند انقطاع الكهرباء.

## D-009 — FEFO
الخصم من التشغيلة الأقرب انتهاءً (غير منتهية) أولاً. التشغيلة المنتهية لا تُباع.

## D-010 — المزامنة (Outbox)
كل كتابة محلية تُسجَّل في `sync_outbox`. عملية خلفية ترفعها بالترتيب مع إعادة المحاولة، وتسحب تغييرات السحابة بـ `updated_at`. السحابة تفرض RLS.

## D-011 — النسخ الاحتياطي
نسخة محلية يومية تلقائية لملف القاعدة (مع تدوير آخر 14 نسخة) إضافة إلى المزامنة السحابية.

## D-012 — الهوية البصرية (@pharmacy_ui_style)
أخضر زمردي `#0F766E`، خلفية `#F4F7F6`، نص `#1E293B`. واجهة RTL عربية.

## D-013 — إدارة الحالة والبنية
Riverpod + طبقات: `data` (Drift/Repositories) · `domain` (قواعد العمل النقية) · `ui`. قواعد العمل (FEFO، تحويل الوحدات، حساب الوردية) دوال نقية قابلة للاختبار.

## D-014 — التحقق عبر GitHub Actions
بيئة النموذج (Claude) لا تستطيع تشغيل Flutter محلياً (تنزيل Dart SDK محجوب). لذلك كل تحقق (analyze/test/build_runner) يتم عبر GitHub Actions: ادفع الكود ثم اقرأ النتيجة بـ `gh api repos/ibraheemijm/pharmacy-system/actions/runs` (والسجلات من `.../actions/jobs/<id>/logs`). لا تعلّم مهمة `[x]` قبل نجاح CI. إن كان Flutter متاحاً محلياً في جلسة ما فاستخدمه مباشرة.
- `bootstrap.yml` (تشغيل يدوي workflow_dispatch) يولّد مجلد windows ويحل إصدارات الحزم؛ لا حاجة لإعادة تشغيله إلا عند تغيير المنصة.
- نسخة Flutter الحالية تعتبر `package:flutter/material.dart` متقادمة؛ نستخدم `package:material_ui/material_ui.dart`. التحليل بـ `--no-fatal-infos` حتى لا تُفشل تحذيرات الإهمال البناء.

## D-015 — الكود المولَّد
ملفات `*.g.dart` (Drift/build_runner) غير مُتتبَّعة في git (موجودة في .gitignore). يولّدها CI بـ `dart run build_runner build --delete-conflicting-outputs`. جداول Drift تُعرَّف كلها في `lib/data/db/` وتُسجَّل في `@DriftDatabase(tables: [...])` داخل `app_database.dart`.
- الخط: لا خط عربي مضمَّن حالياً؛ الثيم يعتمد Segoe UI/Tahoma المتوفرين في ويندوز.

## D-016 — تكلفة التشغيلة كإجمالي
التشغيلة تحفظ `costTotal` للكمية المستلمة كاملة (`qtyReceivedBase`) وليس سعر الحبة، فتكلفة أي بيع جزئي = `costTotal × الكمية ÷ qtyReceivedBase` دون فقد دقة. كل حركة مخزون تحمل `costAmount` موقّعاً، وقيمة المخزون = SUM(costAmount).
- أسعار البيع في `product_units.salePrice` (لكل وحدة). تجاوز سعر لكل تشغيلة مؤجل حتى تظهر الحاجة.
- أسماء الأصناف المولَّدة: عند غموض الجمع/المفرد استخدم `@DataClassName('...')` صراحةً (مثل Batch).

## D-017 — الجداول الدفترية ممنوعة التعديل على مستوى القاعدة
Triggers في SQLite تمنع UPDATE وDELETE على: stock_movements, payments, sales_returns(+items), customer_ledger, supplier_ledger, supplier_returns(+items), audit_log. التصحيح بحركة معاكسة فقط. (الـ Trigger يعمل لكل صف، لذا اختبره دائماً بصف موجود.)
- أرصدة العملاء/الموردين = SUM(amount) من الدفتر (`customerBalance`, `supplierBalance`)، موجب = مدين لنا / ندين له.
- الدفعات: `payments.method` ∈ {cash, bank}؛ الآجل ليس طريقة دفع بل `invoices.dueAmount` + قيد في customer_ledger.
