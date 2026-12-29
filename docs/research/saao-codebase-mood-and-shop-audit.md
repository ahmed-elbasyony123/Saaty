# Saa'o (`ساعو`) Codebase Audit — Moods, Call Sites, Cutscenes, Shop Accessories & Android Widgets

- **Issue:** [#204](https://github.com/ahmed-elbasyony123/Saaty/issues/204) (map: `#202`)
- **Branch:** `research/saao-codebase-mood-and-shop-audit`
- **Source of truth:** Repository source code in `lib/`, `test/`, `android_config/`, and `supabase/migrations/`.
- **Scope note:** Android widget provider templates live under `android_config/` (not `android/app/src/`). No files outside this report were modified.

---

## Executive Summary

| Metric | Count / Status |
|---|---|
| `SaatyLottie(` instantiation sites in `lib/` | **26** (24 production/widget + 2 inside `SaatyCutsceneOverlay` stage/gallery) |
| `SaatyLottie` test references in `test/` | **4** (`test/screens/home/home_cinema_wide_test.dart`) |
| `SaatyCutsceneOverlay` trigger call sites in `lib/` | **6** across 4 cutscene types (`streakFlame`, `pomodoroVictory`, `streakRepair`, `treasureChest`) |
| `BigYahuCutsceneOverlay.show` call sites in `lib/` | **2** (1 unlock + 1 preview) |
| `SaatyMood` enum values | **17** (stale comments/UI copy still say **"14"** in 6 places) |
| Active moods in production `lib/` | **15** (via `assetName`, `moodOverride`, or `SaatyRigPose`) |
| Gallery-only / dead moods in production | **2** (`relaxed` — unreachable in `_resolveMood()`; `champion` — no asset/override) |
| Legacy `accessoryEmoji:` call sites still in use | **3** (`home_cinema_view.dart`, `home_summary_banner.dart`, `summary_dashboard_screen.dart`) |
| `SaatyCutsceneOverlay.showShowcaseSheet` / `showMoodGallerySheet` callers in `lib/` | **0** external callers (tests only) |
| Shop vector accessories | **10** entries (`''` classic default + **9** paid items) |
| Shop country flags | **10** paid items |
| Valid keys in `SaatyLottie._resolveAccessory()` | **19** (9 accessories + 10 flags) + 3 legacy emojis + 3 `assetName` fallbacks |
| Android widget mood keys pushed by `WidgetService` | **4** (`saaty_mood`, `saaty_focus_mood`, `saaty_streak_mood`, `saaty_mood_text`) |
| Android widget mood keys actually read in `android_config/` | **1** active (`saaty_focus_mood`) + **1** fallback (`saaty_mood`); **2** write-only orphans (`saaty_streak_mood`, `saaty_mood_text`) |

---

## 1. Complete `SaatyLottie` Call-Site Inventory

> `SaatyLottie` defaults: `size = 110`, `repeat = true`, `animate = true`, `accessoryKey = ''`, `accessoryEmoji = ''`, `moodOverride = null`, `rigOverride = null`, `interactive = false` ([lib/widgets/saaty_lottie.dart#L96-L107](../../lib/widgets/saaty_lottie.dart)).
> **Light/Dark rendering note:** `_SaatyRigPainter` uses hardcoded color constants (`_tealMain`, `_faceWhite`, `_inkDark`, floor shadow `0xFF0F172A @ 0.16`, `coffeeBreak` steam `Colors.white`) with **zero** `Brightness` / `ColorScheme` / `SaatyPalette` input. It renders identically on Light and Dark surfaces.

### 1.1 `SaatyLottie(` Sites in `lib/` (26 sites)

| # | File & Line | Screen / Widget | Rendered Size (`px`) | `interactive` | `animate` / `repeat` | `moodOverride` / `assetName` | Accessory Param | Surface / Theme Context |
|---|---|---|---|---|---|---|---|---|
| 1 | `lib/screens/health_coach_screen.dart:90` | `HealthCoachScreen` header | `115` | `false` | default (`true`/`true`) | `mascot_sleepy_burnout.json` (no override) | none | `Scaffold` (follows app Light/Dark) |
| 2 | `lib/screens/home/home_cinema_view.dart:508` | `HomeCinemaView._mascot` (called at lines `375`, `440`) | Compact: `120` (spacious) or `(freeForHero * 0.28).clamp(64, 120)`; Wide: `128` (`h < 430`) or `150` | `true` | `animate: true`, default `repeat: true` | `_mascotAsset`: `mascot_coffee.json` / `mascot_stretching.json` / `mascot_strict_guard.json` / `mascot_focus_zen.json` / `mascot_welcome.json` (lines `167-175`) | **Legacy** `accessoryEmoji: settings.mascotAccessory` | `palette.canvas` (follows app Light/Dark; not used in `HomeFlipClockView` / `HomeHorizonView`) |
| 3 | `lib/screens/home/home_summary_banner.dart:39` | `HomeSummaryBanner` (called from `home_screen.dart:1624`) | `60` | `true` | `animate: true`, default `repeat: true` | Time-of-day override when `mascotAsset == 'mascot_welcome.json'`: `mascot_sleeping.json` (`>=23 \|\| <5`), `mascot_coffee.json` (`5..9`), `mascot_bored.json` (`loggedSlots==0 && >=16`), else `mascotAsset` (`mascot_welcome.json` / `mascot_hourly_nudge.json` / `mascot_empty_state.json` from `home_screen.dart:1512-1525`) | **Legacy** `accessoryEmoji: settings.mascotAccessory` | `cs.surface` card (follows app Light/Dark) |
| 4 | `lib/screens/insights_screen.dart:78` | `InsightsScreen` mobile top card (**absent in `_buildDesktop`**) | `56` | `true` | default (`true`/`true`) | `moodOverride: SaatyMood.thinking`, `assetName: 'mascot_thinking.json'` | none | `cs.surface` card (follows app Light/Dark) |
| 5 | `lib/screens/journal_screen.dart:224` | `JournalScreen` empty search results | `120` | `false` | default (`true`/`true`) | `mascot_empty_state.json` | none | `Scaffold` (follows app Light/Dark) |
| 6 | `lib/screens/lock_screen.dart:242` | `LockScreen` PIN header | `96` | `false` | default (`true`/`true`) | `mascot_visor.json` | none (resolves `'visor'` via `assetName`) | `Scaffold` (follows app Light/Dark) |
| 7 | `lib/screens/onboarding_screen.dart:525` | `OnboardingScreen._stepMascot` (desktop sidebar, step 1; called at line `510`) | `200` | `false` | default (`true`/`true`) | `mascot_hourly_nudge.json` | none | Follows app Light/Dark |
| 8 | `lib/screens/onboarding_screen.dart:529` | `OnboardingScreen._stepMascot` (desktop sidebar, step 2) | `200` | `false` | default (`true`/`true`) | `mascot_thinking.json` | none | Follows app Light/Dark |
| 9 | `lib/screens/onboarding_screen.dart:533` | `OnboardingScreen._stepMascot` (desktop sidebar, step 3) | `200` | `false` | default (`true`/`true`) | `mascot_visor.json` | none (resolves `'visor'` via `assetName`) | Follows app Light/Dark |
| 10 | `lib/screens/onboarding_screen.dart:537` | `OnboardingScreen._stepMascot` (desktop sidebar, default/step 0) | `200` | `false` | default (`true`/`true`) | `mascot_welcome.json` | none | Follows app Light/Dark |
| 11 | `lib/screens/onboarding_screen.dart:665` | `OnboardingScreen._welcomeStep` | `150` | `false` | default (`true`/`true`) | `mascot_welcome.json` | none | Follows app Light/Dark |
| 12 | `lib/screens/onboarding_screen.dart:716` | `OnboardingScreen._intervalStep` | `120` | `false` | default (`true`/`true`) | `mascot_hourly_nudge.json` | none | Follows app Light/Dark |
| 13 | `lib/screens/onboarding_screen.dart:832` | `OnboardingScreen._loginStep` | `110` | `false` | default (`true`/`true`) | `mascot_thinking.json` | none | Follows app Light/Dark |
| 14 | `lib/screens/onboarding_screen.dart:879` | `OnboardingScreen._lockStep` | `110` | `false` | default (`true`/`true`) | `mascot_visor.json` | none (resolves `'visor'` via `assetName`) | Follows app Light/Dark |
| 15 | `lib/screens/shop_screen.dart:270` | `ShopScreen` hero preview | `136` | `true` | default (`true`/`true`) | `mascot_party.json` | `accessoryKey: s.mascotAccessory` | `Scaffold` (follows app Light/Dark) |
| 16 | `lib/screens/shop_screen.dart:395` | `ShopScreen` accessory list tile leading | `50` | `false` | default (`true`/`true`) | `mascot_welcome.json` | `accessoryKey: key` | `Card` (follows app Light/Dark) |
| 17 | `lib/screens/shop_screen.dart:443` | `ShopScreen` flag list tile leading | `54` | `false` | default (`true`/`true`) | `mascot_proud.json` | `accessoryKey: key` | `Card` (follows app Light/Dark) |
| 18 | `lib/screens/streaks/achievements_section.dart:249` | `AchievementsSection._achievementCard` Big yahu badge (both mobile & desktop; opacity `1.0` completed / `0.45` locked) | `54` (inside `60×60` box) | `false` | default (`true`/`true`) | `moodOverride: SaatyMood.bigYahu`, `assetName: 'mascot_big_yahu.json'` | none (isolated) | Always dark-blue gradient badge (`#0038B8` / `#1D4ED8` / `#0F172A`) |
| 19 | `lib/screens/streaks/achievements_section.dart:434` | `AchievementsSection` mobile hero banner (**absent in `_buildDesktop`**) | `74` | `false` | default (`true`/`true`) | `mascot_proud.json` | `accessoryKey: settings.mascotAccessory` | `palette.card` (follows app Light/Dark) |
| 20 | `lib/screens/summary_dashboard_screen.dart:141` | `SummaryDashboardScreen` shareable hero card | `88` | `true` | default (`true`/`true`) | `totalHours > 0 ? 'mascot_proud.json' : 'mascot_thinking.json'` | **Legacy** `accessoryEmoji: widget.mascotAccessory` | Primary gradient card (`cs.primary` → `cs.primary @ 0.78`) |
| 21 | `lib/widgets/app_tour_overlay.dart:226` | `AppTourOverlay` step card (9 steps, lines `53, 65, 79, 91, 103, 115, 128, 140, 153`) | `58` | `false` | default (`true`/`true`) | `mascot_welcome.json`, `mascot_hourly_nudge.json`, `mascot_chest_open.json`, `mascot_fire_streak.json`, `mascot_crown.json`, `mascot_happy.json`, `mascot_pomo_done.json`, `mascot_halo.json`, `mascot_visor.json` | none (`crown`, `halo`, `visor` trigger via `assetName`) | Modal card over dark scrim (`black @ 0.32` shadow; follows app Light/Dark) |
| 22 | `lib/widgets/big_yahu_cutscene.dart:282` | `BigYahuCutsceneOverlay` motion-blur ghost trails (`g = 2, 1`, Act 3 spin `3.8s–5.3s`) | `min(screenW * 0.86, 330.0)` | `false` | default (`true`/`true`) | `moodOverride: SaatyMood.bigYahu`, `rigOverride`, `mascot_big_yahu.json` | none (isolated) | Always dark royal-blue cinematic overlay (`#030816` / `#0038B8`) |
| 23 | `lib/widgets/big_yahu_cutscene.dart:308` | `BigYahuCutsceneOverlay` main actor (Acts 2–4, `1.8s–7.06s`) | `min(screenW * 0.86, 330.0)` slamming to `78.0` | `false` | default (`true`/`true`) | `moodOverride: SaatyMood.bigYahu`, `rigOverride`, `mascot_big_yahu.json` | none (isolated) | Always dark royal-blue cinematic overlay (`#030816` / `#0038B8`) |
| 24 | `lib/widgets/checkin_sheet.dart:614` | New Category `AlertDialog` | `62` | `true` | default (`true`/`true`) | `moodOverride: SaatyMood.listening`, `assetName: 'mascot_listening.json'` | none | `AlertDialog` (follows app Light/Dark) |
| 25 | `lib/widgets/saaty_cutscene_overlay.dart:507` | `SaatyCutsceneOverlay` stage actor (all 4 cutscene types) | `158` (scaled by `easeOutBack` for `treasureChest`) | `true` | default (`true`/`true`) | `rigOverride: pose`, `assetName: 'mascot_welcome.json'` | `accessoryKey: widget.accessoryKey` | Always dark scrim (`black @ 0.84–0.88`) & `#0F172A` card |
| 26 | `lib/widgets/saaty_cutscene_overlay.dart:1181` | `_MoodGalleryBody` grid tile (`SaatyMood.values.length` = 17 tiles; 2 cols mobile / 3 cols desktop) | `96` | `true` | default (`true`/`true`) | `moodOverride: mood`, `assetName: 'mascot_welcome.json'` | `accessoryKey: accessoryKey` | `cs.surfaceContainerHighest @ 0.45` (follows app Light/Dark) |

### 1.2 Cutscene Trigger Call Sites (Outside `saaty_cutscene_overlay.dart`)

| File & Line | Method Called | Trigger | Passes `accessoryKey`? |
|---|---|---|---|
| `lib/state/coordinators/habits_controller.dart:134` | `SaatyCutsceneOverlay.showStreakFlame` | First activity today via habit check-in | Yes (`state.settings.mascotAccessory`) |
| `lib/screens/home_screen.dart:397` | `SaatyCutsceneOverlay.showPomodoroVictory` | Pomodoro focus session completion | Yes (`widget.settings.mascotAccessory`) |
| `lib/screens/streaks/streak_hero_banner.dart:170` | `SaatyCutsceneOverlay.showStreakRepair` | Monthly free streak repair | Yes (`settings.mascotAccessory`) |
| `lib/screens/streaks/quests_section.dart:314` | `SaatyCutsceneOverlay.showTreasureChest` | Claiming friend quest (`+150 XP`) | Yes (`settings.mascotAccessory`) |
| `lib/screens/streaks/winding_milestone_track.dart:132` | `SaatyCutsceneOverlay.showTreasureChest` | Claiming milestone chest (`+50` / `+100 XP`) | Yes (`settings.mascotAccessory`) |
| `lib/screens/streaks_screen.dart:149` | `SaatyCutsceneOverlay.showTreasureChest` | Claiming non-mythic achievement tier | Yes (`widget.settings.mascotAccessory`) |
| `lib/screens/streaks_screen.dart:144` | `BigYahuCutsceneOverlay.show` | Claiming mythic 300h `Big yahu` tier | **No** (isolated) |
| `lib/screens/streaks/achievements_section.dart:377` | `BigYahuCutsceneOverlay.show` (`isPreview: true`) | Replay/preview button after tier 1 unlocked | **No** (isolated) |

### 1.3 Dead / Test-Only Entry Points & Test References

- `SaatyCutsceneOverlay.showShowcaseSheet` (`lib/widgets/saaty_cutscene_overlay.dart:165`) and `SaatyCutsceneOverlay.showMoodGallerySheet` (`lib/widgets/saaty_cutscene_overlay.dart:297`) have **zero callers in `lib/`** outside the showcase sheet calling the mood gallery. Only `test/desktop_dialogs_test.dart:108,128` invokes them.
- `test/cleanup_regressions_test.dart:254-285` renders all 4 `SaatyCutsceneType` values directly.
- `test/desktop_shop_test.dart:11` renders `ShopScreen`.
- `test/screens/home/home_cinema_wide_test.dart:90,123,138,157` asserts `find.byType(SaatyLottie)` bounding rect.

---

## 2. All 17 `SaatyMood` Enum Values & `_resolveMood()` Heuristics

> Declared in `lib/widgets/saaty_lottie.dart:8-27`, Arabic labels in `SaatyMoodMeta` (`lines 31-50`), resolution logic in `_resolveMood()` (`lines 179-226`).
> **Stale "14 moods" copy:** `saaty_lottie.dart:6,29,85` and `saaty_cutscene_overlay.dart:270,292,1150` all still say `14` despite the enum containing **17** values.

### 2.1 Enum Inventory

| # | Enum Value | Arabic Label (`arabicLabel`) | `_resolveMood()` Substring Triggers (in order) | Where Referenced in `lib/` | Status |
|---|---|---|---|---|---|
| 1 | `confident` | `واثق ومرحّب` | **Default fallback** (no explicit match) | `saaty_cutscene_overlay.dart:435` (`treasureChest` pre-open); fallback for `mascot_welcome.json`, `mascot_happy.json`, `mascot_crown.json`, `mascot_halo.json` | **Active** |
| 2 | `focused` | `مركّز في الجلسة` | `'focus'`, `'zen'` (line `215`) | `saaty_cutscene_overlay.dart:400,412`; `mascot_focus_zen.json` (`home_cinema_view.dart:174`) | **Active** |
| 3 | `panicked` | `مرعوب (إنقاذ السلسلة)` | `'nudge'`, `'worried'`, `'panic'` (line `218`) | `saaty_cutscene_overlay.dart:424`; `mascot_hourly_nudge.json` (`home_screen.dart:1517`, `onboarding_screen.dart:526,717`, `app_tour_overlay.dart:65`) | **Active** |
| 4 | `bored` | `زهقان ومستنيك` | `'sad'`, `'bored'` (line `221`) | `mascot_bored.json` (`home_summary_banner.dart:46`, when `loggedSlots == 0 && hour >= 16`) | **Active** |
| 5 | `celebrating` | `محتفل بالنصر` | `'done'`, `'chest'`, `'fire'`, `'streak'`, `'celebrate'` (line `224`) | `saaty_cutscene_overlay.dart:400,412,424,435`; `mascot_chest_open.json`, `mascot_fire_streak.json`, `mascot_pomo_done.json` (`app_tour_overlay.dart:79,91,128`) | **Active** |
| 6 | `relaxed` | `رايق وهادي` | **NONE — unreachable in `_resolveMood()`!** | Only in `SaatyMood.values` (mood gallery) and painter `switch` cases | **Dead / Gallery-only** |
| 7 | `sleeping` | `نايم (Zzz)` | `'sleep'`, `'burnout'`, `'night'` (line `191`) | `mascot_sleepy_burnout.json` (`health_coach_screen.dart:91`); `mascot_sleeping.json` (`home_summary_banner.dart:42`) | **Active** |
| 8 | `thinking` | `بيفكر ومحلل` | `'think'`, `'insight'`, `'sync'` (line `194`) | `moodOverride: SaatyMood.thinking` (`insights_screen.dart:81`); `mascot_thinking.json` (`onboarding_screen.dart:530,833`, `summary_dashboard_screen.dart:142`) | **Active** |
| 9 | `proud` | `فخور بإنجازك` | `'proud'`, `'hero'` (line `197`) | `mascot_proud.json` (`shop_screen.dart:444`, `achievements_section.dart:435`, `summary_dashboard_screen.dart:142`) | **Active** |
| 10 | `listening` | `بيسمع يومياتك` | `'listen'`, `'journal'`, `'voice'` (line `200`) | `moodOverride: SaatyMood.listening` (`checkin_sheet.dart:615-617`) | **Active** |
| 11 | `stretching` | `تمدّد واستراحة` | `'stretch'`, `'break'`, `'relax'` (line `203`) | `mascot_stretching.json` (`home_cinema_view.dart:170`) | **Active** |
| 12 | `strictGuard` | `حارس الوضع الصارم` | `'strict'`, `'guard'`, `'visor'`, `'lock'` (line `206`) | `mascot_strict_guard.json` (`home_cinema_view.dart:173`); `mascot_visor.json` (`lock_screen.dart:242`, `onboarding_screen.dart:534,880`, `app_tour_overlay.dart:153`) | **Active** |
| 13 | `party` | `حفلة ومكافآت` | `'party'`, `'shop'` (line `209`) | `mascot_party.json` (`shop_screen.dart:271`) | **Active** |
| 14 | `detective` | `محقق وباحث` | `'detective'`, `'search'`, `'empty'` (line `212`) | `mascot_empty_state.json` (`journal_screen.dart:224`, `home_screen.dart:1521`) | **Active** |
| 15 | `bigYahu` | `Big yahu الأسطوري` | `'big_yahu'`, `'bigyahu'` (line `182`) | `moodOverride: SaatyMood.bigYahu` (`achievements_section.dart:252`, `big_yahu_cutscene.dart:285,287,311,313`) | **Active (isolated)** |
| 16 | `coffeeBreak` | `استراحة قهوة ☕` | `'coffee'`, `'morning'` (line `185`) | `mascot_coffee.json` (`home_cinema_view.dart:168`, `home_summary_banner.dart:44`) | **Active** |
| 17 | `champion` | `بطل الدوري 🏆` | `'champion'`, `'trophy'`, `'league'` (line `188`) | Only in `SaatyMood.values` (mood gallery) and painter `switch` cases | **Dead / Gallery-only** |

### 2.2 `_resolveMood()` Ordering, Collisions & Visual Duplicates

1. **Unreachable `relaxed`:** Line `203` captures `'relax'` and returns `SaatyMood.stretching`. There is **no** branch returning `SaatyMood.relaxed` anywhere in `_resolveMood()`.
2. **Misleading `assetName` mappings:**
   - `mascot_happy.json` (`app_tour_overlay.dart:115`) has no `'happy'` rule → falls through to `SaatyMood.confident`.
   - `mascot_crown.json` and `mascot_halo.json` (`app_tour_overlay.dart:103,140`) fall through to `SaatyMood.confident` for mood, while `_resolveAccessory()` adds the `'crown'` / `'halo'` accessory from `assetName`.
   - `mascot_hourly_nudge.json` triggers `SaatyMood.panicked` (`'nudge'`) even on the onboarding reminder-interval step (`onboarding_screen.dart:526,717`) and app tour journal step (`app_tour_overlay.dart:65`).
   - `mascot_visor.json` triggers `SaatyMood.strictGuard` (`'visor'`) **and** `_resolveAccessory()` returns `'visor'`.
3. **Safe ordering today, fragile if renamed:**
   - `'coffee'` (line `185`) precedes `'break'` (line `203`), so `'coffee_break'` resolves to `coffeeBreak` rather than `stretching`.
   - `'burnout'` and `'sleep'` both live on line `191` (`sleeping`).
   - Broad substrings like `'empty'` (`detective`), `'lock'` (`strictGuard`), `'done'`/`'fire'` (`celebrating`), and `'journal'`/`'voice'` (`listening`) can collide easily if filenames are changed.
4. **Shared painter geometry (partial visual duplicates):**
   - **Eyes:** `celebrating`, `party`, `relaxed`, `stretching`, `proud` share identical upward-arc eyes (`lines 1514-1528`).
   - **Mouth:** `celebrating`, `party`, `proud`, `bigYahu`, `champion` share identical open smile + coral tongue (`lines 1644-1659`); `listening`, `stretching`, `relaxed`, `coffeeBreak`, `confident` share identical line smile (`lines 1697-1706`); `bored`, `strictGuard` share flat mouth; `focused`, `detective` share slight smirk.
   - **Arms:** `proud`, `bigYahu`, `champion` share hands-on-hips (`lines 1409-1415`); `celebrating`, `party` share raised waving arms (different wave speed: `11.0` vs `15.0`); `sleeping`, `bored` share resting arms.
   - **Brows:** `focused`, `strictGuard` share determined inward brows; `thinking`, `detective`, `confident` share asymmetric raised brow.
   - **Missing explicit motion cases:** `bigYahu`, `coffeeBreak`, and `champion` have **no** dedicated branches in `autoJump`, `autoTilt`, `autoSquash`, `bellShake`, `handSpeed`, `pupilX`, `pupilY`, or `_drawEyesAndBrows` — they inherit defaults.

---

## 3. Cutscene & `SaatyRigPose` Choreography

### 3.1 `SaatyRigPose` Fields (`lib/widgets/saaty_lottie.dart:54-82`)

| Field | Type | Default | Semantics |
|---|---|---|---|
| `mood` | `SaatyMood` | `SaatyMood.confident` | Overrides `defaultMood` |
| `bellShake` | `double` | `0.0` | `0..1` twin bell shake & ring arcs |
| `handSpeed` | `double` | `1.0` | `1.0` normal, `-14.0`/`-18.0` rapid rewind, `>1` fast forward |
| `visorDrop` | `double` | `0.0` | `0..1` sliding cyan/amber visor |
| `crownDrop` | `double` | `0.0` | `0..1` dropping golden crown |
| `sweatDrop` | `double` | `0.0` | `0..1` animated panic sweat drop |
| `jumpY` | `double` | `0.0` | Vertical offset relative to `size` (negative = up) |
| `squash` | `double` | `0.0` | `0` neutral, `>0` squash wide, `<0` stretch tall |
| `tilt` | `double` | `0.0` | Rotation in radians |
| `pupilX` | `double` | `0.0` | `-1..1` horizontal pupil offset |
| `pupilY` | `double` | `0.0` | `-1..1` vertical pupil offset |
| `blink` | `double` | `0.0` | `0` open, `1` closed |

### 3.2 `SaatyCutsceneOverlay` (`lib/widgets/saaty_cutscene_overlay.dart:393-446, 500-516`)

- **Duration:** `2600 ms` (`t ∈ [0.0, 1.0]`, line `355`)
- **Host widget:** `SaatyLottie(assetName: 'mascot_welcome.json', size: 158, accessoryKey: widget.accessoryKey, rigOverride: pose, interactive: true)`
- **Visibility gate:** Always visible except `treasureChest`, where `showSaaty = t >= 0.38` with `Curves.easeOutBack.transform(((t - 0.38) / 0.22).clamp(0, 1))` scale.
- **Unset fields:** `pupilX`, `pupilY`, and `blink` are left at default `0.0` in all 4 cutscenes (so Saaty never blinks during cutscenes).

| Cutscene Type | Phase Split | `mood` | `bellShake` | `handSpeed` | `visorDrop` | `crownDrop` | `sweatDrop` | `jumpY` | `squash` | `tilt` |
|---|---|---|---|---|---|---|---|---|---|---|
| `streakFlame` (`lines 397-405`) | `t < 0.25` / `t >= 0.25` (`ignited`) | `focused` → `celebrating` | `0.15` → `1.0 - ((t - 0.25) / 0.75).clamp(0, 0.7)` | `1.0` → `3.5` | `0.0` | `0.0` | `0.0` | `0` → `-sin((t-0.25)*4π).abs() * 0.08` | `0` → `sin(t*8π) * 0.04` | `0.0` |
| `pomodoroVictory` (`lines 406-420`) | `visor`: `t < 0.28` (`1.0`), fade out `0.28..0.50`; `cheering`: `t >= 0.32` | `focused` → `celebrating` | `0.0` → `0.6` | `6.0` → `2.5` | `1.0` → `1.0 - ((t-0.28)/0.22).clamp(0,1)` | If `cycleCompleted && t > 0.45`: `((t-0.45)/0.35).clamp(0,1)` else `0.0` | `0.0` | `0` → `-sin(t*5π).abs() * 0.06` | `0.0` | `0.0` |
| `streakRepair` (`lines 421-430`) | `rewinding`: `t < 0.52` / restored: `t >= 0.52` | `panicked` → `celebrating` | `0.95` → `0.55` | `-18.0` → `2.0` | `0.0` | `0.0` | `1.0` → `0.0` | `0` → `-sin((t-0.52)*4π).abs() * 0.08` | `0.0` | `sin(t*48) * 0.09` → `0` |
| `treasureChest` (`lines 431-443`) | `opened`: `t >= 0.42`; `crown`: `t >= 0.62` | `confident` → `celebrating` | `0.0` → `0.8` | `1.0` (default) | `0.0` | `t >= 0.62 ? ((t-0.62)/0.28).clamp(0,1) : 0.0` | `0.0` | `0` → `-sin(((t-0.42)/0.58).clamp(0,1)*3π).abs() * 0.09` | `0.0` | `0.0` |

### 3.3 `BigYahuCutsceneOverlay` Isolation Confirmation (`lib/widgets/big_yahu_cutscene.dart`)

- **Duration:** `8500 ms` (`_totalSec = 8.5`, line `70`); audio continues up to 22s until next global `PointerDownEvent` (`lines 20-52`).
- **Strictly isolated from standard Saa'o:**
  - Never accepts or passes `accessoryKey` (`SaatyLottie` calls at lines `282-292` and `308-317`).
  - Always forces `assetName: 'mascot_big_yahu.json'` and `moodOverride: SaatyMood.bigYahu`.
  - `_SaatyRigPainter` gives `bigYahu` a distinct **Royal White & Blue** palette (`_faceWhite` body, `#0038B8` horizontal bands, Star of David crest medal on top rim, `#60A5FA` pulsing aura ring — `saaty_lottie.dart:502-538, 936-955, 1012-1026`).
  - **Acts:**
    1. `0.0–1.8s`: Blackout + converging vortex + rotating seal + flickers (`SaatyLottie` hidden).
    2. `1.8–3.8s`: Burst + god rays + speed lines + `easeOutBack` entry (`bellShake: 0.95`, `handSpeed: 2.5`).
    3. `3.8–6.4s`: `3.8–5.3s` 1080° turbo spin (`handSpeed: 12.0`) with **2** motion-blur ghost `SaatyLottie` layers (`opacity: 0.16 / g`, `bellShake: 1.0`, `handSpeed: 10.0`); `5.3–6.4s` slow-mo hero flex (`bellShake: 0.35`, `handSpeed: 2.5`).
    4. `6.4–7.06s`: Anticipation pullback (`6.4–6.75s`) → `easeInExpo` rocket slam (`6.75–7.06s`) shrinking from `min(screenW * 0.86, 330.0)` to `78.0` into `badgeTarget` + damped screen shake (`7.05–7.75s`) & sparks.
    5. `7.06–8.5s`: Settled VFX decay; dialog auto-pops on completion.
- All other `SaatyRigPose` fields remain at default (`visorDrop=0`, `crownDrop=0`, `sweatDrop=0`, `jumpY=0`, `squash=0`, `tilt=0`, `pupilX=0`, `pupilY=0`, `blink=0`); motion is driven by wrapping `Transform` matrices.

---

## 4. Shop Accessories (9 Paid + Classic) & Country Flags (10)

### 4.1 Persistence, Serialization & Sync Keys (Backward-Compatibility Contract)

| Layer | Key / Field | Default | Merge / Migration Rule | Source |
|---|---|---|---|---|
| `AppSettings` field (equipped item) | `mascotAccessory` (`String`) | `''` | Equipped accessory OR flag key | `lib/models/app_models.dart:1431,1506,1750,1834` |
| `AppSettings` field (owned set) | `ownedShopItems` (`List<String>`) | `const []` | Entries formatted `'acc:$key'`, `'theme:$key'`, `'badge:$emoji'` | `lib/models/app_models.dart:1417,1492,1736,1818-1819` |
| `AppSettings` field (currency spent) | `spentXp` (`int`) | `0` | Incremented on purchase; never reduces level/league | `lib/models/app_models.dart:1416,1491,1735,1817` |
| Local `SharedPreferences` JSON blob | `'saaty_settings_v2'` | fresh `AppSettings` | Entire `AppSettings.toJson()` stored under one key | `lib/services/settings_service.dart:22` |
| `SettingsSyncCodec` — `syncedPrefs` | `'mascotAccessory'` | — | Last-write-wins (`remotePrefsUpdatedAt > localPrefsUpdatedAt`) | `lib/services/settings_sync_codec.dart:28,144-156` |
| `SettingsSyncCodec` — `wallet` | `'ownedShopItems'` | — | Order-preserving deduplicated **set union** | `lib/services/settings_sync_codec.dart:58,159-168` |
| `SettingsSyncCodec` — `wallet` | `'spentXp'` | — | `math.max(local, remote)` | `lib/services/settings_sync_codec.dart:60,170-175` |
| Supabase table | `public.saaty_user_prefs` | `{}` JSONB | **No dedicated SQL columns** — lives inside `prefs jsonb` (`mascotAccessory`) and `wallet jsonb` (`ownedShopItems`, `spentXp`) | `supabase/migrations/20261224000000_sync_tables.sql:42-48` |
| JSON backup export/restore | `data['settings']` | — | Serializes full `settings.toJson()` and restores via `AppSettings.fromJson` | `lib/services/backup_service.dart:29,47,171-174` |
| Achievement coupling | `treasure_collector` | tiers `1, 3, 6, 12` | Reads `settings.ownedShopItems.length` | `lib/services/achievement_service.dart:198,332-340` |

> Also persisted in the same `AppSettings` / `saaty_user_prefs` contract (for context): `themeColorKey` (default `'teal'`, `syncedPrefs`) and `avatarEmoji` (default `'🔥'`, `syncedPrefs`).

### 4.2 Vector Accessories (`ShopScreen._accessories`, `lib/screens/shop_screen.dart:43-54`)

| Key (`mascotAccessory`) | `ownedShopItems` ID | XP Price | Arabic Label | Arabic Subtitle | `SaatyLottie` Render Branch |
|---|---|---|---|---|---|
| `''` | `'acc:'` (free, always owned via `cost == 0`) | `0` | `ساعو الكلاسيكي` | `المظهر الأصلي بدون إكسسوار` | Default (no accessory) |
| `'visor'` | `'acc:visor'` | `550` | `قناع التركيز الضوئي` | `نظارة سيبرانية مضيئة بالسيان` | `visorDrop = 1.0` (`line 417`) |
| `'halo'` | `'acc:halo'` | `700` | `هالة الطاقة الذهبية` | `هالة نورانية تطفو فوق ساعو` | Step 3 halo oval (`line 478`) |
| `'shades'` | `'acc:shades'` | `850` | `نظارة شمس كوول 😎` | `ستايل واثق ورايق بعد الإنجاز` | `_drawExtraAccessory` (`line 651`) |
| `'crown'` | `'acc:crown'` | `900` | `تاج الإنجاز الذهبي 👑` | `تاج ملكي مرصّع بالياقوت` | `crownDrop = 1.0` (`line 423`) |
| `'scarf'` | `'acc:scarf'` | `1000` | `وشاح الأبطال الدافئ 🧣` | `وشاح قرمزي أنيق حول الرقبة` | `_drawExtraAccessory` (`line 772`) |
| `'headphones'` | `'acc:headphones'` | `1100` | `سماعة الاستوديو 🎧` | `سماعة عزل ضوضاء للتركيز العميق` | `_drawExtraAccessory` (`line 682`) |
| `'grad_cap'` | `'acc:grad_cap'` | `1250` | `قبعة الامتياز 🎓` | `لأبطال المذاكرة والتفوق` | `_drawExtraAccessory` (`line 716`) |
| `'wizard'` | `'acc:wizard'` | `1500` | `قبعة الساحر النجمية 🧙` | `قبعة سحرية مرصّعة بالنجوم` | `_drawExtraAccessory` (`line 747`) |
| `'wings'` | `'acc:wings'` | `2500` | `أجنحة الماس الأسطورية 🪽` | `أندر إكسسوار في المتجر!` | `_drawDiamondWings` behind body (`line 473`) |

### 4.3 Country Flags (`ShopScreen._flags`, `lib/screens/shop_screen.dart:56-67`)

All 10 flags share `mascotAccessory` with accessories (mutually exclusive — equipping a flag unequips any accessory and vice versa) and render via `_drawCountryFlag` (`lib/widgets/saaty_lottie.dart:820-919`).

| Key (`mascotAccessory`) | `ownedShopItems` ID | XP Price | Arabic Label | Arabic Subtitle |
|---|---|---|---|---|
| `'flag_eg'` | `'acc:flag_eg'` | `1600` | `ساعو بعلم مصر 🇪🇬` | `يرفع علم مصر بفخر أثناء التركيز` |
| `'flag_ps'` | `'acc:flag_ps'` | `1600` | `ساعو بعلم فلسطين 🇵🇸` | `يرفع علم فلسطين في كل إنجاز` |
| `'flag_sa'` | `'acc:flag_sa'` | `1800` | `ساعو بعلم السعودية 🇸🇦` | `علم المملكة الأخضر برفقة ساعو` |
| `'flag_ae'` | `'acc:flag_ae'` | `1800` | `ساعو بعلم الإمارات 🇦🇪` | `إصدار خاص بعلم الإمارات` |
| `'flag_ma'` | `'acc:flag_ma'` | `1600` | `ساعو بعلم المغرب 🇲🇦` | `يرفع علم المغرب مع ساعو` |
| `'flag_jp'` | `'acc:flag_jp'` | `2000` | `ساعو بعلم اليابان 🇯🇵` | `روح الانضباط الياباني في المذاكرة` |
| `'flag_kr'` | `'acc:flag_kr'` | `2000` | `ساعو بعلم كوريا 🇰🇷` | `تركيز عالي على الطريقة الكورية` |
| `'flag_de'` | `'acc:flag_de'` | `1900` | `ساعو بعلم ألمانيا 🇩🇪` | `دقة والتزام بالوقت الألماني` |
| `'flag_br'` | `'acc:flag_br'` | `2100` | `ساعو بعلم البرازيل 🇧🇷` | `حماس وطاقة إيجابية للجلسات` |
| `'flag_it'` | `'acc:flag_it'` | `1900` | `ساعو بعلم إيطاليا 🇮🇹` | `موطن تقنية البومودورو الأصلية!` |

### 4.4 `ShopScreen` Previews & `SaatyLottie._resolveAccessory()` Behavior

- **ShopScreen previews** (`lib/screens/shop_screen.dart`):
  - Hero: `mascot_party.json`, `size: 136`, `interactive: true`, `accessoryKey: s.mascotAccessory` (`line 270`).
  - Accessories: `mascot_welcome.json`, `size: 50`, `accessoryKey: key` (`line 395`).
  - Flags: `mascot_proud.json`, `size: 54`, `accessoryKey: key` (`line 443`).
  - Note: Buying classic (`key == ''`) calls `_buyOrEquip` with `cost: 0, alreadyOwned: true, ownedItemId: 'acc:'` which appends `'acc:'` to `ownedShopItems` (`lines 103-110, 382-383`). That increments `ownedShopItems.length` (and therefore `treasure_collector`) if the user switches away from a paid item back to classic!
- **`_resolveAccessory()` resolution order** (`lib/widgets/saaty_lottie.dart:229-261`):
  1. Takes `widget.accessoryKey` if non-empty, else legacy `widget._legacyAccessory` (`accessoryEmoji`).
  2. Exact match against the 19-item `valid` set (9 paid accessories + 10 flags).
  3. Legacy emoji map: `'👑' → 'crown'`, `'😎' → 'shades'`, `'🎉' → 'halo'`.
  4. `widget.assetName.toLowerCase()` fallback: `.contains('crown') → 'crown'`, `.contains('visor') → 'visor'`, `.contains('halo') → 'halo'`.
  5. Otherwise `''`.
- **Visor suppression rule** (`lib/widgets/saaty_lottie.dart:413-422`): During `focused` / `strictGuard`, the default focus visor drops **only** when `accessory == 'visor'` or `accessory.isEmpty`. Any other equipped accessory or flag suppresses the automatic focus visor so the purchased item remains visible.

---

## 5. Android Widget Linkage (`WidgetService` ↔ `android_config/`)

### 5.1 Values Pushed by `WidgetService.updateHomeWidget()` (`lib/services/widget_service.dart:40-92`)

Called from `lib/services/notification_service.dart:50` and `lib/state/app_controller.dart:661`. (`syncFocusWidget` at `app_controller.dart:327` does **not** write any mood keys.)

`isLateNight = now.hour >= 23 || now.hour < 6`; `daysWord = streakDays == 1 ? 'يوم' : 'أيام'`.

| SharedPrefs Key | Possible Values | Exact Condition & `saaty_mood_text` Copy |
|---|---|---|
| `saaty_mood` | `'focused'` | `isFocusingNow` → `'وضع التركيز شغّال — كمّل يا بطل ⚡'` |
| `saaty_mood` | `'sleeping'` | `isLateNight` → `todayEntries.isNotEmpty ? 'يوم رائع! ساعو بيستعد للنوم 😴' : 'وقت الراحة.. نتقابل بكرة بنشاط 🌙'` |
| `saaty_mood` | `'focused'` | `focusMinutesToday >= 45 && todayEntries.isNotEmpty` → `'أداء ناري! $focusMinutesToday د تركيز اليوم ⚡'` |
| `saaty_mood` | `'happy'` | `todayEntries.isNotEmpty` → `streakDays > 0 ? 'عاش! سلسلتك $streakDays $daysWord مستمرة 🔥' : 'عاش! سجّلت ${todayEntries.length} ساعات اليوم 🔥'` |
| `saaty_mood` | `'worried'` | `streakDays > 0 && now.hour >= 14` → `'سلسلتك $streakDays $daysWord في خطر! سجّل دلوقتي ⏳'` |
| `saaty_mood` | `'worried'` | `streakDays > 0` → `'حافظ على سلسلتك ($streakDays $daysWord) اليوم ⏳'` |
| `saaty_mood` | `'sad'` | `entries.isNotEmpty \|\| now.hour >= 13` → `'ساعو مستنيك.. سجّل أول ساعة اليوم!'` |
| `saaty_mood` | `'happy'` | else → `'صباح النشاط! ابدأ سلسلتك الأولى 🔥'` |
| `saaty_focus_mood` | `'sleeping'` \| `'focused'` \| `'worried'` | `isLateNight ? 'sleeping' : (isFocusingNow \|\| focusMinutesToday > 0 \|\| todayEntries.isNotEmpty) ? 'focused' : (streakDays > 0 ? 'worried' : 'focused')` |
| `saaty_streak_mood` | `'sleeping'` \| `'happy'` \| `'worried'` \| `'sad'` | `isLateNight ? 'sleeping' : todayEntries.isNotEmpty ? 'happy' : (streakDays > 0 ? 'worried' : 'sad')` |
| `saaty_mood_text` | Arabic string | Paired with `saaty_mood` conditions above |

### 5.2 Actual Consumption in `android_config/`

| Android Component | File | Mood Keys Read | Mascot Asset Used |
|---|---|---|---|
| **Focus Widget** | `android_config/SaatyFocusWidgetProvider.kt.tmpl:70-78` | Reads `saaty_focus_mood` (fallback `saaty_mood`, default `"focused"`) | Maps `'focused'` → `widget_mascot_focused`, `'sleeping'` → `widget_mascot_sleeping`, `'worried'` → `widget_mascot_worried`, `'sad'` → `widget_mascot_sad`, `else` (`'happy'`) → `widget_mascot_happy` (`50×50 dp`, `saaty_focus_widget.xml:15-19`) |
| **Home Widget (4×2)** | `android_config/SaatyHomeWidgetProvider.kt.tmpl` | **NONE** (replaced by `#168` watch-face `saaty_face_step` arc drawable) | None |
| **Streak Widget (2×2)** | `android_config/SaatyStreakWidgetProvider.kt.tmpl` | **NONE** (replaced by `#168` watch-face `saaty_face_step` arc drawable) | None |
| **Overlay Check-in** | `android_config/SaatyOverlayCheckinService.kt.tmpl:129` | **NONE** | Hardcoded `R.drawable.widget_mascot_happy` (`46×46 dp`) |

> Note: `saaty_focus_mood` never emits `'sad'` or `'happy'`, so `widget_mascot_sad` and `widget_mascot_happy` are only reachable in `SaatyFocusWidgetProvider` if `saaty_focus_mood` is unset and it falls back to `saaty_mood`. None of the Android drawables reflect `mascotAccessory` or Light/Dark mode (focus widget uses dark card `@drawable/widget_bg_dark`).

---

## 6. Notable Surprises & Watch-outs for Downstream Work (`#207`)

1. **`SaatyMood.relaxed` is unreachable** in `_resolveMood()` (`'relax'` routes to `stretching`).
2. **Stale `"14"` mood count** appears in 3 comments in `saaty_lottie.dart` and 3 comments/UI strings in `saaty_cutscene_overlay.dart`.
3. **Classic accessory `'acc:'` bug:** Re-equipping classic (`''`) after a paid item writes `'acc:'` into `ownedShopItems`, inflating `ownedShopItems.length` and `treasure_collector` progress by 1.
4. **3 legacy `accessoryEmoji:` callers** remain (`home_cinema_view.dart:513`, `home_summary_banner.dart:52`, `summary_dashboard_screen.dart:144`).
5. **Android mood key drift:** `saaty_streak_mood` and `saaty_mood_text` are write-only orphans after `#168`; only `saaty_focus_mood` (with `saaty_mood` fallback) drives `widget_mascot_*.xml`.
6. **Zero theme awareness in `_SaatyRigPainter`:** Any Light/Dark contrast work must account for hardcoded white face, dark ink, floor shadow, and white coffee steam.
7. **`BigYahu` is fully isolated** (no `accessoryKey`, own Royal White & Blue palette, own 8.5s cutscene).
8. **No dedicated Supabase columns** for shop/mascot keys — all 3 (`mascotAccessory`, `ownedShopItems`, `spentXp`) ride inside `public.saaty_user_prefs.{prefs,wallet}` JSONB and `'saaty_settings_v2'` locally.
9. **`showShowcaseSheet` and `showMoodGallerySheet` have no in-app trigger** in `lib/` (only tests).
10. **Non-obvious mood mapping on `mascot_hourly_nudge.json`** (`panicked` during onboarding/tour) and **`mascot_happy.json`** (`confident` fallback).
