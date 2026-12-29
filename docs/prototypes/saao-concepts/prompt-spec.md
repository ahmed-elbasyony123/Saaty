# Saa'o (`ساعو`) Concept Exploration — Versioned Prompt Spec (v1)

> **Purpose:** Concept-exploration prompt template and 4 structurally distinct character briefs for Wayfinder HITL Prototype Ticket [`Prototype 3–4 non-childish Duolingo-grade Saa'o character concepts across key moods and widget sizes`](https://github.com/ahmed-elbasyony123/Saaty/issues/206), honoring [`docs/adr/0002-saao-modular-vector-living-rig-and-widget-webp-pipeline.md`](../../adr/0002-saao-modular-vector-living-rig-and-widget-webp-pipeline.md).
>
> **Pipeline role:** Gemini Nano Banana 2.1 sheets are used strictly for **concept exploration and art direction**. The approved winning identity will be authored as clean lineless modular SVGs compiled to `.vec` (`flutter_svg` + `vector_graphics`) for Flutter (Android + Windows) and exported from that same vector source as `384×384` full-bleed transparent WebPs for the Android **Streak Widget**.

## 10 Mandatory Style-Bible Rules (ADR 0002)

1. **3-primitive geometry only**: rounded rectangles, circles, and soft triangles/curves; zero sharp jagged corners.
2. **Strictly lineless**: zero black outlines, zero colored outlines, zero ink strokes; separate planes purely via solid color blocking.
3. **1-step shading ("Inflated 2.5D Vector")**: max 1 curated darker shade step per base color + optional tiny crisp white curved specular pill; zero muddy semi-transparent black shadows, zero painterly grain, zero glossy 3D Pixar/plastic glare.
4. **Mature/sleek guardrails**: restrained eye-to-head ratio (adult-grade product companion — no toddler/kawaii/chibi proportions), 3–4 curated color cap per state, clean negative space (no blush circles, freckles, or clutter).
5. **Locked eye geometry**: phantom third-oval horizontal spacing, subtle far-eye 3/4 scale, strict top-left circular white pupil twinkle.
6. **`48×48px` monochrome silhouette readability**: every body pose must read unmistakably as a solid black shape.
7. **Zero baked ground shadows or ambient halos** in character assets.
8. **Normalized unit coordinate box (`200×200`)** with documented pivot anchors for head, eyes, mouth, and `Head Transform`-bound Shop accessory slots.
9. **Full-bleed tight framing** for the 6 `384×384` Android **Streak Widget** WebP exports.
10. **Strict AI negative constraints**: no text, no letters, no labels, no numbers, no watermarks, no grid lines/borders, no outlines, no line art, no painterly texture/grain, no glossy 3D plastic render, no baked drop shadows, no ambient halos.

## Shared Nano Banana 2.1 Prompt Template

```text
Mature, editorial, Duolingo-grade "Inflated 2.5D Vector" character turnaround sheet in a clean 2x2 grid on a solid flat neutral light-cool-grey studio backdrop (#E8ECEF).
Show the EXACT SAME character design in 4 moods, identically proportioned across all 4 quadrants:
- Top-left: Safe / Confident (upright poised stance, calm warm confidence)
- Top-right: At Risk / Alert (urgent forward lean, furrowed angled brow planes, taut focused eyes)
- Bottom-left: Resting / Sleeping (compact tucked calm posture, peacefully closed curved downward eyelid crescents)
- Bottom-right: Broken / Tired (slumped low posture, tired heavy horizontal half-lids)

Style rules:
- Built strictly from 3 clean geometric primitives: rounded rectangles, circles, and soft curved triangles. Zero sharp jagged corners.
- STRICTLY LINELESS: zero black outlines, zero colored outlines, zero ink strokes anywhere. Separate shapes purely through crisp flat solid color blocking.
- At most ONE curated darker shade step per base color plus an optional tiny crisp white curved specular pill highlight.
- Mature, sleek, modern-iconic eye-to-head ratio designed for a focused adult productivity app companion. Clean oval/capsule eyes with phantom third-oval spacing and one crisp top-left circular white twinkle. NO rosy blush circles, NO chibi/toddler/kawaii proportions, NO cartoonish alarm-clock clip art, NO clutter.

Strict negative constraints: NO text, NO letters, NO labels, NO numbers, NO watermarks, NO grid lines, NO borders, NO panel boxes, NO black or colored outlines, NO painterly grain or paper texture, NO glossy 3D Pixar/plastic render, NO baked ground drop shadows, NO ambient glow halos.
```

## The 4 Structurally Distinct Character Concepts

### Concept A — Chrono-Owl (`ساعو الصقر الهادئ`)
- **Archetype**: Editorial geometric nocturnal bird of focus.
- **Silhouette**: Sleek upright tapered shield-like teardrop falcon/owl silhouette, subtle sculpted V-shaped ear-tufts nodding to clock hands, sleek folded-wing cape along the sides, minimal flat-bottomed perched feet.
- **Palette (4 colors)**: Deep Sage-Jade/Pine Teal (`#1B8A7E` base, `#136B63` shade), Warm Alabaster/Ivory heart-shield facial disc (`#F7F3E9`), Deep Ink Slate (`#152232`) eyes & minimal diamond beak, Warm Brass (`#E8A838`) brow-crest accent.
- **Output file**: `concept-a-chrono-owl.png`

### Concept B — Tactile Chrono-Bot (`ساعو النبض`)
- **Archetype**: Minimalist industrial horology companion (Braun / Teenage Engineering-inspired).
- **Silhouette**: Sleek rounded-squircle matte ceramic monolith with a recessed rounded-capsule obsidian glass face screen, a single signature tactile brushed-terracotta watch-crown dial on the upper-right temple, minimal rounded stub feet.
- **Palette (4 colors)**: Warm Matte Ceramic Stone (`#EDEAE2` base, `#D5CFC3` shade), Deep Obsidian Glass visor (`#141D2E`), luminous Brand Teal (`#2DD4BF`) expressive visor eyes (shifting to warm coral-amber in At Risk, soft indigo-blue in Resting, muted cool-grey in Broken), Brushed Terracotta-Amber (`#E07A38`) watch-crown dial.
- **Output file**: `concept-b-chrono-bot.png`

### Concept C — Desert Fox (`ساعو الثعلب`)
- **Archetype**: Sculpted editorial fennec/lynx companion.
- **Silhouette**: Poised sitting geometric desert fox with tall softly-rounded triangular ears, clean geometric wedge head with a crisp ivory hourglass facial blaze flowing down to the chest, sleek folded geometric tail curled neatly beside the body within a compact 1:1 silhouette.
- **Palette (4 colors)**: Warm Desert Sand-Gold (`#E4BD7E` base, `#C69B59` shade), Crisp Porcelain Ivory hourglass face & chest blaze (`#FAF6EE`), Deep Obsidian-Slate (`#1B2838`) inner ears, nose-diamond, paws & tail tip, refined Teal (`#14B8A6`) eye iris sparkle.
- **Output file**: `concept-c-desert-fox.png`

### Concept D — Hourglass Totem (`ساعو السَّاعة`)
- **Archetype**: Abstract brand-native time-keeper sculpture.
- **Silhouette**: Architectural pinched-capsule / sculpted modern hourglass monolith (unified figure-8 form with a smooth rounded porcelain face dome tapering into a balanced deep-petrol base), two small floating geometric side capsule-fins, luminous warm-gold sand waist core ring (never a cartoonish alarm clock).
- **Palette (4 colors)**: Deep Midnight Petrol (`#1C3B4E` base, `#132938` shade), Porcelain Ivory upper face dome (`#FBF9F4`, `#EAE4D7` shade), Warm Amber-Gold hourglass waist core (`#F4A226`), Obsidian Ink (`#13202E`) eyes & crisp brow planes.
- **Output file**: `concept-d-hourglass-totem.png`
