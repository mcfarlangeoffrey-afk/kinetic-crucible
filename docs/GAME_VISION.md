# Kinetic Crucible — Locked Game Vision & Physics Bible (v2.1 — Real-Time Hitman × Dark Messiah Sandbox)

> **Status:** LOCKED MASTER NORTH STAR (v2.1 — Real-Time Action-Physics + Hitman Clockwork Sandbox Rules)
> **One-Sentence Pitch:** *Dark Messiah of Might & Magic* meets *Hitman* meets *Noita* meets *Max Payne* — a raw, dark HD-2D **real-time** action-physics roguelike where every floor is a clockwork assassination diorama, **the enemies are living pieces of the puzzle**, **Hold `Shift` Crucible Focus** drops time to `0.2×` bullet-time to chain mid-air kicks, prisms & sparks, and your weapon isn't your sword — **it's the room.**

---

## 1. World Fantasy
**The Crucible** is a sunken, decaying alchemical foundry-citadel engineered by a fallen empire of kinetic and hydraulic artificers — now overrun by scavengers, zealots, and corrupted foundry constructs. Every prop belongs organically to the architecture: leaking oil conduits, pressurized aqueduct grates, tiered drainage basins, load-bearing crumbling pillars, weak cliff lips, wooden chasm bridges, hanging chandeliers, pressure-plate wall jets, and arcane lightning prisms.

---

## 2. Core Real-Time Controls & Action Pillars

### Pillar 1 — 60 FPS *Dark Messiah* Action Feel + Hold-`Shift` Crucible Focus
- **`WASD` / Arrows:** Crisp 60 FPS continuous movement with corner-slide doorway assist, elevation ramps, sheer cliff collision, Ice glide, and Water wading.
- **`Mouse Aim`:** 360° smooth character look-at + live aim reticle, world hover tooltips, and kick-trajectory preview.
- **`LMB` (Quick Cleave):** Fast directional melee arc — chips unarmored foes, backstab-crits `UNWARY` targets (`2×`), shatters `BRITTLE` enemies (`2×`), cracks Crumbling Pillars, ruptures wall grates, and **parries/deflects incoming projectiles** toward your cursor.
- **`RMB` (The *Dark Messiah* Kick):** Heavy frontal kick cone launching enemies, **Oil Casks**, **Boulders**, **Braziers**, and **Prisms** with true continuous 2D velocity (`vel: Vector2`) — smashing barrels into walls to spill conserved Oil, bowling foes into squads like billiard balls, bouncing 90° off Prisms, or booting Iron Shield-Wardens into chasms.
- **`Space` (Dash / Dodge-Roll):** Short high-speed burst with crisp invulnerability frames (i-frames) to leap out of blasts, dodge locked Marksman shots, and flank Shield-Wardens.
- **`1`–`8` (Instant Cursor-Cast Spells / Click Hotbar to Aim 360°):** Keyboard `1`–`8` fires immediately at your 360° cursor (with mid-flight barrel/boulder snap in Bullet-Time); clicking a hotbar slot arms a live 360° aim preview ray/ring.
- **`Q` / Middle-Click (*Hitman* Slag Coin Lure):** Tosses a metallic clink to your cursor; the nearest `UNWARY` patrol pops **`❓` (Investigating)** and walks calmly to inspect that exact tile (right under Chandeliers, onto Oil slicks, or beside Chasm lips).
- **`E` (Smart Context Interact):** Actionable prompt for Tipping Braziers, Rotating Prisms 90°, Rupturing Pipes, Snapping Winch Ropes, Claiming Shrines, and Descending Stairs.
- **`Hold Shift` (Crucible Focus — `0.2×` Bullet-Time + *Hitman* Instinct):** Slows world time to `20%` (regenerating Focus gauge refilled by kills & combos) while highlighting interactive props, Chandelier/Pressure-Plate links, enemy **patrol loops**, and enemy **vision cones** — letting you kick a barrel across the room, hold `Shift` mid-flight, spark it right over three enemies, and release!

### Pillar 2 — *Hitman* Clockwork Sandbox Rules (How Every Floor Plays!)
Every handcrafted diorama obeys **5 strict *Hitman*-inspired construction rules**:

1. **The 3-Beat Floor Rhythm (*Observe → Sabotage → Escalate*):**
   - **Beat 1 — Safe Opening Vantage (First 3–8 seconds):** Every floor opens on a safe balcony, alcove, or side threshold with clear sightlines over the room's moving clockwork and **zero instant spawn aggro**. Hold `Shift` to read the patrols, Overseer route, and linked physics machines before making a move.
   - **Beat 2 — Quiet Sabotage & Lure Setup:** Setup actions (*Coin Lure `Q`*, *Dim Lantern `L`*, *Rotating a Prism*, *Smoke cover*, *Silent Backstab*, *Quiet Water/Oil pooling*) do **not** alert the whole room — giving you clean breathing room to stage 2-step "engineered accidents."
   - **Beat 3 — Loud Payoff & Seamless Brawl:** Triggering an explosion, chandelier drop, pillar collapse, or loud melee clash wakes nearby survivors into chaotic *Dark Messiah* real-time action — **never a "spotted = fail" stealth penalty.**
