# تطبيق ساعتي (الإصدار 8.5) — النسخة الشاملة الكاملة 🚀

تتضمن هذه النسخة كل المراحل حتى **8.5**:
- **الإصدار 7.5 (الخصوصية والأمان):** قفل التطبيق بالبصمة/الوجه (`local_auth`) + رمز PIN احتياطي، وتشفير **AES-256 End-to-End** لنصوص الجورنال قبل رفعها إلى Supabase.
- **الإصدار 8.0 (غرف التركيز الجماعي):** غرف بومودورو جماعية مفتوحة وخاصة مع كود مشاركة وتفاعل لحظي ومكافأة `+30 XP`.
- **الإصدار 8.5 (الصحة والمدرب الذكي المحلي):** سجل النوم والنشاط المرتبط بتركيزك اليومي + **مدرب ذكي محلي يعمل 100% بدون إنترنت** على بيانات SQLite الخاصة بك.

## التشغيل والبناء محلياً

المستودع لا يحتوى على مجلد `android/` — يتم توليده وتجهيزه بأمر واحد:

```bash
bash scripts/prepare_android.sh   # flutter create + إعداد أندرويد + flutter pub get
flutter run                        # أو: flutter build apk --release --split-per-abi
```

نفس السكربت يستخدمه ملف GitHub Actions لإصدار الـ APK.

### الاختبارات

```bash
flutter test
```

### المزامنة السحابية

نفّذ `supabase_schema.sql` في SQL Editor على Supabase. المشاريع القديمة تحتاج إلى سطر `alter table` الموجود في نهاية الملف لإضافة عمود الحذف (`deleted_at`).

### الدوري الأسبوعي (Leaderboard)

الدوري يعمل على نفس مشروع Supabase:

1. أنشئ مشروعاً مجانياً على supabase.com.
2. افتح **SQL Editor** ونفّذ محتوى `supabase_schema.sql` كاملاً (فيه جدول `saaty_leaderboard` وعمود `week_start`).
3. من **Project Settings → API** انسخ `Project URL` و `anon public key`.
4. في التطبيق: **الإعدادات → النسخ السحابي (Supabase)** → الصق الاثنين واضغط حفظ. معرّف المزامنة (`syncUserId`) يتولّد تلقائياً لكل جهاز.
5. افتح تبويب **الدوري** واضغط «تحديث الدوري الحي». كل من يستخدم نفس المشروع يظهر في نفس الدوري، والترتيب يُحسب بـ XP هذا الأسبوع (15 XP لكل تسجيل من يوم الاثنين).

ملاحظة: قبل تشغيل تسجيل الدخول بـ Clerk، لا تفعّل RLS على الجدولين. بعد ربط Clerk شغّل الجزء الأخير من `supabase_schema.sql` اللي بيفعّل RLS ويكتب السياسات.

### تسجيل الدخول بـ Clerk

1. اعمل حساب/تطبيق على clerk.com وافتح **Native applications** وفعّل **Native API**.
2. من **API keys** انسخ **Publishable key** (`pk_test_...` أو `pk_live_...`).
   - متستخدمش الـ Secret key في التطبيق.
   - في GitHub: **Settings → Secrets and variables → Actions** أضف `CLERK_PUBLISHABLE_KEY`.
3. افتح `https://dashboard.clerk.com/setup/supabase` واختار تطبيقك واضغط **Activate Supabase integration**. انسخ **Clerk domain**.
4. في Supabase: **Authentication → Sign In / Providers → Add provider → Clerk** والصق الـ Clerk domain.
5. شغّل آخر جزء من `supabase_schema.sql` في SQL Editor (بيفعّل RLS وسياسات `(select auth.jwt() ->> 'sub')`).
6. ابنِ التطبيق بـ `--dart-define=CLERK_PUBLISHABLE_KEY=pk_...` (سكربت GitHub بيعمل ده تلقائياً من الـ Secret).
7. في التطبيق: **الإعدادات → تسجيل الدخول (Clerk)** سجّل الدخول. معرّف المزامنة يتحول تلقائياً لمعرّف حساب Clerk، وبعدها اضغط **مزامنة الآن**.

المفاتيح المطلوبة: **Publishable key** للتطبيق، و**Clerk domain** لوضعه في Supabase. الـ **Secret key** مش مطلوب.

### التوقيع الرسمي و SHA-1 (Google Sign-In + Google Calendar)

1. أنشئ مفتاح التوقيع (مرة واحدة واحتفظ به):

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias saaty
```

2. اطبع SHA-1 (انسخ سطر `SHA1:`):

```bash
keytool -list -v -keystore upload-keystore.jks -alias saaty
```

3. حوّل الملف إلى Base64:

```bash
base64 -w 0 upload-keystore.jks > keystore.b64
```

4. في GitHub: **Settings → Secrets and variables → Actions** أضف:
   - `KEYSTORE_BASE64` = محتوى `keystore.b64`
   - `KEYSTORE_PASSWORD` = كلمة سر المفتاح
   - `KEY_ALIAS` = `saaty`
   - `KEY_PASSWORD` = كلمة سر المفتاح

5. في Google Cloud Console (نفس المشروع):
   - فعّل **Google Calendar API**.
   - **OAuth consent screen**: أضف بريدك كمستخدم تجريبي.
   - **Credentials → Create OAuth client ID → Android**: package name = `com.saaty.app.saaty_journal` (تأكد منه في `android/app/build.gradle.kts` بعد `prepare_android.sh`) + SHA-1 من الخطوة 2.
   - **Create OAuth client ID → Web application**: انسخ الـ Client ID وأضفه كـ GitHub Secret باسم `GOOGLE_SERVER_CLIENT_ID`.

6. للتجربة المحلية على جهازك أضف SHA-1 الخاص بمفتاح الديباج أيضاً:

```bash
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
```

7. ارفع tag مثل `v10.0.0` لبناء APK موقّع ونشره في GitHub Releases.

ملفات `android/key.properties` و `*.jks` مستثناة من git في `.gitignore`.
