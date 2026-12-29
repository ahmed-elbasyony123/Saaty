# Android Home Widget Rendering Options: XML `RemoteViews` vs. Jetpack Glance & OEM Launcher Constraints

> Research ticket: [#193](https://github.com/ahmed-elbasyony123/Saaty/issues/193) · Parent map: [#191](https://github.com/ahmed-elbasyony123/Saaty/issues/191)
> Baseline repo state: `origin/main` (`pubspec.yaml` `1.9.9+33`, `home_widget: 0.6.0`, `minSdk = 23`, Flutter `3.35.7` / Dart `3.9.2`)

## Executive Recommendation

**Stay on native XML `RemoteViews` + high-craft pre-rendered raster assets (lossless/transparent WebP per mood state) + Android 12+ responsive `RemoteViews(Map<SizeF, RemoteViews>)` — do NOT adopt Jetpack Glance.**

Why:
1. **Glance still compiles to `RemoteViews`** and inherits the exact same out-of-process rendering, font, gradient, animation, bitmap IPC, and OEM launcher limits as XML `RemoteViews`. It does not unlock any visual capability that XML `RemoteViews` lacks.
2. **Real build & footprint cost for zero visual upside**: Saaty's Android project is generated dynamically by `scripts/prepare_android.sh` + `scripts/setup_android.py`, uses no Jetpack Compose anywhere, and disables R8/resource shrinking (`isMinifyEnabled = false`, `isShrinkResources = false` in `scripts/setup_android.py:296-308`). Enabling Glance authoring requires injecting the Kotlin 2.1.0 Compose Compiler Gradle plugin (`org.jetbrains.kotlin.plugin.compose`), maintaining Compose BOM/runtime dependencies, and upgrading past `home_widget: 0.6.0`'s transitive `androidx.glance:glance-appwidget:1.0.0` (which predates the CVE-2024-7254 protobuf fix in `1.1.1`).
3. **Pre-rendered WebP mascot illustrations beat `<vector>` for Duolingo-style art**: Hand-crafted / layered illustrations with soft shadows, rich lighting, and subtle gradients deliver Duolingo-level polish inside a standard `ImageView` via `setImageViewResource` — zero binder IPC bitmap cost, zero launcher `<vector>` inflation risk, and native lossless+alpha WebP support since API 18 (well below Saaty's `minSdk = 23`).
4. **Immediate repo constraint gap found**: `android_config/saaty_focus_widget.xml:14-19` and `android_config/SaatyFocusWidgetProvider.kt.tmpl:70-77` currently render `@drawable/widget_mascot_*` on the Focus widget. Per the owner's standing constraint (#191), the `ساعو` mascot belongs **only** on the Streak widget; Focus and Quick-Log widgets must be clean and mascot-free.

---

## 1. Current Repository Baseline (Primary Source Audit)

| Area | Current State | Source |
| :--- | :--- | :--- |
| Project generation | `android/` is **not** committed; generated via `flutter create . --platforms=android --org com.saaty.app` + `scripts/setup_android.py` | `scripts/prepare_android.sh:9-19`, `.github/workflows/release.yml:69,180` |
| Flutter / Gradle / Kotlin template (local verified SDK: **3.35.7**) | Gradle `8.12`, AGP `8.9.1`, Kotlin `2.1.0`, default `compileSdkVersion = 36`, `targetSdkVersion = 36`, template `minSdkVersion = 24`, `ndkVersion = "27.0.12077973"` | `E:\Apps\flutter\packages\flutter_tools\lib\src\android\gradle_utils.dart:33,41,45`, `FlutterExtension.kt:23,26,34,42` |
| CI Flutter pin | `.github/workflows/release.yml` uses `channel: 'stable'` (no version pin) for Android builds | `.github/workflows/release.yml:52-54,146-148` |
| `scripts/setup_android.py` overrides | Forces `minSdk = 23`, adds `desugar_jdk_libs:2.1.4`, sets `isMinifyEnabled = false`, `isShrinkResources = false`, disables release lint | `scripts/setup_android.py:259-325` |
| Asset copying | Only copies `android_config/widget_*.xml` into `res/drawable/` — does **not** copy `.png`/`.webp` or density-qualified `res/drawable-*` folders | `scripts/setup_android.py:24-25` |
| Resource keep rules | `tools:keep="@mipmap/ic_launcher,@drawable/*,@layout/saaty_*,@xml/saaty_*,@raw/saaty_*"` | `android_config/keep.xml:3` |
| RTL manifest flag | `android:supportsRtl="true"` is **omitted** from `<application>` (defaults to `false`) | `android_config/AndroidManifest.xml:15-21` |
| Widget metadata | All 3 `*_info.xml` files omit `targetCellWidth`, `targetCellHeight`, `previewLayout`, `previewImage`, `minResizeWidth`, `minResizeHeight`, `description` | `android_config/saaty_widget_info.xml:1-8`, `saaty_streak_widget_info.xml:1-8`, `saaty_focus_widget_info.xml:1-8` |
| Current graphics | 5 mascot `<vector>` XMLs (`25.5 KB` total: focused `4962 B`, happy `5442 B`, sad `5511 B`, sleeping `4768 B`, worried `5430 B`) + 48 stepped arc `<vector>` XMLs (`widget_arc_00..47.xml`, `39.6 KB` total) | `android_config/widget_mascot_*.xml`, `android_config/widget_arc_*.xml` |
| Fonts | `Cairo` TTF weights `300–900` are bundled under Flutter `assets/fonts/` only (not `res/font/`) | `pubspec.yaml:97-117` |
| `home_widget` plugin | Resolved `0.6.0`; declares `implementation 'androidx.glance:glance-appwidget:1.0.0'` transitively; `minSdkVersion 16`, `compileSdk 34`, Kotlin `1.9.0` in its own library build | `pubspec.lock:552-559`, `home_widget-0.6.0/android/build.gradle:5,31,37,54` |
| Standing constraint violation | Focus widget currently displays `focus_mascot` (`widget_mascot_*`) | `android_config/saaty_focus_widget.xml:14-19`, `SaatyFocusWidgetProvider.kt.tmpl:70-77` |
| Stale code comment | `saaty_widget.xml:5-7` and `SaatyHomeWidgetProvider.kt.tmpl:16-18` claim the ring is a PNG painted in Dart via `setImageViewBitmap`; actual code uses `setImageViewResource` with `widget_arc_00..47.xml` | `android_config/SaatyHomeWidgetProvider.kt.tmpl:73,105-154` |

> **Bonus dependency finding:** `home_widget` changelog reports `0.7.0+1` fixed a runtime error when starting the app from a widget on Android 15 (source: [pub.dev/packages/home_widget/changelog](https://pub.dev/packages/home_widget/changelog)). Worth tracking separately during implementation, independent of the rendering choice.

---

## 2. XML `RemoteViews` + Modern Assets

`RemoteViews` inflates and updates a view hierarchy across process boundaries inside the launcher process (`https://developer.android.com/reference/android/widget/RemoteViews`). It supports a fixed allowlist of widgets (`FrameLayout`, `LinearLayout`, `RelativeLayout`, `GridLayout`, `TextView`, `Button`, `ImageView`, `ImageButton`, `ProgressBar`, `Chronometer`, `TextClock`, plus API 31+ compound controls `CheckBox`, `RadioButton`, `RadioGroup`, `Switch`) — **no custom `View` subclasses** and **no runtime Canvas drawing** inside the layout itself.

### 2.1 Rounded Corners & `clipToOutline`
- **Android 12 (API 31+)** launchers automatically apply rounded corners to a widget root background, and expose system dimensions so widgets match the host launcher's curve (source: [Android App Widgets docs](https://developer.android.com/develop/ui/views/appwidgets)):
  - `@android:dimen/system_app_widget_background_radius` — outer container radius (guaranteed ≤ 28dp).
  - `@android:dimen/system_app_widget_inner_radius` — concentric inner radius for nested cards/containers.
- **Clipping child content**:
  - `android:clipToOutline="true"` became an XML attribute in **API 31** (Android 12). When paired with a shape background (`outlineProvider="background"`), it clips child views (e.g., edge-to-edge mascot illustration or artwork) cleanly to the rounded rectangle outline on API 31+.
  - **Pre-API 31 & programmatic caveat**: `View.setClipToOutline(boolean)` is **not** annotated with `@RemotableViewMethod` in AOSP, so you cannot reliably call `remoteViews.setBoolean(id, "setClipToOutline", true)` at runtime across Android versions — rely on XML `<shape>` drawables with `<corners>` for backgrounds (and pre-rounded/transparent raster art for foreground images) so API 23–30 and strict launchers still look crisp.
  - Because `Saaty` targets `minSdk = 23`, define fallback dimen values in `res/values/` (e.g., `24dp` / `16dp`) and override them with `@android:dimen/system_app_widget_background_radius` / `system_app_widget_inner_radius` in `res/values-v31/`.

### 2.2 Layered Backgrounds, Elevation & Shadows
- `<layer-list>` and `<shape>` XML drawables (`<gradient>`, `<solid>`, `<stroke>`, `<corners>`, `<inset>`) are native, fast, resolution-independent, and zero-IPC cost.
- `android_config/widget_bg_dark.xml` and `widget_bg_streak.xml` already use `<shape>` linear gradients with rounded corners and subtle strokes; **stacking a `<layer-list>`** (base gradient + subtle inner top highlight + border stroke) creates depth/bevel polish with zero bitmap cost.
- **Limitation**: `RemoteViews` does **not** support Compose/CSS-style dynamic drop shadows (`elevation` shadow clipping behaves inconsistently across launchers), `RenderEffect` blur/glassmorphism, or animated transitions. Any soft ambient glow behind `ساعو` or subtle 3D shading on cards should be baked directly into the background drawable or the mascot's pre-rendered WebP asset.

### 2.3 Typography & RTL Arabic
- **Custom fonts are NOT supported in `RemoteViews` `TextView`**: `android:fontFamily="@font/cairo"` and `setTypeface()` are not supported across the launcher IPC boundary because the launcher process cannot load app `res/font` assets reliably (may fall back silently to system font or throw `InflateException` on some OEM builds).
- **Available reliable text options**:
  1. System font families (`sans-serif`, `sans-serif-medium`, `sans-serif-condensed`, `monospace`) with `textStyle="bold"` and clean sizing/contrast hierarchy — best for dynamic strings, task titles, `Chronometer`, accessibility/font-scaling, and instant updates.
  2. **Pre-rendered bitmap text** *only* for rare static hero display wordmarks/numerals if Cairo branding is deemed essential — avoid for dynamic/Arabic text with changing values due to crispness, scaling, RTL shaping, and TalkBack tradeoffs.
- **RTL Arabic**:
  - `RemoteViews` respects standard bidirectional attributes (`android:layoutDirection`, `android:textDirection`, `start`/`end` margins/padding).
  - **Bug in current repo**: `android_config/AndroidManifest.xml:15-21` omits `android:supportsRtl="true"`. Without it, `start`/`end` layout mirroring defaults to LTR behavior on the application context. Adding `android:supportsRtl="true"` and using `paddingStart`/`paddingEnd` + `layout_marginStart`/`layout_marginEnd` consistently (note `saaty_streak_widget.xml:97-98` and `saaty_focus_widget.xml:8-9,81-82` still mix `paddingLeft`/`paddingRight`) fixes RTL mirroring for Arabic users.
  - Arabic numerals, plurals, and mixed RTL/LTR strings (e.g., `🔥 5 أيام`) should be wrapped with explicit directional control or cleanly separated into icon + number + label `TextView`s rather than concatenated with emojis inside a single `TextView`.

### 2.4 Progress Indicators & Live Timers
- **`ProgressBar`** (horizontal determinate bar with custom `<layer-list>` `progressDrawable`: rounded track + gradient fill) is officially supported in `RemoteViews` (`https://developer.android.com/reference/android/widget/RemoteViews`) and works reliably across launchers without 48 separate stepped XML files!
- **Circular progress rings**: `ProgressBar` with `style="?android:attr/progressBarStyleHorizontal"` can render a static ring via `<shape android:shape="ring">` + `level-list` / `rotate`, **or** a crisp pre-rendered set of stepped drawables (like Saaty's existing `widget_arc_00..47.xml` — only 39.6 KB total). For a Duolingo-style Streak widget, a horizontal progress bar, daily check dots (7-day week strip of real `ImageView`/pill views!), or subtle ring badge is far cleaner than trying to draw a 24-hour watch-face arc with 48 XMLs.
- **`Chronometer`** is officially supported in `RemoteViews` (countdown mode `setChronometerCountDown(true)` requires **API 24+**, Android 7.0 — Saaty's `SaatyFocusWidgetProvider.kt.tmpl:120` already guards with `Build.VERSION_CODES.N`). Note: `Chronometer` counts into negative values past `base` unless stopped/swapped via an alarm/update (known issue tracked in #191).
- **`TextClock`** is supported for live wall-clock display without waking the app.

### 2.5 Visual Asset Delivery Comparison (Mascot Art & Illustrations)

For Duolingo-style `ساعو` art on the **Streak widget only**:

| Strategy | Visual Richness | IPC / Memory Cost | APK Size (est. for 5–8 mood states) | OEM Launcher Reliability | Verdict |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Pre-rendered lossless/transparent WebP in `res/drawable-xxhdpi/` via `setImageViewResource`** | **Highest** — full shadows, ambient rim light, soft gradients, subtle textures, expressive character art identical to Duolingo | **Zero Binder payload** — passes only an `Int` resource ID; launcher loads directly from APK resources | Very small (~20–60 KB/asset → ~150–400 KB total; lossless/alpha WebP supported natively since API 18) | **Highest** — standard bitmap decoding in every Android launcher since 4.3 | **RECOMMENDED** |
| **Pre-rendered PNG in `res/drawable-*` via `setImageViewResource`** | Highest (identical quality to WebP) | Zero Binder payload | Larger (~2–4× larger than lossless WebP for illustrated art) | Highest | Acceptable fallback if tooling prefers PNG |
| **`<vector>` XML drawables via `setImageViewResource`** (current approach) | Low–Medium — flat geometric paths; complex radial gradients/filters/soft shadows are brittle or unsupported | Zero Binder payload | Tiny (`25.5 KB` for current 5 mascots) | **Medium** — known inflation/rendering bugs on older or heavily customized OEM launchers for complex vectors/gradients | Good **only** for tiny monochrome/simple icons (e.g., `+`, check, flame glyph), **not** hero mascot art |
| **Runtime `setImageViewBitmap`** | Highest (can paint dynamic charts/custom fonts) | **High / Dangerous** — marshals uncompressed bitmap through the shared **1 MB Binder transaction buffer** (`TransactionTooLargeException`) and counts against Android 17 (API 37) hard limit (`6 * width * height` bytes, `IllegalArgumentException` on targetSdk 37+) | Minimal APK cost | **Fragile** — crashes/silently fails when oversized or repeated in `partiallyUpdateAppWidget` / multi-bucket `Map<SizeF, RemoteViews>` | Avoid for static mascot art; reserve only for genuinely dynamic, downsampled canvases if ever needed |
| **`FileProvider` `content://` URI via `setImageViewUri`** | Highest | **Avoids Binder 1 MB buffer** (sends URI string, launcher reads file stream) | Minimal APK cost (if generated/cached dynamically) | **Medium–Low** — requires `grantUriPermission` to every `CATEGORY_HOME` package; known issues with cross-profile/work-profile widgets and stale caching across OEM launchers | Only warranted for user-specific dynamic images (e.g. rendered share cards); unnecessary for bundled mood illustrations |

**Key primary-source memory & IPC rules:**
- **1 MB shared Binder transaction buffer**: All ongoing IPC transactions in a process share a 1 MB buffer; passing large bitmaps via `RemoteViews` risks `TransactionTooLargeException` (`https://developer.android.com/reference/android/os/TransactionTooLargeException`).
- **Android 17 (API 37) hard bitmap memory limit**: `system_server` sums all image memory (`Bitmap`, `Icon.TYPE_BITMAP`, `Icon.TYPE_ADAPTIVE_BITMAP`) across **all** size/orientation buckets in `RemoteViews`; exceeding `mMaxWidgetBitmapMemory` (`~6 * width * height` bytes) logs `Slog.w` on `targetSdk <= 36` and throws `IllegalArgumentException: RemoteViews for widget update exceeds maximum bitmap memory usage` on `targetSdk >= 37` (source: [Android App Widgets docs](https://developer.android.com/develop/ui/views/appwidgets)).
- **Do NOT use `partiallyUpdateAppWidget` to swap images**: `system_server` merges partial updates into cached `RemoteViews`, retaining old bitmap allocations until a full `updateAppWidget()` call (source: [Android App Widgets docs](https://developer.android.com/develop/ui/views/appwidgets/advanced)).
- **WebP compatibility**: Lossy WebP supported since API 14; lossless + transparent (alpha) WebP supported since **API 18** (`minSdk = 23` exceeds this with room to spare; source: [Android WebP documentation](https://developer.android.com/studio/write/convert-webp)).
- **Repo note**: Because `scripts/setup_android.py:24-25` only copies `widget_*.xml`, adding WebP/PNG mascot assets requires extending that script to copy `widget_*.webp` / density folders into `res/drawable-nodpi/` or `res/drawable-xxhdpi/`.

### 2.6 Android 12+ Responsive Layouts & Picker Metadata
- **`RemoteViews(Map<SizeF, RemoteViews>)` (API 31+)**: Pass distinct XML layouts mapped to dp breakpoints (e.g., `SizeF(110f, 110f)` for 2×2 compact Streak, `SizeF(220f, 110f)` for 4×2 wide Streak). The launcher smoothly switches layouts during drag-resize with **zero** app wakeups (source: [Android flexible widget layouts](https://developer.android.com/develop/ui/views/appwidgets/layouts)).
  - Fallback on API 23–30: inspect `OPTION_APPWIDGET_MIN_WIDTH` / `MIN_HEIGHT` in `onUpdate` and `onAppWidgetOptionsChanged` and pick the matching layout manually.
- **`android:targetCellWidth` / `android:targetCellHeight` (API 31+)**: Grid-cell default sizing (takes precedence over `minWidth`/`minHeight` on Android 12+ launchers while keeping `minWidth`/`minHeight` for API 23–30; source: [Android App Widgets docs](https://developer.android.com/develop/ui/views/appwidgets)).
- **`android:previewLayout` (API 31+)**: Live scalable XML layout in the widget picker that adapts to system theme, dark mode, and locale (prefer over static `previewImage`, though pairing `previewImage` covers API 23–30 pickers). Android 15+ also adds `AppWidgetManager.setWidgetPreview()` for generated runtime previews.
- **`android:updatePeriodMillis`**: Minimum enforced floor is `1800000` (30 minutes); lower values are clamped upward by Android.

---

## 3. Jetpack Glance (Compose for AppWidgets) Evaluation

### 3.1 Does Glance Escape `RemoteViews` Limitations?
**No.** Official Android documentation confirms Glance translates its Compose-like tree into standard `RemoteViews` for out-of-process launcher rendering (`https://developer.android.com/jetpack/androidx/releases/glance`, `https://developer.android.com/reference/android/widget/RemoteViews`):
- **Fonts**: `androidx.glance.text.FontFamily` only accepts built-in constants (`SansSerif`, `Serif`, `Monospace`, `Cursive`) or a **system** font family name string (from `/system/etc/fonts.xml`) — **not** `res/font/cairo.ttf` (see [Issue 274179837](https://issuetracker.google.com/issues/274179837)).
- **Gradients**: No Compose `Brush.linearGradient` / `radialGradient` modifiers exist in Glance; you still have to supply XML `<shape>` drawables or pre-rendered bitmaps.
- **Animations**: Completely unsupported (no `animate*AsState`, transitions, or frame-by-frame motion).
- **Custom Canvas / Shapes**: Unsupported inside Glance trees; same `ImageView` resource / bitmap / URI rules apply (`androidx.glance.ImageProvider(resId | bitmap)` and `androidx.glance.appwidget.ImageProvider(uri)`).
- **Binder IPC / Memory**: Identical 1 MB Binder buffer and Android 17 bitmap memory limits. Worse, `SizeMode.Responsive` / `SizeMode.Exact` re-invokes `provideContent` per size bucket — decoding a bitmap inside `provideContent` multiplies memory usage across buckets unless explicitly hoisted into `provideGlance`.
- **OEM launcher quirks still apply**: Real bugs are tracked directly on Google's Issue Tracker for Glance on Honor ([Issue 335937242](https://issuetracker.google.com/issues/335937242): incorrect size with `SizeMode.Exact`), Xiaomi/MIUI ([Issue 311424390](https://issuetracker.google.com/issues/311424390): `requestPinGlanceAppWidget` issues), and Samsung OneUI / MIUI ([Issue 272310200](https://issuetracker.google.com/issues/272310200): infinite launcher crash loop when `GlanceModifier.height` is misconfigured inside `LazyColumn`).

### 3.2 Compatibility with Saaty's Build (`scripts/setup_android.py` & Flutter 3.35.7)
- **Flutter 3.35.7 Android template defaults** (verified locally):
  - Gradle `8.12`, AGP `8.9.1`, Kotlin `2.1.0`, `compileSdk = 36`, `targetSdk = 36` (`gradle_utils.dart:33,41,45`, `FlutterExtension.kt:23,34`).
  - `scripts/setup_android.py:259-262` pins `minSdk = 23`.
- **Jetpack Glance versions & requirements** ([Glance release notes](https://developer.android.com/jetpack/androidx/releases/glance)):
  - `1.1.1` (Oct 16, 2024): `minSdk 21`, `compileSdk 35`, patches **CVE-2024-7254** (protobuf `4.28.2`).
  - `1.2.0` (Aug 26, 2026): raises `minSdk` from `21` to **`23`** (matches Saaty's `minSdk = 23`, zero headroom if lowered). Adds unit testing library and `runComposition` API.
- **Kotlin 2.1.0 Compose Compiler requirement**: Since Kotlin 2.0.0, Compose requires applying the `org.jetbrains.kotlin.plugin.compose` Gradle plugin matching the Kotlin version (`2.1.0`) — **not** the legacy `kotlinCompilerExtensionVersion` DSL. Because `android/` is wiped/regenerated by `flutter create` in CI, `scripts/setup_android.py` would have to regex-patch both `android/settings.gradle.kts` and `android/app/build.gradle.kts` cleanly on every Flutter upgrade (brittle when `.github/workflows/release.yml:146-148` tracks unpinned `channel: 'stable'`, which can bump Kotlin versions silently!).
- **`home_widget: 0.6.0` friction**:
  - `home_widget-0.6.0/android/build.gradle:54` already pulls `androidx.glance:glance-appwidget:1.0.0` transitively (pre-CVE-2024-7254 fix!).
  - `HomeWidgetGlanceWidgetReceiver.kt:13-28` wraps `onUpdate` in `runBlocking`, does **not** include the empty-`appWidgetIds` fallback that Saaty needed for Honor's card manager, and `HomeWidgetGlanceState.kt:19-21` defines `getLocation()` returning `Environment.getDataDirectory()` with a pass-through `updateData()`.

### 3.3 APK Size & Build Overhead
- Because `scripts/setup_android.py:296-308` sets **`isMinifyEnabled = false`** and **`isShrinkResources = false`** on release builds (to protect Gson / `flutter_local_notifications` / `home_widget` reflection), **no R8 tree-shaking happens**.
- Even though `home_widget: 0.6.0` already brings `androidx.glance:glance-appwidget:1.0.0` (plus `compose-runtime`, `datastore`, `glance-appwidget-external-protobuf`), actively using Glance + upgrading to `1.1.1`/`1.2.0` + adding `glance-material3` would:
  - Avoid any *additional* Compose runtime shock on top of what `home_widget` already pulls, **but**
  - Add Compose compiler plugin transform overhead to every Kotlin compile (including PR checks in `.github/workflows/release.yml:71`),
  - Keep ~1.5–2.5+ MB of unshrunk Compose/Glance/DataStore/Protobuf bytecode in the APK as long as R8 stays disabled. (Long-term bonus: migrating off `home_widget`'s Glance dependency or enabling R8 would actually *shrink* the APK.)

### 3.4 Verdict on Glance
Glance offers nicer Kotlin DSL ergonomics for native Android teams already running Jetpack Compose with R8 enabled. In Saaty — a Flutter app with 3 focused widgets, regenerated `android/` Gradle files, unpinned CI `stable` Flutter channel, disabled R8, and an owner priority of **visual craft + live reliability** — Glance adds Gradle fragility and zero visual upside over XML `RemoteViews` + `RemoteViews(Map<SizeF, RemoteViews>)` + WebP assets.

---

## 4. Known OEM Launcher Pitfalls

| Pitfall | Honor / MagicOS | Xiaomi / MIUI / HyperOS | Samsung OneUI | Mitigation for Saaty |
| :--- | :--- | :--- | :--- | :--- |
| **`<vector>` drawables** | Complex vectors / gradients may inflate incorrectly or fail in card manager / remote contexts | Aggressive rendering quirks can mis-tint or drop XML `<vector>` assets in `RemoteViews` | Generally more faithful on modern OneUI, but complex vector filters/gradients still risk inconsistency | Use **lossless/transparent WebP** in `res/drawable-xxhdpi/` for `ساعو` art and complex visuals; limit `<vector>` to simple flat monochrome glyphs (or rasterize those too if testing shows glitches) |
| **Custom fonts (`res/font`, `fontFamily`)** | Launcher themes override system typefaces; custom fonts can fall back or fail inflation | System font theming actively overrides defaults; custom `res/font` can trigger inflation issues | Ignores app `res/font` in `RemoteViews` or falls back to OneUI system font | Use only system families (`sans-serif`, `sans-serif-medium`, `monospace`) with strong weight/size hierarchy; never reference `@font/cairo` in widget XML |
| **Transparency, gradients & shadows** | Custom card wrappers may alter alpha/contrast; verify gradient readability on both light & dark wallpapers | Launcher dark mode / wallpaper tinting can darken or wash out translucent shapes | OneUI may add subtle frame padding or force rounded container mask around transparent roots | Use explicit opaque or high-opacity `<shape>` gradient fills with crisp inner strokes (`1dp`–`1.5dp`) and verify on real hardware in both Light and Dark themes |
| **Rounded clipping (`clipToOutline`)** | MagicOS card manager may apply its own outer corner radius or ignore child outlines on older builds | HyperOS/MIUI launchers wrap widgets in OEM card frames with fixed radii | OneUI applies launcher-controlled widget corner radii (API 31+ `system_app_widget_background_radius` respected on modern builds) | Use `<corners android:radius="@dimen/saaty_widget_bg_radius"/>` (`@android:dimen/system_app_widget_background_radius` on v31+, `24dp` fallback) + generous internal padding (`12–16dp`) so nothing critical touches the corner mask; pre-round raster artwork if edge-bleeding |
| **Bitmap delivery (`setImageViewBitmap` / `FileProvider` URI)** | Vulnerable to Binder limits and background kill policies if regenerating bitmaps frequently | Aggressive memory/permission policies; stale caching and background broadcast throttling are common | Standard Android limits apply; multi-bucket duplication risks Android 17 `mMaxWidgetBitmapMemory` | Prefer **`setImageViewResource`** pointing to APK-bundled WebP drawables (zero Binder copy, zero URI permission grants, zero cache staleness) |
| **`getAppWidgetIds` & pinning/sizing** | Known in Saaty (`SaatyHomeWidgetProvider.kt.tmpl:42-49`): MagicOS card manager can pass/return empty `appWidgetIds` while live cards exist; Glance `SizeMode.Exact` sizing bug reported ([Issue 335937242](https://issuetracker.google.com/issues/335937242)) | `requestPinGlanceAppWidget` issues ([Issue 311424390](https://issuetracker.google.com/issues/311424390)); aggressive battery saver kills background broadcasts unless exempted; Glance `LazyColumn` crash loop ([Issue 272310200](https://issuetracker.google.com/issues/272310200)) | Glance `LazyColumn` crash loop reproduced on OneUI/Android 13 ([Issue 272310200](https://issuetracker.google.com/issues/272310200)) | Always fall back to `appWidgetManager.getAppWidgetIds(ComponentName(...))` when `appWidgetIds.isEmpty()`; verify real-device behavior on hardware (owner's device endpoint in #191); log caught exceptions instead of silent `catch (_: Exception) {}` |

---

## 5. Concrete Implications for Saaty's Next Design Tickets (#196+)

1. **Rendering stack lock candidate**: Native XML `RemoteViews` + `RemoteViews(Map<SizeF, RemoteViews>)` (API 31+, `onAppWidgetOptionsChanged` fallback for API 23–30) + bundled lossless/transparent **WebP** illustrations for `ساعو` mood states (Streak widget **only**) + `<shape>`/`<layer-list>` backgrounds + `ProgressBar` / `Chronometer`.
2. **Mascot constraint enforcement**: Remove `focus_mascot` from `android_config/saaty_focus_widget.xml` and `SaatyFocusWidgetProvider.kt.tmpl`. Reserve `ساعو` WebP assets exclusively for `SaatyStreakWidgetProvider`. Keep Focus and Quick-Log widgets clean, high-contrast, and mascot-free.
3. **Required plumbing tweaks in `scripts/setup_android.py` & `android_config/`**:
   - Extend `scripts/setup_android.py:24-25` to copy `.webp`/`.png` assets (and `res/values-v31/` dimens if added) into `android/app/src/main/res/`.
   - Add `android:supportsRtl="true"` to `android_config/AndroidManifest.xml:15-21` and replace `paddingLeft`/`paddingRight` with `paddingStart`/`paddingEnd` in widget XMLs.
   - Add `targetCellWidth`, `targetCellHeight`, `minResizeWidth`, `minResizeHeight`, `previewLayout`, `previewImage`, and `description` to all three `*_info.xml` files.
   - Keep `tools:keep` in `android_config/keep.xml` covering any new `drawable-*` and `values-v31` resources.
   - Remove silent `catch (_: Exception) {}` blocks so inflation/update failures are visible in logcat/Sentry on OEM devices.
4. **Upgrade watch item**: Consider bumping `home_widget` from `0.6.0` to `>=0.7.0+1` (fixes Android 15 launch crash per [changelog](https://pub.dev/packages/home_widget/changelog)) during implementation — separate from rendering stack choice. Note `home_widget: 0.6.0` also transitively pins `androidx.glance:glance-appwidget:1.0.0` (predating CVE-2024-7254 fix in `1.1.1`).

---

## Primary Sources

- **Android Developers — `RemoteViews` API Reference**: https://developer.android.com/reference/android/widget/RemoteViews
- **Android Developers — `TransactionTooLargeException` API Reference**: https://developer.android.com/reference/android/os/TransactionTooLargeException
- **Android Developers — App Widgets Overview (rounded corners, sizing, image memory limits)**: https://developer.android.com/develop/ui/views/appwidgets
- **Android Developers — Flexible Widget Layouts (`RemoteViews(Map<SizeF, RemoteViews>)`, `targetCellWidth`/`Height`)**: https://developer.android.com/develop/ui/views/appwidgets/layouts
- **Android Developers — Advanced App Widgets (`updatePeriodMillis`, `partiallyUpdateAppWidget` image warning)**: https://developer.android.com/develop/ui/views/appwidgets/advanced
- **Android Developers — Enhance Your Widget (`previewLayout`, dynamic colors, rounded corners)**: https://developer.android.com/develop/ui/views/appwidgets/enhance
- **Android Developers — Convert images to WebP (lossy API 14+, lossless/alpha API 18+)**: https://developer.android.com/studio/write/convert-webp
- **Android Developers — Jetpack Glance Releases (`1.1.1`, `1.2.0`, `minSdk`, CVE-2024-7254)**: https://developer.android.com/jetpack/androidx/releases/glance
- **Google Issue Tracker — Glance `FontFamily` support (system font names only)**: https://issuetracker.google.com/issues/274179837
- **Google Issue Tracker — Honor incorrect size with `SizeMode.Exact`**: https://issuetracker.google.com/issues/335937242
- **Google Issue Tracker — Xiaomi/Redmi MIUI `requestPinGlanceAppWidget` issues**: https://issuetracker.google.com/issues/311424390
- **Google Issue Tracker — Samsung OneUI / MIUI launcher crash loop with Glance `LazyColumn`**: https://issuetracker.google.com/issues/272310200
- **`home_widget` changelog (`0.6.0`, `0.7.0+1`, `0.8.0`)**: https://pub.dev/packages/home_widget/changelog
- **Local repository files inspected**:
  - `scripts/setup_android.py` (lines 24–25, 259–325)
  - `scripts/prepare_android.sh` (lines 9–19)
  - `.github/workflows/release.yml` (lines 52–54, 69, 71, 146–148, 180)
  - `pubspec.yaml` (lines 97–117) & `pubspec.lock` (lines 552–559)
  - `android_config/AndroidManifest.xml` (lines 15–21)
  - `android_config/keep.xml` (line 3)
  - `android_config/saaty_widget.xml`, `saaty_streak_widget.xml`, `saaty_focus_widget.xml`
  - `android_config/saaty_widget_info.xml`, `saaty_streak_widget_info.xml`, `saaty_focus_widget_info.xml`
  - `android_config/SaatyHomeWidgetProvider.kt.tmpl`, `SaatyStreakWidgetProvider.kt.tmpl`, `SaatyFocusWidgetProvider.kt.tmpl`
  - `android_config/widget_bg_dark.xml`, `widget_bg_streak.xml`, `widget_btn_pill.xml`, `widget_mascot_*.xml`, `widget_arc_*.xml`
  - `lib/services/widget_service.dart`, `lib/services/widget_face.dart`
- **Local SDK & plugin source inspected**:
  - Flutter `3.35.7`: `E:\Apps\flutter\packages\flutter_tools\lib\src\android\gradle_utils.dart` (lines 33, 41, 45)
  - Flutter `3.35.7`: `E:\Apps\flutter\packages\flutter_tools\gradle\src\main\kotlin\FlutterExtension.kt` (lines 23, 26, 34, 42)
  - `home_widget-0.6.0`: `android/build.gradle` (lines 5, 31, 37, 54), `HomeWidgetGlanceWidgetReceiver.kt`, `HomeWidgetGlanceState.kt`, `HomeWidgetPlugin.kt`