2. **Directional Vision Cones & Acoustic Noise Tiers:**
   - `UNWARY` enemies detect strictly inside a **directional forward Vision Cone** (shrunk by Dim Lantern `L` and blocked by Walls, Closed Doors, and Smoke/Steam) — visible as subtle amber cones while holding `Shift`.
   - Standardized **Acoustic Radii**: `Silent (0t)` · `Footstep/Splash (2t)` · `Coin Lure Clink (5.5t → ? Investigate)` · `Melee/Kick/Door Crash (6t → !)` · `Explosion/Pillar/Chandelier/Wall Breach (11t → !)`.
3. **Floor VIP Anchor (*The Crucible Overseer*):**
   - Every diorama features **1–2 named Elite Overseers** (e.g., *Aqueduct Foreman*, *Foundry Captain*, *Arc Inquisitor*) whose patrol circuit deliberately threads through **at least 3 distinct environmental accident opportunities** (e.g., pauses under a Hanging Chandelier to stoke a Brazier, crosses a Destructible Wooden Bridge, walks past a leaking Oil Pipe).
   - **Exit Seal Rule:** Eliminating the floor's **Overseer(s)** immediately unseals the Exit Stairs — you can wipe the whole arena for extra Slag, *or* execute a surgical "engineered accident" assassination and slip straight to the exit.
4. **Organic World Signposting (*Hitman* "Mission Stories" Without Hand-Holding Arrows):**
   - Dioramas teach their wildest combos visually in-world: a frayed chandelier winch next to a Marksman's firing lane, a cracked bridge plank groaning under a Brute's patrol, a dripping oil pipe right beside an Overseer's brazier stop.
5. **Playful "Accident Challenges" & Mastery Unlocks:**
   - Every floor surfaces **2 room-specific Accident Challenges** (e.g., *"☠ Clean Accident: Eliminate the Overseer with zero weapon hits"*, *"🕯 Lights Out: Drop a Chandelier on 2 foes"*, *"🎯 Et Tu?: Bait a Marksman into killing an ally"*, *"🌉 Timber!: Drop an armored foe through a Wooden Bridge"*).
   - Completing challenges opens **Bonus Relic Vaults**, awards bonus **Crucible Slag**, and ticks off permanent **Mastery Stamps** that unlock the **6 Specialist Heroes**.

*(Explicit Guardrails — What We Do NOT Copy from Hitman: **No disguises, no body-hiding/dragging, no instant-fail stealth, and no sprawling 30-minute maps.** Every diorama stays tight, punchy, and replayable at **2.5–4 minutes**!)*

### Pillar 3 — Enemies *Are* Clockwork Physics Puzzle Pieces
Enemies run a real-time alert loop (**Patrolling `UNWARY` → Investigating `❓` → Hostile `❗`**) with crisp, fair windup telegraphs (`0.56s–0.96s`) so every threat is dodgeable, kick-interruptible, parryable, or hijackable:

| Enemy Archetype | Physical Trait / Armor / Role | How Players Weaponize It |
|---|---|---|
| **Powder-Bearer** *(Oil / Explosive Sapper)* | Carries a volatile keg (`volatile_keg`) and leaves oil puddles | Kick into its own squad or a wall as a **live bomb**, spark its trail mid-sprint, or detonate in Bullet-Time |
| **Iron Shield-Warden** *(Armored Front-Guard)* | High **Armor** + directional Tower Shield — blocks frontal strikes & kicks | Dash behind to flank, melt armor with **Acid**, shatter while **Brittle**, conduct **Lightning**, or drop a Chandelier |
| **Line-of-Fire Marksman** *(Crossbow / Ballista)* | Sweeps a laser sight, locks the lane (`0.72s`), then fires a real physical bolt | Dash aside for **friendly fire**, **LMB parry** the bolt back, or line it up to snap a **Chandelier**, **Oil Pipe**, or **Oil Cask** |
| **Foundry Brute** *(Heavy Juggernaut)* | Massive weight + Armor; telegraphs a straight-line bull charge | Dodge aside so it smashes a **Pillar**, skids across **Ice**, bowls through allies, or snaps a **Wooden Bridge** |
| **Arc Zealot** *(Elemental Caster)* | Channels visible Lightning / Pyre orbs (`0.96s` cast ring) | Kick to interrupt, **parry** the orb, or drop a **90° Prism in `Shift` Bullet-Time** to bounce its own chain lightning back |

