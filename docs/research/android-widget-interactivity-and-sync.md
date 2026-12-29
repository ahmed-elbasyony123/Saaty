# Interactive Controls and Reliable Background Updates for Flutter Android Widgets

> Research note for Wayfinder ticket [#194](https://github.com/ahmed-elbasyony123/Saaty/issues/194) (parent map: [#191](https://github.com/ahmed-elbasyony123/Saaty/issues/191)).
> Grounded strictly in official Android documentation, AOSP source, `home_widget 0.6.0` and `app_links 6.4.1` plugin source in the pub cache, and Saaty's current codebase on `origin/main`.

---

## Executive Summary

| Area | Recommended Approach | Key Constraint / Finding |
| --- | --- | --- |
| **1. Live Pomodoro controls from widget (without opening app)** | **Hybrid: Native Kotlin action execution + ordered event log reconciled by Flutter (single writer)** | Tapping an app widget `PendingIntent` is an **explicit Android 12+ exemption** for starting a foreground service from the background. `home_widget 0.6.0`'s headless Dart path uses deprecated `JobIntentService`, returns from `onHandleWork()` before async Dart finishes, and risks SQLCipher/Supabase races against the main isolate. |
| **2. Countdown & overtime accuracy on `RemoteViews` `Chronometer`** | **Recompute `elapsedRealtime` base on every update + `AlarmManager` boundary swap at `endMs` + manifest recovery receiver** | AOSP `Chronometer` keeps ticking **negative** (`−MM:SS`) once `elapsedRealtime() > base` in countdown mode. Schedule an `AlarmManager` one-shot at `endMs` to freeze/swap to `00:00` (honoring #154/#166) or opt-in overtime count-up (`format = "+%s"`, `countDown = false`). Recover across `BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`, and `MY_PACKAGE_REPLACED`. |
| **3. Background updates, midnight rollover, OEM quirks, errors & deep links** | **Self-rescheduling midnight `AlarmManager` + Kotlin-side clock math + `SharedPreferences` error ring buffer + single-gate `AppDeepLinkRouter`** | `ACTION_DATE_CHANGED` is **not** exempt from Android 8+ implicit broadcast limits. `SaatyHomeWidgetProvider` currently reads a stale Dart-written `saaty_face_step`. All Kotlin providers silently swallow exceptions. `AppDeepLinkRouter` drops `saaty://checkin`, while `app_links` + `HomeWidget` create a **triple-delivery hazard** on cold start for `saaty://focus/start` and bypass the PIN lock gate. |

---

## Baseline: Current Saaty Architecture & Verified Gaps

Before evaluating options, inspection of the current repository and installed plugins surfaced these exact baseline facts:

- **Android generation pipeline:** `android/` is generated at build time by `scripts/prepare_android.sh` + `scripts/setup_android.py` from `android_config/`. `scripts/setup_android.py:290` pins `minSdk = 23` and disables R8 shrinking (`isMinifyEnabled = false`, `scripts/setup_android.py:331`). `AndroidManifest.xml` declares `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE`, `SCHEDULE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`, and `POST_NOTIFICATIONS` (`android_config/AndroidManifest.xml:7-12`).
- **Three display-only widgets:** All three `*_info.xml` files set `android:updatePeriodMillis="1800000"` (30 minutes, the platform floor) (`android_config/saaty_focus_widget_info.xml:5`, `android_config/saaty_widget_info.xml:5`, `android_config/saaty_streak_widget_info.xml:5`). `FocusWidgetState` documents the focus widget as display-only (`lib/services/focus_widget_state.dart:6-10`).
- **Single-writer session & encryption:**
  - Android SQLite is AES-256 encrypted via `sqflite_sqlcipher` with its key stored in `flutter_secure_storage` (`lib/services/database_encryption.dart:50-67`, `170-214`; `lib/services/database_service.dart:400-408`).
  - `StreakService.minStreakSessionMinutes = 25` gates both streak days **and** XP (`lib/services/streak_service.dart:69`, `205`): sessions under 25 minutes record a row with `0` XP and do not extend the streak.
  - Cross-device ownership uses a CAS lease on `public.saaty_active_pomodoro` with 15s heartbeats and 90s stale threshold (`lib/services/active_session_service.dart:41-42`, `515`), authenticated via rotating Clerk JWTs (`lib/services/active_session_service.dart:639-643`).
- **Verified bugs in current code & plugins:**
  1. `SaatyTimerForegroundService.kt.tmpl:321` builds notification action `PendingIntent`s with `PendingIntent.getService(...)`, not `PendingIntent.getForegroundService(...)` or `PendingIntent.getBroadcast(...)`. If the service is stopped/killed, `getService` fails under Android 8+ background limits.
  2. `SaatyTimerForegroundService.kt.tmpl:197-208` persists only **one** JSON object under `flutter.saaty_fgs_timer_action`, overwriting earlier actions if multiple taps occur while Flutter is away (losing intermediate pause counts/durations needed by `FocusTelemetryRecorder`).
  3. `SaatyFocusWidgetProvider.kt.tmpl:130-131` starts a countdown `Chronometer` with no `endMs` alarm or boundary check, so it ticks negative if the app dies.
  4. `SaatyHomeWidgetProvider.kt.tmpl:86-90` reads `saaty_face_step` from `HomeWidgetPreferences` (written only by Dart in `lib/services/widget_service.dart:131`), so periodic 30-minute OS updates never advance the watch-face arc while the app is closed.
  5. Every widget provider, `SaatyTimerForegroundService`, `SaatyOverlayReceiver`, and the injected `MainActivity` handlers swallow exceptions with `catch (_: Exception) {}`.
  6. `SaatyOverlayReceiver.kt.tmpl:69` uses `AlarmManager.setRepeating(...)`, which Android treats as **inexact** since API 19 and defers in Doze.
  7. None of the widget providers (nor any custom boot/time receiver) declare `BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`, or `MY_PACKAGE_REPLACED` in `android_config/AndroidManifest.xml:81-109`.
  8. `SaatyApp` / `AppDeepLinkRouter` / `AppController` have routing gaps for `saaty://checkin` and `saaty://focus` (detailed in Question 3).

---

## 1. Interactive Live Pomodoro Controls Without Opening the App

Goal: Let the user **Start, Pause, Resume, and End** a live Pomodoro from `SaatyFocusWidgetProvider` without launching `MainActivity`, while preserving:
- Single writer for SQLCipher (`PomodoroSession`, goals/milestones, daily stats)
- Consistent XP & streak rules (`StreakService.minStreakSessionMinutes = 25`, `lib/services/streak_service.dart:69`, `205`)
- Supabase `saaty_active_pomodoro` CAS lease invariants (`lib/services/active_session_service.dart:269`, `515`)
- Honest focus telemetry (`FocusTelemetryRecorder`, pause counts/timestamps, `lib/state/coordinators/timer_session_controller.dart:1733-1790`)

### Android 12–15 Foreground Service Constraints (Primary Rules)

1. **Background start restriction (API 31+):** Starting a foreground service from the background throws `ForegroundServiceStartNotAllowedException` unless an explicit system exemption applies (`https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start`).
2. **App widget tap IS an explicit exemption:** Android explicitly exempts FGS starts triggered by user interaction with an **app widget** (as well as notifications and bubbles) — including while-in-use permission exemptions on API 34+ (`https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start`).
3. **`PendingIntent.getForegroundService()` vs `getBroadcast()`:**
   - `PendingIntent.getForegroundService()` (API 26+) directly invokes `Context.startForegroundService()` and preserves the widget-tap exemption.
   - `PendingIntent.getBroadcast()` targeting an explicit internal `BroadcastReceiver` that updates `HomeWidgetPreferences` + calls `startForegroundService()` also benefits from the widget interaction exemption, and handles **Pause/Resume/Cancel** uniformly without starting a service just to stop one (avoiding unnecessary `startForeground()` calls when ending/cancelling!).
   - **Rule on `PendingIntent` identity:** Android matches cached `PendingIntent`s using `Intent.filterEquals()` (action, data URI, type, class, categories) plus `requestCode` — **extras are ignored** (`https://developer.android.com/reference/android/app/PendingIntent`). Every widget control button (Start / Pause / Resume / End) must use a distinct `requestCode` or distinct `action`/`data` URI, combined with `PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE` (required on API 31+).
4. **Android 14 (`specialUse`) & Android 15 timeouts:**
   - Saaty already declares `android:foregroundServiceType="specialUse"` with `android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE` (`android_config/AndroidManifest.xml:59-65`).
   - On Android 15 (API 35), `dataSync` and `mediaProcessing` have a **6-hour-per-24-hour** cumulative timeout, and `shortService` is capped at **~3 minutes** (`Service.onTimeout()`). `specialUse` has **no fixed system-enforced run timeout**, though it requires written justification/demo video in Google Play Console policy review (`https://developer.android.com/develop/background-work/services/fgs/timeout`, `https://developer.android.com/develop/background-work/services/fgs/service-types`).
   - Note: `SaatyTimerForegroundService` runs `tickRunnable` every 1 second only to refresh the notification title/progress bar (`android_config/SaatyTimerForegroundService.kt.tmpl:55-69`, `390-400`), which uses `Notification.Builder.setUsesChronometer(true)` already. Keeping `tickRunnable` is unnecessary for the clock itself and costs battery; updating notification state only on action transitions and `endMs` boundary is cleaner (or coarse 30–60s progress updates).

### Comparison of the Three Approaches

#### Option (a): Native Kotlin `BroadcastReceiver` + `SaatyTimerForegroundService` (with live/resume sync into Flutter)

- **How it works:** Each widget button fires a distinct `PendingIntent.getBroadcast()` to a dedicated receiver (e.g. `SaatyFocusActionReceiver`). The receiver updates `HomeWidgetPreferences` immediately, calls `AppWidgetManager.updateAppWidget()` in-process, starts/pauses/resumes/stops `SaatyTimerForegroundService`, schedules/cancels the `endMs` `AlarmManager` boundary, and appends an event record `{id, action, ts, remainingSec, endTimeMs, plannedSec, overtime}` to an ordered queue in `SharedPreferences` (fixing the current single-slot overwrite bug at `SaatyTimerForegroundService.kt.tmpl:197-208`). When Flutter starts or resumes, `TimerSessionController` replays the queue in order into SQLCipher, telemetry, XP/streak, and Supabase.
- **Pros:**
  - Instant UI feedback (<50 ms, zero Flutter engine spin-up).
  - Full compliance with Android 12–15 widget-tap FGS exemptions.
  - Zero risk of two isolates fighting over SQLCipher or Clerk JWTs.
  - Works reliably offline and when the app process is completely dead.
  - Naturally extends the existing `SaatyTimerForegroundService` + `flutter.saaty_fgs_timer_action` pattern already tested in Saaty.
- **Cons:**
  - Requires duplicating minimal timer state-machine math in Kotlin (countdown/pause/resume/end transitions — not XP, streaks, or Supabase).
  - A session **started and ended** entirely from the widget while the app stays closed won't write its `PomodoroSession` row to SQLite or tombstone `saaty_active_pomodoro` until the app opens (meaning another device sees a stale lease after 90s — actually already tolerated by `ActivePomodoroRecord.staleLeaseMs = 90_000`, `lib/services/active_session_service.dart:42` — though cross-device followers won't see a widget-only start immediately).
  - Requires checking `saaty_focus_state != "remote"` before allowing Kotlin to mutate state; remote-owned sessions must stay locked to "افتح ساعتي" unless the user opens the app to explicitly confirm takeover.

#### Option (b): `home_widget` 0.6.0 Headless Dart Background Callback (`HomeWidgetBackgroundIntent` + `@pragma('vm:entry-point')`)

Direct inspection of `home_widget-0.6.0` in the local pub cache reveals **five concrete defects/limitations** in its Android implementation:

1. **Deprecated `JobIntentService`:** `HomeWidgetBackgroundService.kt:17` extends `androidx.core.app.JobIntentService`, which Android deprecated in favor of `WorkManager` (`https://developer.android.com/reference/androidx/core/app/JobIntentService`).
2. **Premature job termination race:** `HomeWidgetBackgroundService.kt:85` executes `Handler(context.mainLooper).post { channel.invokeMethod("", args) }` and returns from `onHandleWork(intent)` **immediately**. Because `JobIntentService` considers the work complete when `onHandleWork()` returns, the OS can release the wake lock / tear down the service **before** the asynchronous Dart callback completes any SQLite or HTTP work.
3. **Synchronous engine init inside `BroadcastReceiver`:** `HomeWidgetBackgroundReceiver.kt:10-12` calls `flutterLoader.startInitialization(context)` and `ensureInitializationComplete(context, null)` synchronously on the main thread inside `onReceive()` without `goAsync()`, risking ANRs under cold-start I/O pressure (10-second hard limit).
4. **Static un-guarded engine & NPE risk:** `HomeWidgetBackgroundService.kt:48,59` returns early when `callbackInfo == null` yet assumes `engine!!` is non-null on line 59; `JOB_ID` is randomized per process load (`line 25`), giving no FIFO/unique-work guarantee across rapid taps.
5. **Architectural mismatch with Saaty's single-writer model:**
   - The headless isolate has no `AppController`, no `ClerkAuth` widget tree / `sessionTokenStream` (needed because `realtime_client` requires periodic JWT rotation; `lib/services/active_session_service.dart:639-643`), and no active `TimerSessionController`.
   - Opening `sqflite_sqlcipher` (`openEncryptedAndroidDatabase`, `lib/services/database_encryption.dart:170-214`) in a second Dart isolate while the main isolate is alive introduces `SQLITE_BUSY` / lock contention and dual-writer races.
   - `HomeWidgetBackgroundIntent.getBroadcast` (`HomeWidgetIntent.kt:47-61`) hardcodes `requestCode = 0` — distinct buttons only avoid collisions if their `Uri`s are distinct (`Intent.filterEquals`).
   - Cold-starting a second `FlutterEngine` takes hundreds of milliseconds to seconds and tens of MB of RAM, producing visibly sluggish widget button feedback.

- **Verdict:** **Do not** use `home_widget 0.6.0`'s `HomeWidgetBackgroundIntent` for live Pomodoro Start/Pause/Resume/End controls.

#### Option (c): Hybrid Architecture (**Recommended**)

| Responsibility | Owner | Why |
| --- | --- | --- |
| Instant button response (Start / Pause / Resume / End), `RemoteViews` redraw, `Chronometer` base & `endMs` boundary alarm, `SaatyTimerForegroundService` lifecycle | **Native Kotlin** (`SaatyFocusActionReceiver` + `SaatyTimerForegroundService`) | <50 ms feedback, official Android 12+ widget-tap FGS exemption, zero Flutter engine spin-up, works offline/dead. |
| Ordered event log of off-app mutations (`saaty_widget_action_queue_v1`) | **Native Kotlin appends → Flutter drains atomically** | Preserves exact tap timestamps (`ts`), prevents single-slot overwrite loss, preserves `FocusTelemetryRecorder` pause metrics. |
| SQLCipher `PomodoroSession` writes, `Goal`/`Milestone` minute attribution, `StreakService` 25-min floor & XP calculation, `saaty_active_pomodoro` CAS lease + E2EE | **Flutter `TimerSessionController` (sole writer)** | Zero dual-writer risk, reuses 100% of existing business logic, encryption, and Clerk JWT lifecycle. |
| Optional deferred cloud sync when widget starts/ends while app stays closed | **Future enhancement (only if needed):** Kotlin-queued `WorkManager` `OneTimeWorkRequest` (with `ExistingWorkPolicy.APPEND_OR_REPLACE`) invoking a minimal network-only sync or launching the existing single-engine path — **never** competing SQLCipher writes from a second isolate. | Keeps v1 simple; wait until real telemetry shows users need cross-device mirroring from cold widget starts. |
| Remote-owned sessions (`saaty_focus_state == "remote"`) | **Locked to "افتح ساعتي" (open app)** | Prevents silent lease stealing from the home screen; matches `TimerSessionController.takeBackYieldedSession()`'s explicit confirmation requirement (`lib/state/coordinators/timer_session_controller.dart:2637-2638`). |

### Critical Side-by-Side Summary

| Criterion | (a) Pure Kotlin + resume sync | (b) `home_widget` headless Dart | (c) Hybrid (Kotlin control + single-writer Dart drain) |
| --- | --- | --- | --- |
| Tap-to-UI latency | **~20–50 ms** | 500 ms–2+ s (cold engine) | **~20–50 ms** |
| Single-writer SQLCipher safety | **High** (Dart only) | Low (dual-isolate lock risk) | **High** (Dart only) |
| XP / 25-min streak accuracy | **Exact** (Dart computes on drain) | Risky (must duplicate/mount deps) | **Exact** (Dart computes on drain) |
| Android 12–15 compliance | **High** (widget-tap exemption) | Poor (deprecated `JobIntentService`, ANR risk) | **High** (widget-tap exemption) |
| Rapid tap resilience | Needs ordered queue (fix #2) | Poor (random `JOB_ID`, early return) | **High** (ordered append-only queue) |
| Instant cross-device Supabase lease from dead app | Delayed until app open (stale after 90s) | Broken (no Clerk JWT stream) | Delayed in v1; clean optional `WorkManager` hook later |
| Code complexity | Low–Medium | High (fragile plugin bugs) | **Low–Medium** (clean seam) |

---

## 2. Live Countdown & Overtime Accuracy on `RemoteViews` `Chronometer`

### What AOSP `Chronometer` Actually Does Past `base`

In AOSP's `android.widget.Chronometer.java`, `updateText(long now)` computes:

```java
long seconds = mCountDown ? mBase - now : now - mBase;
seconds /= 1000;
boolean negative = false;
if (seconds < 0) {
    negative = true;
}
String text = DateUtils.formatElapsedTime(mRecycle, seconds);
if (negative) {
    text = getResources()... // negative duration prefix (e.g. "-00:01")
}
```

Therefore, a `RemoteViews` `Chronometer` with `setChronometerCountDown(id, true)` and `started = true` **never stops itself at `00:00`**: once `SystemClock.elapsedRealtime() > base`, it continues ticking **negative** (`−00:01`, `−00:02`, …) indefinitely while the app process is dead.

### Reconciling With Saaty's Existing Overtime Policy (#154 & #166)

Two existing decisions in `TimerSessionController` govern what should happen at `endMs`:
- **#166 (awaiting decision):** When a focus phase reaches `00:00` in the foreground with `overtimeEnabled == true`, `_onTick()` stops the clock at `0`, sets `_awaitingDecision = true`, and asks the user to grant extra time or finish (`lib/state/coordinators/timer_session_controller.dart:905-918`). It no longer runs open-ended count-up automatically.
- **#154 (no background overtime):** `handleAppPaused()` explicitly passes `overtime: false` to `SaatyTimerForegroundService` (`lib/state/coordinators/timer_session_controller.dart:1226-1228`), and `restorePersistedSession()` completes expired sessions at planned length with zero overtime (`lib/state/coordinators/timer_session_controller.dart:1510-1540`).

### Exact Implementation Strategy

1. **Always recompute `base` from wall-clock `endMs`:**
   - Never persist `elapsedRealtime` (it resets to `0` on reboot).
   - On every `onUpdate()` / boundary / boot / time-change event:
     ```kotlin
     val remainingMs = endMs - System.currentTimeMillis()
     if (remainingMs <= 0L) {
         // Freeze/swap immediately — never start a negative countdown
     } else {
         val base = SystemClock.elapsedRealtime() + remainingMs
         views.setChronometer(R.id.focus_countdown, base, null, true)
         views.setChronometerCountDown(R.id.focus_countdown, true)
     }
     ```
2. **Schedule an `AlarmManager` one-shot at `endMs`:**
   - Target a dedicated internal `BroadcastReceiver` (e.g. `SaatyWidgetBoundaryReceiver`) — this receiver **only** updates `SharedPreferences` + `AppWidgetManager.updateAppWidget()` and does **not** need to start a foreground service.
   - Check `AlarmManager.canScheduleExactAlarms()` on API 31+ (`https://developer.android.com/develop/background-work/background-tasks/alarms/schedule`):
     - If `true`: use `setExactAndAllowWhileIdle(RTC_WAKEUP, endMs, pi)`.
     - If `false`: fall back to `setAndAllowWhileIdle(RTC_WAKEUP, endMs, pi)` (never `setRepeating`, which is inexact since API 19). Note Android's official Doze limit: **`setAndAllowWhileIdle` and `setExactAndAllowWhileIdle` fire at most once per 9 minutes per app** (`https://developer.android.com/training/monitoring-device-state/doze-standby`). Because `endMs` is at least 15–50 minutes away (or an extension block of 5+ minutes), normal sessions fit safely inside the quota, and `NotificationService.schedulePomodoroEnd` shares the same per-app quota if both fire at `endMs` — prefer cancelling/coalescing or using a single alarm receiver that updates the widget too!
   - Also check `remainingMs <= 0L` inside `onUpdate()` as a belt-and-suspenders fallback in case OEM power saving delays the alarm.
3. **Two cleanly supported faces at `endMs`:**
   - **Default (matches #154/#166):** Set `setChronometer(id, elapsedRealtime(), null, false)` and hide the `Chronometer`, replacing it with static `"00:00 — انتهت الجلسة"` (state `awaiting_decision` or `idle`), and action button `"افتح ساعتي"` (or quick-extend).
   - **If live overtime count-up is ever enabled:** Use the same anchor instant `endMs` with `setChronometer(id, SystemClock.elapsedRealtime() + (endMs - System.currentTimeMillis()), "+%s", true)` and `setChronometerCountDown(id, false)` — matching `SaatyTimerForegroundService.kt.tmpl:390-396`. Because `Chronometer.setFormat(String)` formats `%s` with the unsigned `DateUtils.formatElapsedTime` string, `"+%s"` renders `+00:01`, `+00:02`, etc.
4. **Reboot, package replace, and clock/timezone recovery:**
   - Register a manifest `<receiver android:exported="false">` for:
     - `android.intent.action.BOOT_COMPLETED`
     - `android.intent.action.MY_PACKAGE_REPLACED`
     - `android.intent.action.TIME_SET` (`Intent.ACTION_TIME_CHANGED`)
     - `android.intent.action.TIMEZONE_CHANGED`
   - All four are **officially exempted** from Android 8+ (API 26+) implicit broadcast restrictions (`https://developer.android.com/develop/background-work/background-tasks/broadcasts/broadcast-exceptions`).
   - On any of those broadcasts: recompute `Chronometer` `base` from stored `endMs`, freeze immediately if `endMs <= now`, reschedule the `endMs` boundary alarm, and reschedule the midnight rollover alarm (remembering `AlarmManager` alarms do not survive reboots).
   - **Edge case:** On `TIME_SET` / `TIMEZONE_CHANGED`, if the user shifted the wall clock manually while a session was running, recomputing from `endMs` shifts the countdown by the wall-clock jump — for short-term drift immunity while powered on without reboot, optionally persist `{bootCount, endElapsedRealtime}` alongside `endMs` and prefer `endElapsedRealtime` when `Settings.Global.BOOT_COUNT` matches!

---

## 3. Reliable Background Updates, Midnight Rollover, OEM Quirks, Error Surfacing & Deep-Link Guarantees

### 3.1 Updating Beyond the 30-Minute `updatePeriodMillis` Floor & Midnight Rollover

- **Platform limits:**
  - `AppWidgetProvider` `updatePeriodMillis` enforces a **30-minute minimum** (`1800000` ms) (`https://developer.android.com/develop/ui/views/appwidgets`).
  - `WorkManager` `PeriodicWorkRequest` enforces a **15-minute minimum** and is **inexact** (deferrable/batched for Doze) — great for non-urgent background refresh, wrong tool for exact midnight or `endMs` swaps (`https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started`).
  - **`ACTION_DATE_CHANGED` is NOT exempt** from Android 8+ implicit broadcast restrictions (`https://developer.android.com/develop/background-work/background-tasks/broadcasts/broadcast-exceptions`). A manifest `<intent-filter>` for `ACTION_DATE_CHANGED` will be silently dropped in the background on API 26+.
- **Recommended rollover & clock-update design:**
  1. **Kotlin-side watch-face math (eliminates stale ring):** Currently `WidgetService.updateHomeWidget` writes `saaty_face_step` from Dart (`lib/services/widget_service.dart:131`). Move that 2-line calculation into `SaatyHomeWidgetProvider` and `SaatyStreakWidgetProvider`:
     ```kotlin
     val cal = Calendar.getInstance()
     val minutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
     val faceStep = ((minutes / 1440.0) * 47.0).roundToInt().coerceIn(0, 47)
     ```
     Now every `onUpdate()` automatically advances the 48-step arc (`widget_arc_00..47`) even when the app has been closed for hours.
  2. **Date-stamp guard in `HomeWidgetPreferences`:** Have Dart persist `saaty_widget_date` (`YYYY-MM-DD`). Inside Kotlin `onUpdate()`, if `todayKey != storedDateKey`:
     - Show `0` logged hours today and hide all hour dots (`DOT_IDS`).
     - Adjust streak urgency copy conservatively (do **not** zero out `streakDays` on midnight itself, because yesterday still keeps the streak active until the end of today — `lib/services/streak_service.dart:267`).
     - Update the watch face ring to the new day's progress.
  3. **Self-rescheduling midnight `AlarmManager` alarm:** Schedule a single one-shot alarm for local `00:00:05` (next calendar day) targeting `SaatyWidgetBoundaryReceiver`. When it fires, trigger an immediate widget update (using the date-stamp guard above) and schedule the next day's `00:00:05` alarm. Re-schedule on `BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`, and `MY_PACKAGE_REPLACED`.
  4. **Listen for exact-alarm permission changes:** On API 31+, users can revoke `SCHEDULE_EXACT_ALARM` in system settings (`ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED`); falling back cleanly to `setAndAllowWhileIdle` prevents `SecurityException` crashes.

### 3.2 OEM Launcher `getAppWidgetIds` & Broadcast Quirks

- **Existing defense to keep:** All three providers already handle an empty `appWidgetIds` array by querying `appWidgetManager.getAppWidgetIds(ComponentName(...))` (`android_config/SaatyFocusWidgetProvider.kt.tmpl:51`, `SaatyHomeWidgetProvider.kt.tmpl:47`, `SaatyStreakWidgetProvider.kt.tmpl:44`). Keep this for Honor/EMUI/MagicOS card-manager quirks.
- **Note on `home_widget` 0.6.0:** `HomeWidgetPlugin.kt:91-94` sends `ACTION_APPWIDGET_UPDATE` with `EXTRA_APPWIDGET_IDS` even when `ids` is empty; do not remove the guard in providers.
- **OEM background killers (Xiaomi MIUI/HyperOS, Honor MagicOS, Samsung One UI, OPPO/ColorOS):**
  - Force-stopping or aggressive OEM autostart/battery rules drop implicit broadcasts and delay `AlarmManager` / `WorkManager` delivery.
  - Prefer direct `AppWidgetManager.getInstance(context).updateAppWidget(ids, views)` inside `SaatyTimerForegroundService` and `SaatyFocusActionReceiver` instead of relying on an extra `sendBroadcast(ACTION_APPWIDGET_UPDATE)` hop (as `SaatyTimerForegroundService.kt.tmpl:251-262` currently does).
  - Never rely on `goAsync()` to exceed the **10-second** broadcast window — `BroadcastReceiver.PendingResult` only moves work off the main thread; it does **not** raise the 10-second ANR timeout (`https://developer.android.com/develop/background-work/background-tasks/broadcasts`).
  - Optional UX improvement: surface a non-blocking settings hint linking to battery optimization exemptions only if widget updates stall or exact alarms are revoked.

### 3.3 Surfacing Kotlin Provider Errors (Replacing `catch (_: Exception) {}`)

- **Why native Sentry alone isn't ready out of the box:** `SentryFlutter.init` runs only inside Dart `main()` using `--dart-define=SENTRY_DSN` and installs `_scrubSentryEvent` to redact `Authorization` / `apikey` / `cookie` / `Bearer` tokens (`lib/main.dart:15-55`, `123-138`). When an `AppWidgetProvider` or `BroadcastReceiver` fires in a cold process without launching Flutter, Dart is never initialized, so native exceptions would neither reach Sentry nor appear in logs.
- **Recommended zero-dependency solution — bounded native ring buffer:**
  - Add a tiny helper `SaatyNativeErrorLog.record(context, scope, throwable)` (compiled alongside the providers via `scripts/setup_android.py`) that:
    1. Logs to `android.util.Log.e("SaatyNative", ...)` for `adb logcat`.
    2. Appends `{ts, scope, type, message, stack}` (stack truncated to ~800 chars, message scrubbed) to a JSON array capped at e.g. **30 entries** in a dedicated `SharedPreferences` file (`saaty_native_errors`).
    3. Never throws (wrapped in its own minimal `try/catch`).
  - Expose a `drainNativeErrors` method on the existing `com.saaty.app/hard_mode` `MethodChannel` (or read via `HomeWidget.getWidgetData` / plugin) and drain on app startup and `AppLifecycleState.resumed` into `logError('native.$scope', message, StackTrace.fromString(stack))` (`lib/services/app_log.dart:16-30`).
  - **Benefits:** Works in both debug and release builds, respects `_scrubSentryEvent`, requires zero extra Gradle/Sentry manifest secrets in `release.yml`, and survives process deaths between widget failures and the next app open.

### 3.4 Guaranteeing `saaty://checkin` and `saaty://focus` Never Drop (Cold Start & PIN Lock)

Comparing against `AppDeepLinkRouter`'s existing queue pattern for `saaty://room/<code>` (`lib/app/app_deep_link_router.dart:19-20`, `147-205`):

#### Five Verified Defects in the Current Wiring

1. **`saaty://checkin` is unknown to `AppDeepLinkRouter`:** `AppDeepLinkRouter.handleUri()` (`lib/app/app_deep_link_router.dart:133-155`) handles only `quit`, `oauth-callback`, `focus`, and `room`. When `saaty://checkin` arrives via `app_links`, it returns `false` and is dropped.
2. **Triple-delivery hazard for `saaty://focus/start` on cold start:**
   - `AppLinksHelper.getUrl(Intent)` (`app_links-6.4.1/android/src/main/java/com/llfbandit/app_links/AppLinksHelper.java:13-28`) accepts **every** action except `ACTION_SEND`, `ACTION_SEND_MULTIPLE`, and `ACTION_SENDTO` — so it **does** capture `HomeWidgetLaunchIntent`'s `es.antonborri.home_widget.action.LAUNCH` intent!
   - Path 1: `SaatyApp.initState` calls `appLinks.getInitialLink()` (`lib/app/saaty_app.dart:152-158`).
   - Path 2: `AppLinksPlugin.onListen` (`app_links-6.4.1/android/src/main/java/com/llfbandit/app_links/AppLinksPlugin.java:126-133`) **also replays `initialLink`** when `uriLinkStream` subscribes.
   - Path 3: `AppController.initBackgroundServices()` (`lib/state/app_controller.dart:594`, `620`) waits **900 ms + `await contentSettled`** and then calls `HomeWidget.initiallyLaunchedFromHomeWidget()`, firing `handleWidgetUri(uri)` a **third** time.
   - Because `ReminderCoordinator.handleWidgetUri` (`lib/state/coordinators/reminder_coordinator.dart:364-370`) increments `state.autoStartPomodoroSignal++` without deduping, a cold tap can trigger multiple handlers.
3. **PIN lock bypass & silent drops:**
   - `AppController.initBackgroundServices()` (`lib/state/app_controller.dart:620-625`) routes `HomeWidget.initiallyLaunchedFromHomeWidget()` and `HomeWidget.widgetClicked` **directly** to `reminders.handleWidgetUri(uri)`, bypassing `AppDeepLinkRouter`'s `_canOpenRoom = !loading && onboardingDone && !isLocked` gate (`lib/app/app_deep_link_router.dart:158-167`).
   - When the app resumes from background (`AppLifecycleState.paused` calls `_controller.lockNow()`, `lib/app/saaty_app.dart:168-171`), a widget tap while locked delivers `saaty://checkin` when the check-in sheet should wait behind PIN unlock (or drops it silently if `hooks.navigatorContext() == null` at `reminder_coordinator.dart:354-363`).
   - `saaty://focus/start` mutates `state.tabIndex` and increments `autoStartPomodoroSignal` even while locked.
4. **Incomplete post-frame flush:** `SaatyApp._onControllerChanged()` (`lib/app/saaty_app.dart:99-110`) checks only `pendingRoomCode != null` to schedule `addPostFrameCallback`, not `pendingFocusStart != null` (or a future `pendingCheckin`).
5. **Missing manifest `<intent-filter>` (minor, for implicit links):** `android_config/AndroidManifest.xml:42-55` declares `VIEW` filters only for `oauth-callback` and `room`. Explicit `HomeWidgetLaunchIntent` still works without them, but any external/notification `ACTION_VIEW` URI for `saaty://checkin` or `saaty://focus` would fail to resolve.

#### Recommended Fix Blueprint

1. **Single ingress & single queue in `AppDeepLinkRouter`:**
   - Add `isCheckinLink(Uri?)` and `onOpenCheckin` (`bool Function()` returning `false` if `navigatorContext()` is null, matching `RoomLinkHandler` at `lib/app/app_deep_link_router.dart:7`).
   - Change `FocusLinkHandler` to return `bool` as well (or drain in post-frame callback) so nothing is popped before the shell listener mounts.
   - Route `HomeWidget.initiallyLaunchedFromHomeWidget()` and `HomeWidget.widgetClicked` **through** `AppDeepLinkRouter.handleUri(...)` — or rely solely on `app_links` after verifying both cold and warm `onNewIntent` delivery on API 23–35 — eliminating the dual-path split.
2. **Gate on readiness including `contentLoaded` for check-in/focus:**
   - Keep `updateNavigationGate(loading, onboardingDone, isLocked, contentLoaded: ...)` (or ensure `pendingCheckin` waits for `contentLoaded` too so `openCheckinSheet` doesn't open against empty goals/entries).
   - Check `hasPendingNavigation` (`pendingRoomCode != null || pendingFocusStart != null || pendingCheckin`) inside `SaatyApp._onControllerChanged()` before scheduling `addPostFrameCallback`.
3. **Deduplicate cold-start replay:**
   - In `AppDeepLinkRouter.handleUri(Uri?)`, track the last handled widget URI + timestamp (e.g., ignore identical `focus`/`focus/start`/`checkin` URIs within a short window like 1.5s, or deduplicate `initialLink` inside `attachLinkSource`). Note: `getInitialLink()` + `uriLinkStream` replay happens within milliseconds, while `HomeWidget.initiallyLaunchedFromHomeWidget()` happens >900 ms later — passing both through a `consumedInitialUri` check stops all three from double-firing while still allowing a genuine second user tap later.
4. **Update `AndroidManifest.xml`:** Add `VIEW` intent filters for `saaty://checkin` and `saaty://focus` if external callers or local notifications ever launch them implicitly.

---

## Recommended Implementation Phasing (for #198 & #199)

1. **Foundation (reliability & diagnostics first):**
   - Add `SaatyNativeErrorLog` ring buffer + `drainNativeErrors` `MethodChannel` bridge; replace `catch (_: Exception) {}` across all Kotlin widget/service/receiver files.
   - Unify `saaty://checkin` and `saaty://focus` into `AppDeepLinkRouter` with PIN-lock + `contentLoaded` gating and cold-start deduplication.
   - Add Kotlin-side `saaty_face_step` + `saaty_widget_date` rollover guard, plus `SaatyWidgetRecoveryReceiver` (`BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `TIME_SET`, `TIMEZONE_CHANGED`) and midnight `00:00:05` `AlarmManager` alarm.
2. **Countdown boundary accuracy:**
   - Schedule one-shot `AlarmManager` (`setExactAndAllowWhileIdle` when `canScheduleExactAlarms()` else `setAndAllowWhileIdle`) at `endMs` to freeze/swap the `Chronometer` so it never ticks negative.
   - Fix `SaatyTimerForegroundService.kt.tmpl:321` to use `PendingIntent.getForegroundService()` (API 26+) or `PendingIntent.getBroadcast()`.
3. **Interactive controls (hybrid single-writer):**
   - Add `SaatyFocusActionReceiver` with distinct `PendingIntent` `requestCode`/URIs per action (Start / Pause / Resume / End), updating `RemoteViews` directly via `AppWidgetManager.updateAppWidget()` and driving `SaatyTimerForegroundService`.
   - Upgrade `flutter.saaty_fgs_timer_action` from a single JSON object to an ordered append-only JSON event log (`saaty_widget_action_queue_v1`) drained by `TimerSessionController` on open/resume (keeping `TimerSessionController` as the sole writer to SQLCipher, XP/streak rules, and `saaty_active_pomodoro`).

---

## Primary Sources

### Official Android Documentation & AOSP
- Foreground service background-start restrictions & app-widget / while-in-use exemptions (Android 12–14+): <https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start>
- Foreground service types (`specialUse`, `PROPERTY_SPECIAL_USE_FGS_SUBTYPE`): <https://developer.android.com/develop/background-work/services/fgs/service-types>
- Foreground service timeouts (Android 15 `dataSync` / `mediaProcessing` 6h, `shortService` 3m, `specialUse` no fixed system timeout): <https://developer.android.com/develop/background-work/services/fgs/timeout>
- `AppWidgetProvider` & `updatePeriodMillis` 30-min floor: <https://developer.android.com/develop/ui/views/appwidgets>
- `AppWidgetManager`: <https://developer.android.com/reference/android/appwidget/AppWidgetManager>
- `RemoteViews.setChronometer` / `setChronometerCountDown`: <https://developer.android.com/reference/android/widget/RemoteViews>
- AOSP `Chronometer.java` (`mCountDown` negative duration formatting): <https://android.googlesource.com/platform/frameworks/base/+/master/core/java/android/widget/Chronometer.java>
- `AlarmManager` exact alarms & `canScheduleExactAlarms()`: <https://developer.android.com/develop/background-work/background-tasks/alarms/schedule>
- Doze & App Standby (`setAndAllowWhileIdle` / `setExactAndAllowWhileIdle` 1-per-9-minute per-app limit): <https://developer.android.com/training/monitoring-device-state/doze-standby>
- `WorkManager` getting started (15-min minimum periodic interval): <https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started>
- Implicit broadcast exceptions (`BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`; `ACTION_DATE_CHANGED` omitted): <https://developer.android.com/develop/background-work/background-tasks/broadcasts/broadcast-exceptions>
- `BroadcastReceiver` & `goAsync()` 10-second limit: <https://developer.android.com/develop/background-work/background-tasks/broadcasts>
- `PendingIntent` (`Intent.filterEquals`, `requestCode`, `FLAG_UPDATE_CURRENT`, `FLAG_IMMUTABLE`, `getForegroundService`): <https://developer.android.com/reference/android/app/PendingIntent>
- `JobIntentService` deprecation: <https://developer.android.com/reference/androidx/core/app/JobIntentService>

### Plugin Source Code (Local Pub Cache)
- `home_widget 0.6.0`:
  - `android/src/main/kotlin/es/antonborri/home_widget/HomeWidgetBackgroundReceiver.kt:1-15`
  - `android/src/main/kotlin/es/antonborri/home_widget/HomeWidgetBackgroundService.kt:17-91`
  - `android/src/main/kotlin/es/antonborri/home_widget/HomeWidgetIntent.kt:13-62`
  - `android/src/main/kotlin/es/antonborri/home_widget/HomeWidgetPlugin.kt:42-108`, `84-97`, `238-272`
  - `lib/src/home_widget_callback_dispatcher.dart:1-31`
- `app_links 6.4.1`:
  - `android/src/main/java/com/llfbandit/app_links/AppLinksHelper.java:13-28`
  - `android/src/main/java/com/llfbandit/app_links/AppLinksPlugin.java:126-175`

### Saaty Repository Files
- `android_config/AndroidManifest.xml:7-12`, `42-65`, `81-109`
- `android_config/SaatyTimerForegroundService.kt.tmpl:55-69`, `197-208`, `251-262`, `321`, `390-400`
- `android_config/SaatyFocusWidgetProvider.kt.tmpl:51`, `130-131`
- `android_config/SaatyHomeWidgetProvider.kt.tmpl:47`, `86-90`
- `android_config/SaatyStreakWidgetProvider.kt.tmpl:44`
- `android_config/SaatyOverlayReceiver.kt.tmpl:69`
- `android_config/saaty_focus_widget_info.xml:5`, `android_config/saaty_widget_info.xml:5`, `android_config/saaty_streak_widget_info.xml:5`
- `scripts/setup_android.py:290`, `331`
- `lib/services/widget_service.dart:131`
- `lib/services/focus_widget_state.dart:6-10`
- `lib/services/widget_face.dart:33-51`
- `lib/services/streak_service.dart:69`, `205`, `267`
- `lib/services/active_session_service.dart:41-42`, `269`, `515`, `639-643`
- `lib/services/database_service.dart:400-408`
- `lib/services/database_encryption.dart:50-67`, `170-214`
- `lib/services/app_log.dart:16-30`
- `lib/main.dart:15-55`, `123-138`
- `lib/app/app_deep_link_router.dart:7`, `19-20`, `133-167`, `147-205`
- `lib/app/saaty_app.dart:99-110`, `152-171`
- `lib/state/app_controller.dart:594`, `620-625`
- `lib/state/coordinators/timer_session_controller.dart:910`, `1226-1228`, `1510-1540`, `1733-1790`, `2637-2638`
- `lib/state/coordinators/reminder_coordinator.dart:352-370`
