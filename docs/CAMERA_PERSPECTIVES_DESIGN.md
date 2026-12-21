# Kinetic Crucible — Three-View Camera & Narrative Design (Draft 2.5 — Adversarially Hardened)

> **Status:** RECORDED DESIGN SPEC (Documentation Only — Not Yet Wired to Gameplay Hooks)
> **Core Rule:** **Spatial Lens (Mouse Wheel)** and **Temporal Lens (`Shift` Bullet-Time)** are strictly orthogonal systems. Every camera view stays 100% playable with zero punitive flat stat debuffs; advantages are structural, perceptual, geometric, and **passive** (zero extra modifier key required). Hotkey bindings for instant view jumps are deferred for later iteration.

---

## 1. Existing Engine Anchor (Already Shipped)

Current continuous zoom presets live in [Main.gd](../scripts/Main.gd) (`GAMEPLAY_ZOOM_MIN = 1.12`, `GAMEPLAY_ZOOM_DEFAULT = 1.48`, `GAMEPLAY_ZOOM_PRECISION_CAP = 1.96`, `GAMEPLAY_ZOOM_OTS = 2.65`, `GAMEPLAY_ZOOM_FP = 3.20`), with `get_zoom_precision_factor()` ramping `0.0 → 1.0` across `1.48 → 1.96` and held at `1.0` across `1.96..3.20`.

- **Isometric (`1.12–1.96`):** Wide multi-room sightlines and `blueprint_tiles` architectural memory (faded out automatically in OTS/FP via `fp_view` shader parameter in [Diorama3DRenderer.gd](../scripts/Diorama3DRenderer.gd)).
- **3rd-Person OTS (`2.65`):** Full hero silhouette, obstacle/cliff-aware spring-arm, and `get_zoom_precision_factor() == 1.0` rim-catch (`+7.5 px`), landing forgiveness, and aim-assisted platform jumping ([RealTimeController.gd](../scripts/RealTimeController.gd)).
- **True First-Person (`3.20`):** Zero-parallax center crosshair raycast, vaulted overhead canopy, camera-yaw-rotated peripheral `threat_arc_dir`, and diegetic weapon/gauntlet rune charge (replacing player-centered floor rings).
- **Temporal Lens (`Hold Shift`):** Pure `0.2×` Crucible Focus slow-motion (`focus_active` / `focus_blend` in [RealTimeController.gd](../scripts/RealTimeController.gd), capped `< 2.90` in OTS so Focus never snaps into First-Person).

---

## 2. Narrative Canon — Three Gears of the Specialist's Mind

Earlier draft framing treated Isometric view itself as **Archmage Gideon's Chronos Tether** — which broke canon in the **Proving Grounds** (pre-insertion) and on **Depth 18 → The Ascent** (after shattering the Crown snaps the tether).

**Hardened Canon:** All three views sit on a single consistent cognitive spectrum trained inside the High Circle's **Calibration Cloister** (Proving Grounds), mapping 1-to-1 onto human spatial neuroscience:

