# دليل إعداد Supabase (مرة واحدة)

الموقع: https://supabase.com/dashboard

1. **حساب**: سجّل بحساب GitHub أو بريدك، ثم **New project**.
   - Name: `pharmacy` · Database password: كلمة قوية (احفظها، لن نحتاجها في التطبيق) · Region: الأقرب (مثلاً Frankfurt).
   - الخطة المجانية تكفي للبداية.
2. **إنشاء الجداول**: من القائمة اليسرى **SQL Editor** → New query → الصق كامل محتوى الملف
   `supabase/migrations/0001_init.sql` من المستودع (Raw) → **Run**. يجب أن تظهر «Success».
3. **منع التسجيل العام**: **Authentication → Sign In / Providers** (أو Settings) → أوقف **Allow new users to sign up**.
4. **حسابان**: **Authentication → Users → Add user → Create new user**
   - حساب الجهاز: بريد مثل `device1@pharmacy.local` + كلمة سر قوية، وفعّل **Auto Confirm User**.
   - حساب المالك: بريدك الحقيقي + كلمة سر (للوحة لاحقاً).
5. **ربطهما بالصلاحيات**: SQL Editor → شغّل (غيّر البريدين لما أنشأته):
```sql
insert into app_members(user_id, role, label)
select id, 'device', 'جهاز الصيدلية' from auth.users where email = 'device1@pharmacy.local';
insert into app_members(user_id, role, label)
select id, 'owner', 'المالك' from auth.users where email = 'YOUR_EMAIL';
```
6. **مفاتيح الاتصال**: **Project Settings → API Keys** وانسخ:
   - **Project URL** (مثل `https://xxxx.supabase.co`)
   - **anon / publishable key** (عام بطبيعته؛ الحماية من RLS).
   - ⚠️ **لا ترسل ولا تضع `service_role` / secret key في أي مكان.**
7. أدخل في التطبيق (الإعدادات ← المزامنة): الرابط، المفتاح، بريد الجهاز وكلمة سره.
