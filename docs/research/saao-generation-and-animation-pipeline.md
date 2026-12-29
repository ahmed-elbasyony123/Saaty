# Research: AI and Programmatic Pipelines for Duolingo-Grade `Saa'o` Generation and Flutter Animation

- **Ticket**: `ahmed-elbasyony123/Saaty#203` (under map `#202`)
- **Date**: 2026-12-29
- **Scope**: Evaluate solo/AI-reproducible authoring and rendering pipelines for the redesigned **`Saa'o` (`ساعو`)** mascot across in-app Flutter views (Android + Windows, Flutter 3.35.7), 60fps cutscenes, 9 Shop accessories, 10 country flags, and static lossless WebPs for the Android **Streak Widget**, within a `≤ 2–3 MB` total asset budget.

---

## Executive Summary

No single tool cleanly solves both **mature Duolingo-grade character craft** and **zero-bloat 60fps interactive compositing** without trade-offs. The core tension is authoring fidelity vs. cross-mood/accessory consistency vs. Flutter binary/RAM overhead:

| Pipeline | Visual Craft Ceiling (Mature, Non-Childish) | Cross-Mood & Accessory Consistency | 9 Accessories + 10 Flags | Android + Windows (Flutter 3.35.7) | Native Binary / Asset Overhead | Static Streak Widget WebPs | Solo / AI Maintainability |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **1. AI Image Gen (Nano Banana 2.1)** → WebP + layered Flutter | **High** (illustrative shading, soft light, rich materials) | **Medium** (reference images help, micro-drift across poses/angles) | Poor if baked per combo; **Good** if body & accessories exported separately | Native `Image.asset` (zero new deps); watch `MultiFrameCodec` RAM for anim WebP | `~0` binary overhead; `~0.5–2.2 MB` WebP assets | **Direct** (needs alpha extraction!) | **High** (scriptable via API/CLI, needs QA gate for alpha halos & drift) |
| **2. Headless Blender (`bpy`)** → 2D cel/stylized renders | **Very High** (true volume, rim light, consistent proportions) | **Highest** (single 3D rig drives every mood, angle, and shadow) | **Highest** (real 3D attachment sockets & occlusion) | Offline render → WebP/sprites/layers (`glTF` drops toon shaders) | `~0` binary overhead; `~0.5–2.0 MB` WebP assets | **Direct** (native RGBA PNG → lossless WebP) | **Medium** (harder initial `.blend`/mesh sculpting via code alone; trivial once rig exists) |
| **3A. Rive (`rive` + Rive CLI / RML / Luau)** | **Very High** (Duolingo's own production tech) | **Highest** (shared vector rig + bones + State Machines) | **High** (toggleable layers/slots/data binding) | Supported (`rive` `0.15.0`, Flutter `>=3.32.0`) | **`+~2–3 MB` per Android ABI** (stripped; larger unstripped) + paid plan to drop splash screen | Indirect (must rasterize poses to static WebP externally) | **Medium–High** (new Rive CLI + RML is text/AI-friendly, **but** paid export catch) |
| **3B. Lottie (`lottie` `3.8.2`)** | **Medium** (flat/gradient vector shapes, no AE effects) | **Medium–Low** (no runtime expressions or bone constraints) | **Poor** (cumbersome to swap 9×10 combos inside AE JSON) | Pure Dart, Flutter `>=3.35.0`, Android + Windows | `~0` native bloat; tiny JSON files | Indirect (must rasterize poses externally) | **Low** (AE-centric schema; painful to author complex character rigs programmatically) |
| **3C. Upgraded `CustomPainter` / `flutter_svg`** | **Low–Medium** (code-drawn Béziers rarely reach Duolingo polish) | **High** (single parametric Dart rig) | **High** (native code anchors & z-order) | Pure Dart (zero native deps; `flutter_svg` `2.6.0` + `vector_graphics` `1.3.0`) | `~0` binary bloat; minimal asset bytes | Indirect (must rasterize offscreen to WebP) | **High** for devs, **Low** for Duolingo-level shading/lighting |
| **Hybrid (Recommended for `#205` to prototype)** | **Very High** | **High** | **High** (separate anchor-registered layers or 3D-socket renders) | Native Flutter `Image.asset` + `CustomPainter`/Transform rig | **`~0` native binary bloat; `≤ 1.5–2.5 MB` WebP** | **First-class** (same source renders/masters) | **High** |

### Bottom-Line Recommendation
1. **Do NOT use Lottie** for `Saa'o` — its After Effects JSON model is a poor fit for solo/AI organic rigging and multi-accessory compositing.
2. **Adopt a Hybrid Layered-WebP + Flutter Rig Pipeline (Pipeline 1 or Pipeline 2 → Flutter `Transform`/`CustomPainter` rig) as the default zero-cost, zero-binary-bloat path**:
   - **Authoring masters**: Test **AI generation (Nano Banana 2.1)** for rapid mature concept exploration and stylized illustrated layers (plus **Blender** if we need guaranteed mathematical 3D occlusion/pose consistency across moods and accessories).
   - **Runtime animation (60fps, Android + Windows)**: Rig **modular transparent WebP parts** (body, eyes/brows/mouth overlays, accessories, flags) inside a lightweight Flutter `Transform` / `CustomPainter` puppet driven by `SaatyRigPose`-style spring/squash-stretch/blink/tilt curves — keeping **`0 MB` native runtime bloat**, full **60fps**, instant **9×10 accessory/flag compositing**, and **zero splash-screen/licensing cost**.
   - **Android Streak Widget**: Export the exact 6 canonical mood hero poses straight to **static lossless/lossy+alpha WebPs** from the same master pipeline, fully honoring ADR 0001.
3. **Keep Rive (`rive` `0.15.0` + Rive CLI / RML) as a clearly priced upgrade option**, only worth adopting if prototyping (`#205`) proves layered WebPs cannot hit the desired Duolingo deformation/expression bar AND the owner accepts: (a) **`+$9/seat/mo` annual (`$17/mo` monthly)** for Rive Cadet to remove the free-tier runtime splash screen, and (b) **`~2–3 MB` per Android ABI** (requires AAB / `--split-per-abi`) for `rive_native` plus Android 15/16 KB page-size alignment checks.

---

## Baseline & Local Environment Audit

### Repo Constraints (Verified Locally)
- **Toolchain**: `pubspec.yaml` specifies `sdk: '>=3.9.0 <4.0.0'`, `flutter: '>=3.35.0'` (local environment verified **Flutter 3.35.7 / Dart 3.9.2**, channel `stable`).
- **Existing Animation/Vector Packages**: None — neither `rive`, `lottie`, nor `flutter_svg` is currently in `pubspec.yaml`.
- **Canonical Identity (`GLOSSARY.md`)**: Product is **Saaty** (`ساعتي`); mascot is **`Saa'o` (`ساعو`)**. Among Android home-screen widgets, `Saa'o` belongs **exclusively to the Streak Widget**.
- **Existing Mascot Surface**:
  - `lib/widgets/saaty_lottie.dart` (`1,779` lines): pure `CustomPainter` puppet (despite the class name). Declares **17 `SaatyMood` enum values** (stale doc comment says "14") and recognizes 9 accessory keys.
  - `lib/widgets/saaty_cutscene_overlay.dart` (`1,208` lines): drives 4 cutscenes (`streakFlame`, `pomodoroVictory`, `streakRepair`, `treasureChest`) via `SaatyRigPose`.
  - `lib/screens/shop_screen.dart`: sells **9 XP accessories** (`visor`, `halo`, `shades`, `crown`, `scarf`, `headphones`, `grad_cap`, `wizard`, `wings`) and **10 country flags** (`flag_eg`, `flag_ps`, `flag_sa`, `flag_ae`, `flag_ma`, `flag_jp`, `flag_kr`, `flag_de`, `flag_br`, `flag_it`).
  - **23 `SaatyLottie(` call sites** across **12 files** under `lib/`.
- **Android Streak Widget ADR (`docs/adr/0001-android-widget-xml-remoteviews-and-webp-assets.md`)**:
  - Standardized on native XML `RemoteViews` + **APK-bundled static lossless/transparent WebPs** for `Saa'o` (Streak Widget only).
  - Explicitly rejects Jetpack Glance, XML `<vector>` hero art (inconsistent OEM inflation of shaded art), and runtime `setImageViewBitmap` / `FileProvider` URIs (1 MB Binder IPC cap + Android 17 `mMaxWidgetBitmapMemory`).
  - `RemoteViews` **cannot** run Rive, Lottie, animated WebP, or `CustomPainter` — so **every** pipeline must still export **static transparent WebP files** for the 6 Streak Widget moods.

### Local Tooling Audit (Read-Only Check)

| Tool / Library | Status | Verified Details |
| --- | --- | --- |
| `blender` | **Not installed** | Installable via `winget`: `BlenderFoundation.Blender` (`5.3.1`), `BlenderFoundation.Blender.LTS.4.5` (`4.5.10`), `BlenderFoundation.Blender.LTS.4.2` (`4.2.16`) |
| `python` | Installed | `Python 3.13.7` (`C:\Users\ahmct\AppData\Local\Programs\Python\Python313\python.exe`) |
| Python packages | Partial | `PIL` (**`webp: True`**), `numpy`, `lxml`, `scipy` installed; `cv2`, `rembg`, `cairosvg`, `svgwrite`, `skimage`, `google.genai` **not installed** |
| `ffmpeg` / `ffprobe` | Installed | `ffmpeg 2026-03-26 full_build` (gyan.dev) — includes **`libwebp`** and **`libwebp_anim`** encoders |
| `cwebp` / `webpmux` / `img2webp` | Not installed | Redundant for now because `ffmpeg` (`libwebp`/`libwebp_anim`) and `PIL` (`webp`) are available |
| `inkscape` / `gimp` / `magick` / `godot` | Not installed | Not required unless SVG rasterization or manual editing is chosen |
| `node` / `npm` | Installed | `C:\Program Files\nodejs\node.exe` |
| `winget` | Installed | Available for one-command Blender / CLI installs (`choco` not installed) |
| Free disk space | Sufficient | `C:` `28.2 GB`, `E:` `51.4 GB` |

---

## Pipeline 1: AI Image Generation (Nano Banana / Gemini Image Models)

### Primary-Source Facts
- **Current recommended model**: **Gemini Nano Banana 2.1** (`gemini-nano-banana-2.1`, GA October 6, 2026), replacing deprecated `gemini-3.1-flash-image` (Nano Banana 2). Other options in the family include `gemini-3-pro-image` (Nano Banana Pro, Reasoning/"Thinking" for complex brand consistency) and `gemini-3.1-flash-lite-image` (cheaper/faster, weaker multi-reference consistency).
- **Pricing (`gemini-nano-banana-2.1`)**:
  - Standard: `$30.00 / 1M` image output tokens ≈ **`$0.0336` per 1K (`1024×1024`)**, `$0.0504` per 2K, `$0.113` per 4K image.
  - Batch: **`$0.0168` per 1K**, `$0.0252` per 2K, `$0.0567` per 4K image.
  - Input tokens: `$1.50 / 1M` Standard (`$0.75 / 1M` Batch).
  - All generated images embed a **SynthID watermark**.
- **Character consistency**: Google's official guide recommends **iterative multi-turn editing** and **passing previously generated reference images back in subsequent prompts** to maintain character proportions and style across angles/poses.
- **Transparency limitation (Critical Verified Catch)**: Neither the **Gemini Developer API Interactions OpenAPI v1** schema (`ImageResponseFormat`: `aspect_ratio`, `delivery`, `image_size`, `mime_type`, `type`) nor **Discovery v1** (`ImageConfig`: `aspectRatio`, `imageSize`) exposes a `background: "transparent"` parameter. Generated assets come back **opaque**, so every pose/accessory exported for Flutter or the Streak Widget **must** pass through a deterministic background-removal step (e.g., solid chroma background + Python/NumPy/Pillow flood-fill & edge defringing, or an offline matting model like `rembg`). *(Note: Google Cloud/Vertex docs reference `imageConfig.background` for raster layer decomposition in specific endpoints, but it is not part of the Gemini Developer API OpenAPI v1/Discovery v1 schema verified here.)*

### Fit Assessment
- **Craft ceiling**: Very high — excels at sleek, modern, mature tactile lighting (Duolingo-adjacent vinyl/clay/soft-3D 2D aesthetic) without looking flat or childish.
- **Weaknesses**:
  - **Micro-drift across moods**: Even with reference conditioning, line weight, rim-light angle, or silhouette width can shift slightly between 6–10 moods, making a strict QA overlay check mandatory.
  - **Accessories & flags**: Generating `N moods × 9 accessories × 10 flags` baked is combinatorially infeasible and blows the `2–3 MB` budget. Generating **isolated accessory/flag overlays** on a fixed reference silhouette + compositing in Flutter avoids combinatorial blowup, though perspective alignment on dramatic poses requires care.
  - **Animation**: AI still outputs discrete frames rather than continuous vector bones. **Animated WebP** works in Flutter, **but** Flutter's default `MultiFrameCodec` **ignores `cacheWidth`/`cacheHeight`** and decodes full-resolution frames into RAM. A **modular layered WebP puppet** (static body + separate eyes/brows/mouth/accessory WebPs animated via Flutter `Transform` / squash-and-stretch / blink / tilt) or a **single-frame sprite sheet** (which *does* respect `cacheWidth`/`cacheHeight`) is dramatically leaner and smoother at 60fps.
- **Best use**: Concept sheets, canonical base body + expression overlays + isolated accessory art, and high-craft **Streak Widget** hero stills.

---

## Pipeline 2: Headless Blender (`bpy` Python Scripting)

### Primary-Source Facts
- **Local availability**: Not currently installed, but trivially installable via `winget install BlenderFoundation.Blender.LTS.4.5` (`4.5.10` LTS) or `BlenderFoundation.Blender` (`5.3.1`).
- **Breaking engine ID shift**:
  - Blender `4.2`–`4.5` LTS: `bpy.context.scene.render.engine = 'BLENDER_EEVEE_NEXT'`
  - Blender `5.0+`: renamed back to **`'BLENDER_EEVEE'`** (scripts must branch on `bpy.app.version` if spanning 4.x and 5.x).
- **Critical Windows headless constraint**:
  - **EEVEE requires an active GPU graphics context.** On headless Linux, `EGL` (`EGL_PLATFORM=surfaceless`) can render without a display; on **Windows**, strictly headless background EEVEE rendering can fail when no display/GPU context is available (running from an interactive desktop session works when a GPU driver is present, or use **Cycles on CPU** via `-- --cycles-device CPU`, which runs cleanly headless everywhere at slower per-frame times).
- **RGBA / Toon shading**:
  - Transparent exports use `scene.render.film_transparent = True`, `image_settings.file_format = 'PNG'`, `color_mode = 'RGBA'`, then encode to WebP via `ffmpeg` (`libwebp` / `libwebp_anim`) or Pillow.
  - With `Shader to RGB` (EEVEE NPR/toon workflows), alpha pass-through must be routed cleanly via `ALPHA_BLEND` / `Mix Shader` with `Transparent BSDF` rather than relying on `Shader to RGB` to preserve alpha automatically.
- **glTF 2.0 limitation**: Blender's glTF 2.0 exporter supports **PBR `Principled BSDF` materials only** (plus `KHR_materials_unlit` for flat shadeless colors). Custom **toon/cel shaders (`Shader to RGB`, `ColorRamp`, procedural nodes) do NOT export to glTF 2.0** — they must be baked to flat UV image textures, which kills dynamic lighting. Therefore Blender is strictly an **offline renderer** for Saaty (producing crisp WebPs/sprite sheets), not a real-time Flutter 3D runtime asset source.

### Fit Assessment
- **Strengths**:
  - **Unbeatable consistency**: One 3D rig guarantees identical proportions, lighting angle, silhouette thickness, and camera framing across every mood, every Streak Widget background, all **9 accessories**, and all **10 flags** (with real 3D occlusion — e.g., headphones hugging the body, scarf wrapping the neck, halo floating behind/above!).
  - **Exact RGBA alpha**: Zero chroma-key halo artifacts on `#FF9600` amber, `#FF4B4B` coral-red, `#1CB0F6` icy blue, `#1E1B4B` night indigo, `#0D9488` teal, or `#334155` slate.
  - **Zero runtime native bloat**: Flutter ships only compressed WebPs/sprite sheets.
- **Weakness**:
  - **Authoring bottleneck**: Writing an organic, Duolingo-grade stylized character mesh purely via `bpy` Python primitives (without a human sculptor or base `.blend` model) is slow and risks looking sterile/geometric unless carefully sculpted or imported from a base mesh (e.g., AI concept sheet → modeled/refined once in Blender, then scripted forever for poses/exports).

---

## Pipeline 3: Vector / Rive / Lottie / Flutter `CustomPainter` / `flutter_svg`

### 3A. Rive (`rive` + Rive CLI / RML / Luau)
Duolingo itself publicly uses **Rive** for its interactive vector rigs, State Machines, and real-time expressions — which makes Rive the benchmark reference.

**Major 2026 capability change (Primary-Source Verified):**
- **Programmatic authoring without the GUI editor now exists.** Rive ships the official **Rive CLI** (Windows install: `irm https://releases.rive.app/cli/install.ps1 | iex`), compiling human-readable **RML (Rive Markup Language)** XML files (`scene.rml`), embedded **Luau scripts** (`.luau`), WGSL shaders, and image/font assets directly into production `.riv` files via `rive build` (no account required for local builds; supports bones, meshes, constraints, keyframe timelines, and State Machines).
- **Flutter 3.35.7 compatibility**: `rive` **`0.15.0`** (with `rive_native` `0.2.0`) requires `flutter: >=3.32.0`, `sdk: >=3.8.0 <4.0.0`, and supports **Android and Windows** (plus optional experimental Android Vulkan backend in `0.15.0`, falling back to OpenGL ES).

**Two hard costs / caveats verified on `rive.app` and `rive-app/rive-flutter`:**
1. **Splash-screen licensing gate**: Rive's **Free plan (`$0`)** allows unlimited local CLI builds, **but free-tier runtime exports include a Rive splash screen/watermark**. Removing it requires **Cadet (`$9/seat/mo` billed annually, or `$17/mo` monthly)** (also raises CLI publish/push limits from 50/mo to 500/mo).
2. **Native C++ runtime binary size (`rive_native`)**: Rive `0.14.0+` replaced the pure Dart runtime with a C++ FFI runtime. Community measurements on `rive-app/rive-flutter` report **`~2–3 MB` per Android ABI** when stripped (and up to `~12 MB`/ABI unstripped, inflating universal APKs dramatically unless shipping **AAB** or `flutter build apk --split-per-abi`). Also requires attention to **Android 15+ 16 KB page-size alignment** for `librive_text.so` / native libraries (NDK r27/r28 flags).

**Additional constraint**: Rive still cannot run inside Android `RemoteViews`, so static WebP exports are still required for the **Streak Widget**.

### 3B. Lottie (`lottie` `3.8.2`)
- **Compatibility**: Pure Dart player, `lottie: ^3.8.2` supports **Flutter `>=3.35.0` / Dart `^3.9.0`**, Android + Windows, zero native binary bloat.
- **Why it falls short here**:
  - The Lottie JSON schema mirrors **Adobe After Effects** — cryptic 1–2-char keys, **no runtime expression engine**, **no blur/glow/drop-shadow/layer-style parity**, **limited 3D camera support**, and **no State Machine** for interactive tap/drag/mood blending.
  - Programmatic Python generators (e.g., `lottie-python`) must pre-bake every motion curve into raw keyframes; swapping 9 Shop accessories + 10 country flags cleanly inside a character Lottie file is fragile and defeats the maintainability goal.
  - Embedding raster PNGs inside Lottie JSON bloats files via Base64 and causes mobile memory spikes.

### 3C. Upgraded Flutter `CustomPainter` / `flutter_svg`
- **Compatibility**: `CustomPainter` needs zero packages; `flutter_svg: ^2.6.0` + `vector_graphics: ^1.3.0` fully support **Android + Windows** on Flutter 3.35+ (precompiled binary vector format via `vector_graphics_compiler`).
- **Strengths**: Zero native binary bloat, infinite resolution sharpness (`40px` chips → `220px+` cutscenes), exact 60fps programmatic choreography, trivial accessory/flag anchor math (already proven in `SaatyLottie` + `SaatyCutsceneOverlay`).
- **Limitation**: Pure code-authored vector art has the lowest **visual craft ceiling** for a mature, Duolingo-grade character (soft subsurface lighting, subtle ambient occlusion, sculpted tactile edges, and expressive asymmetry are very hard for solo/AI code to author cleanly without visual tooling).

---

## Asset Budget & Memory Analysis (`≤ 2–3 MB` Total)

From Google's official **WebP specification** (`developers.google.com/speed/webp`):
- **Lossless WebP**: ~`26%` smaller than PNG; adding 8-bit alpha adds ~`22%` bytes over opaque lossless.
- **Lossy WebP + lossless 8-bit Alpha**: **Up to `3×` smaller than PNG** while keeping razor-sharp alpha edges — often the sweet spot for shaded 2D character masters over `≤ 2–3 MB` budgets!

### Estimated Footprint (Illustrative Target: `512×512` In-App Masters + `384×384` Widget Stills)

| Asset Class | Count (Post-Consolidation) | Format | Est. Size / File | Subtotal |
| --- | --- | --- | --- | --- |
| Canonical `Saa'o` body/mood base poses | ~6–8 poses | Lossy WebP (q85–90) + lossless alpha | 35–75 KB | `0.25–0.60 MB` |
| Facial expression overlays (eyes/brows/mouth) | ~12–16 small crops | Lossless WebP + alpha | 5–12 KB | `0.08–0.19 MB` |
| Shop accessories (`visor`..`wings`) | 9 items | Lossy/lossless WebP + alpha | 12–28 KB | `0.11–0.25 MB` |
| Country flags (mini badge/pennant) | 10 items | Lossless WebP (or simple SVG/`CustomPainter`) | 4–10 KB | `0.04–0.10 MB` |
| Android **Streak Widget** static stills (bundled in `res/drawable-*`) | 6 mood poses | Lossless or q90+alpha WebP (`~320–384px`) | 25–60 KB | `0.15–0.36 MB` |
| Optional cutscene sprite sheet (single key action, e.g., streak flame loop) | 1–2 sheets (`1024×1024` or `1536×1024`) | Lossy q85 + alpha WebP | 150–350 KB | `0.30–0.70 MB` |
| **Total Mascot Asset Footprint (Hybrid Pipeline)** | — | — | — | **`~0.9–2.2 MB`** (comfortably under `3 MB`, **`0 MB` native binary overhead**) |

> **Memory guardrails (Flutter Impeller/Skia)**:
> - Prefer **static WebP layers** or **single-frame sprite sheets** over multi-frame animated WebP for in-app loops, because Flutter's `Image.asset` `MultiFrameCodec` ignores `cacheWidth` / `cacheHeight` on animated WebPs and decodes all frames at full resolution into RAM.
> - Use `cacheWidth`/`cacheHeight` sized to `displaySize × devicePixelRatio` so `40px` header chips do not hold `512×512` textures in GPU VRAM.
> - Note Android `res/drawable` **Streak Widget** WebPs are copied by `scripts/setup_android.py` and kept by `android_config/keep.xml` (per ADR 0001); keep them compact so RemoteViews stays well under Android's Binder / `mMaxWidgetBitmapMemory` caps.

---

## Recommended Path Forward (Two Viable Options for `#204` & `#205`)

### Recommended Default — **Hybrid Layered-WebP + Flutter Rig** (`$0/mo`, `0 MB` native bloat)
1. **Concept & Master Art (`#204`)**: Use **Gemini Nano Banana 2.1** (reference-conditioned multi-turn workflow) to lock a mature, non-childish `Saa'o` design sheet — front/3-quarter hero pose, proportions, color palette, and contrast check on all 6 Streak Widget backgrounds.
2. **Production Masters (`#205` prototype decides which source wins)**:
   - **Track A (Fastest, AI-only)**: Generate clean base poses + isolated expression/accessory plates on a uniform chroma background → run a repo Python script (`PIL` + `numpy` + `scipy` already installed; optionally add `rembg` later) to strip background, defringe edges, crop with consistent anchor bounds, and encode WebPs via `ffmpeg` (`libwebp`) or Pillow.
   - **Track B (Highest Consistency, Blender-assisted)**: Install `BlenderFoundation.Blender.LTS.4.5` via `winget`, build/refine one stylized 3D `Saa'o` rig once, then drive a `bpy` Python export script to render exact RGBA PNGs for every canonical mood, all 9 accessories (true 3D occlusion), 10 flags, and the 6 Streak Widget stills → batch-encode to WebP via `ffmpeg`.
3. **Runtime Engine (Flutter Android + Windows)**: Replace the legacy vector body inside `SaatyLottie` with a **layered Flutter rig** (`Stack` + `Transform` + `CustomPainter` anchor table + `SaatyRigPose` spring/squash/tilt/blink/glow/particle curves). Keep `CustomPainter` for procedural FX (flame sparks, glow halos, visor sweep beam, confetti, Zzz bubbles) so cutscenes feel alive at **60fps** on Android + Windows with zero extra native binaries.

### Optional Upgrade — **Rive CLI / RML (`rive` `0.15.0`)**
Adopt **only** if `#205` finds layered WebP animation lacks sufficient expressive deformation (e.g., complex skeletal lip/limb bending) **and** the owner approves:
- **`$9/seat/mo` annual (`$17/mo` monthly)** Rive Cadet plan (removes the free-tier runtime splash screen).
- **`~2–3 MB` per Android ABI** for `rive_native` (ship AAB or `--split-per-abi`; validate Android 16 KB page-size alignment).
- Still exporting the 6 static **Streak Widget** WebPs separately (ADR 0001).

---

## Primary Sources

- **Repo baseline**:
  - `pubspec.yaml`, `GLOSSARY.md`, `docs/adr/0001-android-widget-xml-remoteviews-and-webp-assets.md`
  - `lib/widgets/saaty_lottie.dart`, `lib/widgets/saaty_cutscene_overlay.dart`, `lib/screens/shop_screen.dart`, `lib/services/widget_service.dart`
- **Gemini / Nano Banana Image Generation** (official Gemini API docs, checked Oct–Dec 2026):
  - Image generation guide (`gemini-api-guides/image-generation.md` — Model selection & Character consistency: 360 view)
  - Release notes (`gemini-api-guides/changelog.md` — October 6, 2026 GA of `gemini-nano-banana-2.1`, deprecation of `gemini-3.1-flash-image`)
  - Pricing (`gemini-api-guides/pricing.md` — `gemini-nano-banana-2.1` Standard & Batch per-image costs)
  - Interactions OpenAPI v1 schema (`ImageResponseFormat`) & Discovery v1 schema (`ImageConfig`) — verified absence of native `background: transparent` parameter in Gemini Developer API
  - SynthID watermarking: https://deepmind.google/technologies/synthid/
- **Blender (`bpy`)**:
  - Blender Manual & Release Notes (`docs.blender.org`) — `BLENDER_EEVEE_NEXT` (4.2–4.5 LTS) vs `BLENDER_EEVEE` (5.0+), `--background` CLI flags, Cycles CPU fallback (`-- --cycles-device CPU`), `film_transparent` + `RGBA`, Windows headless EEVEE GPU-context requirement
  - Khronos glTF 2.0 / Blender glTF exporter (`Principled BSDF` PBR & `KHR_materials_unlit` constraints — no toon/`Shader to RGB`/procedural node export)
- **Rive & Duolingo**:
  - Duolingo Engineering Blog (`blog.duolingo.com`) — Rive vector rigging & State Machines for World Characters
  - Rive Docs & CLI (`rive.app/docs`, `rive.app/cli`) — Rive CLI (`irm https://releases.rive.app/cli/install.ps1 | iex`), RML (`.rml`), Luau scripting, bones, State Machines, local `rive build` without account
  - Rive Pricing (`rive.app/pricing`) — Free (`$0`, splash screen on runtime exports, 50 CLI pushes/mo) vs Cadet (`$9/seat/mo` annual / `$17/mo` monthly, no splash screen, 500 CLI pushes/mo)
  - `rive` on pub.dev (`rive` `0.15.0`, `rive_native` `0.2.0`, `flutter: >=3.32.0`, Android + Windows) & `rive-app/rive-flutter` GitHub issues (`librive_text.so` per-ABI size & Android 16 KB page alignment)
- **Lottie, SVG & WebP / Flutter**:
  - `lottie` `3.8.2` on pub.dev (pure Dart, `flutter: >=3.35.0`, Android + Windows); `lottie-docs` / `lottie-python` schema limitations
  - `flutter_svg` `2.6.0` & `vector_graphics` `1.3.0` on pub.dev (Android + Windows, Flutter 3.35+)
  - Google WebP documentation (`developers.google.com/speed/webp`) — lossless 26% smaller than PNG (+22% with alpha), lossy+alpha up to 3× smaller than PNG
  - Flutter `Image.asset` / `cacheWidth` / `cacheHeight` docs (`docs.flutter.dev`) — `MultiFrameCodec` limitation on animated WebP vs static layers/sprite sheets
