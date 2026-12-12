# سجل التقدم (الأحدث في الأعلى)

> يُحدَّث بعد **كل** مهمة. لا تحذف مدخلات قديمة.

## NEXT — الخطوة التالية بدقة
- المهمة: **P0-03** الثيم @pharmacy_ui_style (ألوان D-012) + RTL + خط عربي (Cairo/Tajawal عبر assets أو google_fonts غير متاح offline، فاستخدم خطاً محلياً في assets/fonts).
- ثم P0-04 (CI يعمل فعلاً؛ تحقق من أول تشغيل ناجح على push عادي ثم علّمها) ثم P0-05 (Drift + Migrations، وأزل sqlite3_flutter_libs من pubspec).
- ملاحظات: الكود يُتحقق منه عبر GitHub Actions فقط (D-014). بعد push انتظر نتيجة CI.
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
