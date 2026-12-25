# تطبيق ساعتي (Saaty) — أندرويد وويندوز ⏱️🚀

تطبيق إنتاجية وتتبع وقت يومي لـ **Android** و**Windows Desktop** (Flutter)، يجمع بين **مؤقت بومودورو مرن متزامن عبر الأجهزة**، **يوميات المتابعة الدورية**، **سلاسل التزام تحفيزية بشخصية "ساعو"**، **غرف تركيز جماعية**، **مزامنة سحابية مشفّرة**، و**مدرب ذكي محلي يعمل بدون إنترنت**.

---

## ✨ أبرز المزايا الجديدة في الإصدار 1.5.0

- **شخصية "ساعو" V2 المتحركة بالكامل (Rigged Vector 60fps):** تصميم Vector مسطّح مستوحى من أسلوب Duolingo بحركة كاملة (رمش الجفون، تتبع البؤبؤ، دوران العقارب، رنين الجرسين الذهبيين، حركة الأذرع والأرجل، والتفاعل عند اللمس).
- **4 مشاهد سينمائية تفاعلية (Cutscenes):**
  1. 🔥 **إشعال السلسلة اليومية** عند أول إنجاز في اليوم.
  2. 🍅 **إنهاء جلسة بومودورو** مع رفع الفيزور وتقدّم الدورة والهدف.
  3. 🛠️ **إصلاح السلسلة (إرجاع الزمن)** بعقارب تدور للخلف وموجة زمن ذهبية.
  4. 🎁 **فتح صندوق الكنز** مع انفجار العملات ونزول التاج الملكي.
  *(يمكن معاينة المشاهد الـ 4 وأصواتها في أي وقت من الإعدادات أو شاشة السلسلة).*
- **محرك أصوات متعدد الطبقات (Polyphonic WAV):** أصوات مصمّمة خصيصاً وتعمل 100% بدون إنترنت لبدء التركيز، تكتكة آخر 3 ثواني، إنهاء الجلسة، بداية الراحة، انتهاء الراحة، إنهاء الدورة الكاملة، وكل مشهد سينمائي — مع اهتزازات لمسية (Haptics) محسّنة.
- **بومودورو مرن بدورات قابلة للتخصيص:** الافتراضي **50 دقيقة تركيز / 5 دقائق راحة** مع إمكانية تحديد **عدد جلسات البومودورو في الدورة (1 إلى 8 جلسات، مثل 4 جلسات بينهم 3 راحة)** ومؤشر نقطي للجولات، مع رسالة تأكيد قبل إلغاء أي جلسة جارية.
- **الوضع الصارم (Strict Mode) يفك تلقائياً وقت الراحة:** قفل الشاشة وكشف مغادرة التطبيق وقلب الهاتف يعملون أثناء التركيز فقط، ويفك تلقائياً بالكامل عند دخول الراحة ثم يعود تلقائياً في الجولة التالية.
- **ودجت أندرويد (Home Widgets) بتصميم عصري جديد:** 3 ودجت (المتابعة اليومية، التركيز، والسلسلة) مدمج بها **ساعو V2 كـ Vector عالي الدقة** بـ 3 تعبيرات وبطاقات زجاجية داكنة/دافئة.
- **إصلاح السلسلة المجاني شهرياً + تذكير مسائي:** إصلاح مجاني واحد شهرياً إذا فاتك يوم أمس، وتذكير هادئ الساعة 9 مساءً إذا كانت سلسلتك في خطر.
- **كتم ذكي لإشعارات المتابعة (Check-in):** لا تصلك إشعارات Check-in أثناء فتح التطبيق (بما يشمل أول 65 دقيقة عند التشغيل) أو أثناء تشغيل بومودورو.
- **روابط دعوة مباشرة لغرف التركيز:** شارك رابط `saaty://room/<code>` ليفتح الغرفة وينضم مباشرة.
- **فحص التحديثات داخل التطبيق:** يتحقق تلقائياً من آخر إصدار على GitHub Releases (كل 24 ساعة أو يدوياً من الإعدادات).
- **خدمة أمامية اختيارية لمؤقت البومودورو:** لإبقاء المؤقت حياً في الخلفية حتى مع وضع توفير البطارية.
- **جولة تعريفية شاملة (8 خطوات)** + **مهام يومية متوافقة مع فترة التذكير الخاصة بك** + **دعم اختياري لتقارير الأعطال عبر Sentry (`^9.30.2`)**.

### المزايا الأساسية السابقة
- **الخصوصية والأمان:** قفل التطبيق بالبصمة/الوجه (`local_auth`) + رمز PIN احتياطي، وتشفير **AES-256 End-to-End** لنصوص الجورنال قبل رفعها إلى Supabase.
- **غرف التركيز الجماعي:** غرف بومودورو مفتوحة وخاصة مع كود مشاركة ومكافأة `+30 XP`.
- **الصحة والمدرب الذكي المحلي:** سجل النوم والنشاط المرتبط بتركيزك اليومي مع تحليل محلي 100% على SQLite.

---

## 🛠️ التشغيل والبناء محلياً