### Pillar 4 — Hybrid Continuous Bodies + Mass-Conserving Cellular Elements
- **Continuous 60 FPS Entities & Rolling Props** interact seamlessly with our **strictly mass-conserving cellular grid** (`FluidPhysics.gd` ticking smoothly in real time on `sim_dt`):
- **Strictly 3 Floor Liquids:** `WATER` (blue), `OIL` (glossy dark amber), `ACID` (neon vitriol green — melts Armor & Wood Bridges/Doors).
- **Strictly 2 Air-Layer Clouds:** `SMOKE / STEAM` (`+2` Heat → `SCALDING_STEAM`) and `EXPLOSIVE_GAS` (drifts with Wind; sparks into thermobaric blast + **Vacuum Pull**).
- **Strictly 2 Floor Solid States:** `ICE` (near-zero friction + `BRITTLE` shatter) and `BURNING` (racing multi-tile firefronts with fair dash-clear grace).

### Pillar 5 — Handcrafted 2D Interconnected Diorama Floors + 5-Layer "Random Fun" Engine
- Compact, intentionally authored 2D multi-elevation arenas (**2–3 routes**, high balconies overlooking lower kill-floors, **3–5 overlapping kinetic machines**).
- **5 Dynamic Replayability Layers:** (1) Authored Physics Sockets (`FLUID_PIPE`, `VOLATILE`, `HEAVY`, `CONDUIT`), (2) Swapped Enemy Puzzle-Squads + horizontal/vertical floor mirroring, (3) Floor Mutators ("Crucible Conditions"), (4) Physics-Bending Relics, (5) Wildcard Encounters (roaming loot saboteurs, secret cracked vaults, physics shrines).

---

## 3. Ten Voiced Crucible Order Heroes — 4 Asymmetric Starters + 6 Unlockables
*(Voice clips preserved in `res://audio/voices/`, temporarily muted during gameplay iteration.)*
- **4 Asymmetric Starters:** **Torvald** (Seismic / Billiards / Domino Pillars), **Caspian** (Water / Ice Runways / Brittle Shatter), **Vespera** (Napalm Oil / Explosive Gas / Arson), **Lyra** (Lightning / Metal Conduction / Gale Vectors).
- **6 Unlockable Specialists (Unlocked via Accident Challenge Mastery Stamps):** **Orrin** (Acid), **Bram** (Magnetism & Stone Dams), **Nyx** (Smoke Stealth & Backstab Crits), **Kaelen** (Prisms & Optical Parries), **Mirella** (Light Snuffing & Kinetic Tethers), **Seraphina** (Chronos Bullet-Time & Echoes).

---

## 4. 45–60 Minute Run Arc & Per-Floor Crucible Sparks
- **3 Crucible Wings × (3 Branching Dioramas + 1 Bespoke Boss) = 12 Encounters (~45–60 min).**
- **Fresh Reset + 3 Crucible Sparks (Lives) per floor:** Dying spends 1 Spark and retries the current floor cleanly (making *Hitman*-style experimentation & retry-for-a-cleaner-accident genuinely fun!); unspent Sparks award Flawless Gold/Silver/Scrap clear tiers + optional greedy Crucible Pacts.

---

## 5. Locked 4-Phase Real-Time Roadmap
1. **Phase 1 (COMPLETE ✅) — Real-Time Core Engine, Feel & Redesigned HUD:** 60 FPS WASD + Mouse Aim, Dash i-frames, LMB Cleave/Parry, RMB *Dark Messiah* Kick + continuous velocity/billiard/wall-shatter/hill-roll physics, 360° Arc Conduit & Hotbar Aim Preview, `Q` Slag Coin Lure, `E` Context Interact, `Hold Shift` Crucible Focus (`0.2×` Bullet-Time + Instinct Links), Real-Time Fluid/Fire heartbeat, Real-Time Enemy Patrol/Investigate/Telegraph AI, Ground-Plane Y-Sort, Restored World Hover Tooltips & Forged-Bronze HUD + Pause Menu.
2. **Phase 2 (NEXT) — Handcrafted *Hitman*-Style 2D Diorama Engine + Tier-2 Set-Pieces + Random Fun Layer:** Data-driven 2D multi-elevation arenas with Safe Opening Vantages, **Directional Vision Cones & Acoustic Tiers**, **Floor Overseer VIP Targets** (exit-seal + 3+ accident routes), **Destructible Wooden Bridges**, **Hanging Chandeliers / Winches**, **Directional Toppling Domino Pillars**, **Accident Challenges**, Authored Physics Sockets & Crucible Conditions.
3. **Phase 3 — 4 Asymmetric Starters (+ 6 Mastery-Unlockable Specialists), Per-Floor 3 Crucible Sparks & Physics Relics.**
4. **Phase 4 — 3 Crucible Wings, Multi-Phase Real-Time Bosses, Late-Game Toy Mechanics & Crucible Cam Instant Replay.**