| View & Zoom | Diegetic Name | Cognitive Mode | What Lives Here |
| :--- | :--- | :--- | :--- |
| **Isometric** (`1.12–1.96`) | **Floor-Sense** | **Allocentric** *(bird's-eye cognitive map)* | The operative's trained overhead mental schema of room topology and sightlines. **What Gideon's Tether adds:** strictly the **unexplored Abbey Blueprint ink (`blueprint_tiles`)** bled in from High Circle architectural surveys. |
| **3rd-Person OTS** (`2.65`) | **Fight-Space** | **Peripersonal** *(~2–4 m body envelope)* | Trained melee footing awareness around the operative's stance, boots, jump arc, weapon cleave width, and flank radius. |
| **True First-Person** (`3.20`) | **Iron-Sight** | **Foveal / Egocentric** *(direct sensory immediacy)* | Direct eye-level focus: blueprint ink dissolves completely, vaulted cathedral ceilings close overhead, and combat runs strictly through the operative's own eyes, hands, and ears. |

### Continuity Proof (Survives Every Story Beat)
- **Proving Grounds (*Calibration Cloister*):** Specialists rehearse shifting between *Floor-Sense*, *Fight-Space*, and *Iron-Sight* before the jump.
- **Chapter IV (*Mirror Catacombs*):** Prism-ward interference puts subtle sapphire refraction static strictly on Gideon's *unexplored blueprint ink* — never disabling or distorting the player's camera.
- **Depth 18 Crown Shatter (*Scorched Seal*) → *The Crucible Hoist Ascent*:** Snapping Gideon's tether shuts off his voice, control, and the blue scry ink over unexplored tiles—while **runaway Depth 18 Leyline feedback** keeps `Shift` (`0.2×`) bullet-time and floor-anchor Sparks active all the way up the collapsing shaft until burning out past the Depth 1 Iron Gate. All three camera views keep functioning through the specialist's own spatial memory of the floors already traversed.

---

## 3. The 3-View Role & Trade-Off Matrix

Each view owns a geometrically irreplaceable niche, passively active whenever settled in that view — **no `Shift` coupling, no flat damage/HP taxes**.

| View | Native Superpower *(Why Neither Other View Beats It Here)* | Natural Weak Spot |
| :--- | :--- | :--- |
| **Isometric** (`1.12–1.96`)<br>***Floor-Sense*** | **Horizontal Omniscience & Chain Engineering:**<br>• Full room topology, behind-wall patrols & vision cones, and exact 2D `OIL` / `WATER` / `ACID` / `BURNING` footprints simultaneously.<br>• Passive `blueprint_tiles` on unvisited rooms and room-wide trap/winch/pipe link lines when hovering interactive machines.<br>• Best for multi-prop domino/billiard vectoring and 360° crowd-control readability. | Strips away ceilings; flattens vertical Z-depth; awkward for aiming *up* at rafters/ropes; distant from close-up 1v1 wind-up body language. |
| **3rd-Person OTS** (`2.65`)<br>***Fight-Space*** | **Footwork, Acrobatics & Kinetic Melee Flow:**<br>• **Best view for moving planks, hoists & chasm lips** (`RAIL_SHUTTLE`, `FORGE_HOIST`, `SAW_TRACK`): pairs 3D depth perception with direct sight of your own boots, jump arc, landing preview, and full `get_zoom_precision_factor() == 1.0` rim-catch (`+7.5 px`).<br>• **Best view for multi-enemy melee:** clear weapon cleave width, **180° Cut-Plant Pivots**, fire-tile clearance, flank spacing, and cliff-lip knockback geometry right behind your heels. | Shoulder parallax offsets pinpoint ranged/throw shots; blind to patrols behind solid walls. |
| **True First-Person** (`3.20`)<br>***Iron-Sight*** | **Zero-Parallax Precision, Overhead Discovery & 1v1 Reflex Duels:**<br>• Dead-center crosshair for snapping frayed chandelier ropes, threading **Slag Coins (`Q`)** onto exact tiles/valves, firing through narrow archways, or 90° prism ricochets (with gentle passive reticle magnetism on interactive rigging/weakpoints).<br>• **Vertical sight:** built to **look up** into vaulted rafters to spot hanging counterweights, ceiling pipe joints, high ledges, and iron-grate peek-holes.<br>• **Optical-$\tau$ Duel Clarity:** radial looming straight into the fovea sharpens reading `115 ms` **Perfect Parries**, returning Marksman bolts dead-center, and timing Torvald's **Sweet-Spot Heavy** off the glowing gauntlet rune veins.<br>• **Tightened directional audio:** crisp left/right stereo proximity cues for footsteps, hissing gas, and creaking chains behind stone. | Narrow 72° forward cone (vulnerable to flanks); boots and drop-offs behind heels are out of frame.<br>*(Still preserves `z_prec = 1.0` rim-catch + future subtle edge-step affordance so FP platforming remains viable.)* |

---

## 4. Spatial Lens (Mouse Wheel) × Temporal Lens (`Shift` Bullet-Time)

Scrolling **forward leans inward** (*Floor-Sense → Fight-Space → Iron-Sight*); scrolling **back pulls outward** (*Iron-Sight → Fight-Space → Floor-Sense*). Holding **`Shift`** (`0.2×` slow-motion) amplifies all three views differently without tying any view's identity to the button:

- **Isometric + `Shift` (*Clockwork Conductor*):** Kick an oil cask across the room, hold `Shift` mid-flight, and read the full multi-tile floor chain before sparking it.
- **3rd-Person OTS + `Shift` (*Acrobatic Action*):** Time a Momentum Jump over floor fire onto a moving `RAIL_SHUTTLE`, or mid-air **Volley Spike** an enemy off a ledge while tracking your own footing.
- **First-Person + `Shift` (*Surgical Reflex Duel*):** Watch a Marksman bolt loom straight into the center of your vision to nail a `115 ms` **Perfect Parry**, or snap a swinging rafter rope the exact instant an Overseer pauses beneath it.

---

## 5. Adversarial Guardrails (Cracks Sealed from Draft 1)

1. **Attunement Settle (`~0.35 s`) — Kills Strobe-Flicking:**
   Passive view-specific perks (Iso's distant machine-link hover traces, FP's gentle rigging/weakpoint reticle magnetism and intimate binaural audio focus) ramp smoothly over `~350 ms`. Tapping back and forth for a single frame yields zero combat advantage.
2. **Wheel Detent Catch (`~120 ms` at OTS `2.65`) — Prevents Panicked Overshoot:**
   A brief scroll-detent catch when crossing into OTS (`2.65`) stops aggressive 2–3 notch panic flicks from blowing straight past OTS into FP (or back out to Iso), while deliberate follow-up scrolling stays smooth.
3. **Motor Continuity — Eliminates Reference-Frame Whiplash:**
   - **Dive-in (`Iso → OTS/FP`):** Align camera yaw smoothly to the hero's current aim/facing direction (never a stale yaw from an earlier room).
   - **Pull-out (`OTS/FP → Iso`):** Hold a brief `~250 ms` WASD world-vector latch if movement keys are held continuously across the transition (clearing immediately on new input) so coordinate-frame switches never steer the hero sideways off a ledge.
   - **Player Owns the Camera:** Never force-yank the player's camera perspective during combat or story beats.
4. **The Overhead Fairness Rule — Zero Cheap Ceiling Blindness:**
   - Any hazard that can **kill, ambush, or trap** the player **always** casts a clear ground-plane tell visible in Isometric (floor shadow, tensioned floor cable, glowing spill, or grate light).
   - Overhead ceiling space holds **optional clever opportunities** (hanging counterweights, pipe joints, secret rafter ledges, peek-holes, precision weakpoints) hinted at ground level by falling sparks, dust motes, or dripping oil.

---

## 6. Intuitive Environmental Pulls & Hero Resonance

### Self-Teaching Pulls (Zero Tutorial Walls)
1. **Pull to Isometric:** Opening balcony overlooking a walled-off lower kill-floor → natural urge to zoom out and survey patrols and fluid footprints.
2. **Pull to OTS:** Moving hoist / chasm crossing or multi-guard brawl near a cliff edge → existing Smart Zoom leans inward ([Diorama3DRenderer.gd](../scripts/Diorama3DRenderer.gd)), and seeing your boots, landing ring, and flanks makes OTS immediately feel natural.
3. **Pull to First-Person:** Light shaft with **sparks or oil trickling down from overhead rafters** above a patrolling guard, or a **1v1 duel** against an armored Overseer in a vaulted hall → scrolling one notch further locks the crosshair cleanly onto the rigging/visor and brings the gauntlet rune veins into center view.
4. **Stalker Territory Synergy (Lower Depths):** When unkillable **Tempered Stalkers** prowl infested strata, each lens shines naturally—**Iso** maps Quench Valves, Winch Gates, and Slag Coin lures across the deck; **OTS** handles frantic shuttle-jump chases while tracking heels and flanks; **FP** peers straight up into vaulted rafters for falling slag/soot while watching the Lantern flame gutter.
5. **Perceptual Transition Seam (`~120 ms`):** Crossing the Iso ↔ Action boundary pairs the blueprint-edge dissolve with a subtle acoustic perspective shift (wide vaulted room-tone ↔ physical body/armor/weapon presence ↔ intimate directional detail).

### Soft Hero Resonance (Zero Lockouts)
- **Torvald:** Anchors in **OTS** for crowd billiards, Cut-Plant Pivots, and cliff kicks; leans into **FP** for Sweet-Spot Heavy maul duels; pulls up to **Iso** to align multi-pillar domino collapses.
- **Wren *(Nyx)*:** Cycles **Iso** (patrol cones, oil/chandelier geometry) ↔ **FP** (narrow-angle ambush throws, overhead rafters, intimate stealth audio) and drops into **OTS** for chasm escapes.
- **Vesper:** Surveys whole-room fluid/gas/pipe footprints in **Iso**, then leans into **OTS/FP** to thread flasks under arches and jump clear of blasts.
- **Kiyomi *(Seraphina)*:** Maps multi-room 90° prism webs in **Iso**, then leans into **FP** to sight ricochets dead-center and parry incoming bolts.

---

## 7. Future Prototyping Backlog (Not Yet Implemented)

- [ ] **Wheel Detent Catch (`~120 ms` at `GAMEPLAY_ZOOM_OTS = 2.65`)** in [Main.gd](../scripts/Main.gd) scroll handler.
- [ ] **Transition Motor Continuity** (yaw align on `Iso → OTS/FP`, `~250 ms` held-WASD world-vector latch on `OTS/FP → Iso`) across [Main.gd](../scripts/Main.gd), [Diorama3DRenderer.gd](../scripts/Diorama3DRenderer.gd), and [RealTimeController.gd](../scripts/RealTimeController.gd).
- [ ] **Attunement Settle Ramp (`~0.35 s`)** driving view-specific passive bonuses (anti-strobe guardrail).
- [ ] **Passive Iso Machine-Link Hover Traces** (winch ↔ chandelier, pipe ↔ valve, without requiring `Shift`).
- [ ] **FP Gentle Rigging/Weakpoint Reticle Magnetism + Subtle Edge-Step Indicator** in [RealTimeController.gd](../scripts/RealTimeController.gd).
- [ ] **Ground-Level Tells for Overhead Clues** (falling dust/sparks/oil drips beneath rafter ropes and ceiling joints) + **subtle Mirror Catacombs blueprint static & Depth 18 tether-snap ink fade** in [Diorama3DRenderer.gd](../scripts/Diorama3DRenderer.gd).
- [ ] **Acoustic Perspective Shift (`~120 ms`)** across the Iso ↔ Action boundary in [AudioFX.gd](../scripts/AudioFX.gd).
- [ ] *(Deferred)* Dedicated hotkeys for direct view jumps once wheel-only feel is tuned.