المستودع لا يحتوي على مجلد `android/` — يتم توليده وتجهيزه بأمر واحد:

```bash
bash scripts/prepare_android.sh   # flutter create + إعداد أندرويد + flutter pub get
flutter run                        # أو: flutter build apk --release --split-per-abi
```

نفس السكربت يستخدمه ملف GitHub Actions (`.github/workflows/release.yml`) لإصدار التطبيق.

### تشغيل الاختبارات

```bash
flutter test
```

---

## ☁️ المزامنة السحابية والدوري الأسبوعي (Supabase)

1. أنشئ مشروعاً مجانياً على [supabase.com](https://supabase.com).
2. افتح **SQL Editor** ونفّذ محتوى `supabase/migrations/20261223000000_base_schema.sql` كاملاً (يشمل جدول `saaty_leaderboard` وعمود `week_start` وعمود `deleted_at` للمشاريع القديمة).
3. من **Project Settings → API** انسخ `Project URL` و`anon public key`.
4. في التطبيق: **الإعدادات → النسخ السحابي (Supabase)** → الصق البيانات واضغط حفظ.
5. افتح تبويب **الدوري** واضغط «تحديث الدوري الحي» لعرض ترتيب الأسبوع.

> ملاحظة: قبل ربط تسجيل الدخول بـ Clerk، لا تفعّل RLS على الجداول. بعد ربط Clerk شغّل الجزء الأخير من `supabase/migrations/20261223000000_base_schema.sql` لتفعيل RLS والسياسات.

---

## 🔐 تسجيل الدخول بـ Clerk

1. أنشئ تطبيقاً على [clerk.com](https://clerk.com) وافتح **Native applications** وفعّل **Native API**.
2. من **API keys** انسخ **Publishable key** (`pk_test_...` أو `pk_live_...`) — لا تستخدم الـ Secret key في التطبيق.
3. في GitHub: **Settings → Secrets and variables → Actions** أضف `CLERK_PUBLISHABLE_KEY`.
4. من `https://dashboard.clerk.com/setup/supabase` فعّل **Supabase integration** وانسخ **Clerk domain**.
5. في Supabase: **Authentication → Sign In / Providers → Add provider → Clerk** والصق الـ Clerk domain، ثم شغّل جزء RLS في `supabase/migrations/20261223000000_base_schema.sql`.
6. ابنِ التطبيق بـ `--dart-define=CLERK_PUBLISHABLE_KEY=pk_...` (يتم تمريره تلقائياً في GitHub Actions).

---

## 🔑 التوقيع الرسمي و GitHub Actions Secrets

### 1) إنشاء مفتاح التوقيع واستخراج SHA-1 (لمرة واحدة)

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias saaty
keytool -list -v -keystore upload-keystore.jks -alias saaty
base64 -w 0 upload-keystore.jks > keystore.b64
```

### 2) إعداد GitHub Secrets (`Settings → Secrets and variables → Actions`)

| Secret | الوصف | الحالة |
| --- | --- | --- |
| `KEYSTORE_BASE64` | محتوى ملف `keystore.b64` | مطلوب |
| `KEYSTORE_PASSWORD` | كلمة سر الـ Keystore | مطلوب |
| `KEY_ALIAS` | اسم الـ Alias (مثلاً `saaty`) | مطلوب |
| `KEY_PASSWORD` | كلمة سر المفتاح | مطلوب |
| `GOOGLE_SERVER_CLIENT_ID` | Web Client ID من Google Cloud | مطلوب |
| `CLERK_PUBLISHABLE_KEY` | Publishable key من Clerk | مطلوب |
| `SUPABASE_URL` | رابط مشروع Supabase | اختياري (يوجد افتراضي) |
| `SUPABASE_ANON_KEY` | مفتاح Supabase العام | اختياري (يوجد افتراضي) |
| `SENTRY_DSN` | رابط DSN لتقارير الأعطال (`https://<key>@o<org>.ingest.sentry.io/<id>`) | اختياري |

### 3) Google Sign-In و Google Calendar
في Google Cloud Console:
- فعّل **Google Calendar API** وأضف بريدك في **OAuth consent screen**.
- أنشئ **OAuth Client ID (Android)** باسم الحزمة `com.saaty.app.saaty_journal` + قيمة `SHA-1` من الخطوة السابقة.
- أنشئ **OAuth Client ID (Web application)** وأضف الـ Client ID في Secret باسم `GOOGLE_SERVER_CLIENT_ID`.

### 4) نشر إصدار رسمي (GitHub Release)

```bash
git tag v1.7.1
git push origin v1.7.1
```

يقوم GitHub Actions تلقائياً بتشغيل الاختبارات وبناء ونشر:
- `Saaty-Android-arm64.apk` (للأجهزة الحديثة 64-bit)
- `Saaty-Android-armv7.apk` (للأجهزة الأقدم 32-bit)
- `Saaty-Windows-Setup.exe` (مثبّت Windows)
- `Saaty-Windows-Portable.zip` (النسخة المحمولة لـ Windows)

> ملفات `android/key.properties` و`*.jks` مستثناة تلقائياً من git في `.gitignore`.
