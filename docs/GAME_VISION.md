# Kinetic Crucible — Locked Game Vision & Physics Bible (v3.1 — Great Crucible, Living Siege & Three-View Sandbox)

> **Status:** LOCKED MASTER NORTH STAR (v3.1 — Aligned with Draft 6.1 Lore Bible, 6-Stage Living Siege, Three-View Camera Spec & Shipped Combat Footsies)
> **Internal Doc Note:** This file uses shorthand design references for internal clarity. For **zero-competitor-IP** public marketing/storefront copy and canon plot, always pull from [LORE_BIBLE.md](LORE_BIBLE.md).
> **One-Sentence Pitch:** A dark, real-time 3D Forward+ action-physics sandbox set inside a living subterranean mega-foundry—where upper decks play like clockwork assassination dioramas, lower decks escalate into cat-and-mouse survival against **steel-proof, reproducing obsidian stalkers**, **`Hold Shift`** drops time to `0.2×` bullet-time, and your weapon isn't your sword — **it's the room.**

---

## 1. World Fantasy
**The Great Crucible** is an eighteen-stratum subterranean mega-foundry built centuries ago by the kingdom's Founders over active volcanic veins for two purposes at once: an imperial subterranean siege-foundry *and* a million-ton containment lid sealing an abyssal rift at Depth 18. Seized by rebel commander **Lord-Marshal Severin** after his failed coup, its upper kilns are worked by pressed forge-hands and shackled smiths under arrogant Overseers (starting with **Overseer Kael**)—while deep below, Severin's broken seal unleashed **The Crucible Brood**, whose magma-tempered **Tempered Stalkers** shrug off forged steel and can only be stopped permanently by burying the mountain core over the rift.

Every prop belongs organically to the industrial-gothic architecture: blast furnaces, pressurized aqueduct quench valves, leaking oil conduits, swinging 2-ton crane hooks, runaway ore carts, hollow warplate stacks, Saboteur Workbenches, tiered drainage basins, crumbling load-bearing pillars, collapsible bridges, hanging chandeliers, and 90° sapphire ignition prisms. Full canon timeline & endings: [LORE_BIBLE.md](LORE_BIBLE.md).

---

## 2. Core Real-Time Controls & Action Pillars

### Pillar 1 — 60 FPS Skill-Based Combat, Footsies & Hold-`Shift` Crucible Focus
*(Exact frame numbers & scaling live in [COMBAT_STRIKES_REFERENCE.md](COMBAT_STRIKES_REFERENCE.md) and [COMBAT_BALANCE_SPEC.md](COMBAT_BALANCE_SPEC.md).)*
- **`WASD` / Arrows (Cosine Directional Envelope):** Crisp 60 FPS continuous movement with uniform hero speeds (`200 px/s` base, **`220 px/s` Gear-3 forward sprint**, `182 px/s` strafe, `156 px/s` backpedal floor), corner-slide doorway assist, elevation ramps, sheer cliff collision, Ice glide, and **180° Cut-Plant Pivot** windows.
- **`Mouse Aim` & `Mouse Wheel` (Spatial Lens):** 360° aim reticle, live hover tooltips, and continuous scroll zoom between **Isometric (`1.12–1.96`) ↔ 3rd-Person OTS (`2.65`) ↔ True First-Person (`3.20`)** (*hotkeys deferred; see Pillar 6*).
- **`LMB` (Light Cleave / Hold Heavy / Sweet-Spot Heavy):** Tap for fast Light Cleave (`0.42 s` CD, deflects bolts); hold (`0.16–0.41 s` or `> 0.62 s`) for guard-cracking Standard Heavy; release inside **`0.42–0.62 s`** for guaranteed Skill-Crit **Sweet-Spot Heavy** (`1.55×`, `22` Poise dmg)—all supercharged automatically by **Physical Inertia (`>= 30%`)**.
- **`RMB` (Timed Parry-Clash / Hold Iron Guard):** Tap (`115 ms` window, escalating chain) for zero-damage **Perfect Parry** (`+55` Inertia burst, `18` Poise stagger, `1.55×` projectile return, `100%` Riposte Crit); hold for braced frontal Guard against Amber attacks (broken by Red Unblockables).
- **`E` (Smart Context Interact & Universal Titan Kick):** Uniformly handles Stairs, Shrines, Prisms, Quench Valves, Oil Pipes, Crane Winches, Doors, and Braziers **and** executes the Universal Kick (`0.38 s` CD) to launch enemies, Oil Casks, Boulders, and Ore Carts with continuous velocity (`COUNTER!`, `PUNISH!`, `VOLLEY SPIKE!`, `MOMENTUM KICK!`).
- **`Space` (Universal Momentum Jump):** Zero-i-frame physical jump (`0.35 s` grounded CD) carrying live horizontal velocity to clear floor fire, puddles, traps, and 1-tile chasms or board moving `RAIL_SHUTTLE` / `FORGE_HOIST` platforms (sheer 2-tier cliffs remain blocked).
- **`Q` / Middle-Click (Slag Coin Lure):** Tosses a metallic clink to your cursor; nearby patrols pop **`❓` (Investigating)** and walk straight to that exact tile (under chandeliers, onto oil slicks, or toward a waiting Stalker!).
- **`L` (Dim Lantern / Quiet Prowl Gait):** Shrinks light radius/vision-cone detection **and** shifts seamlessly into hushed footsteps on Stalker-infested strata—letting even Torvald move quietly without adding an extra crouch keybind (jumping or attacking breaks out instantly).
- **`Hold Shift` (Crucible Focus — `0.2×` Temporal Lens):** Pure slow-motion bullet-time (`focus_active` / `focus_blend`), strictly orthogonal to camera view selection—kick a barrel across the room, hold `Shift` mid-flight, spark it mid-air, or nail a `115 ms` bolt parry dead-center in First-Person.
- **`1`–`3` (Specialist Actives & Branching Morphs):** Cooldown-driven kinetic actives that consume Physical Inertia (`>= 30%`) for supercharged bursts (e.g., Torvald's *Seismic Stomp*, *Iron Chain-Yank*, *Bull-Charge Ram*, *Siege Warcry*).

### Pillar 2 — Clockwork Sabotage → Lower-Deck Survival Escalation
Every handcrafted diorama obeys **5 strict construction rules** while shifting tone organically from Ch. I to Ch. VI:

1. **The 3-Beat Floor Rhythm (*Observe → Sabotage → Escalate*):**
   - **Beat 1 — Safe Opening Vantage (First 3–8 seconds):** Every floor opens on a safe balcony, alcove, or side threshold with clear sightlines and **zero instant spawn aggro**. Pull out to **Isometric (*Floor-Sense*)** to passively read patrols, Overseer routes, unexplored Abbey Blueprint ink, and machine links—no need to burn `Shift` Focus just to scout.
   - **Beat 2 — Quiet Sabotage & Lure Setup:** Setup actions (*Coin Lure `Q`*, *Dim Lantern `L` Quiet Gait*, *Rotating a Prism*, *Quench Pooling*, *Silent Backstab*) do **not** alert the whole room—letting you engineer multi-step accidents.
   - **Beat 3 — Loud Payoff & Escalating Consequences:** On **upper decks (Ch. I–II)**, triggering blasts or collapses sparks joyful real-time brawls against complacent guards. On **lower decks (Ch. IV–VI)**, loud noise **also draws unkillable Tempered Stalkers out of the vaulted rafters**—forcing even **Torvald** to dim his lantern, misdirect with sound, quench/trap the hunter, and sprint for the shaft.
2. **Directional Vision Cones & Acoustic Noise Tiers:**
   - `UNWARY` enemies detect strictly inside a **directional forward Vision Cone** (shrunk by Dim Lantern `L` and blocked by Walls, Closed Doors, and Smoke/Steam).
   - Standardized **Acoustic Radii**: `Silent (0t)` · `Footstep/Splash (2t)` · `Coin Lure Clink (5.5t → ? Investigate)` · `Melee/Kick/Door Crash (6t → !)` · `Explosion/Pillar/Chandelier/Wall Breach (11t → !)` *(also draws Stalkers on infested decks!)*.
3. **Floor VIP Anchor (*The Crucible Overseer*):**
   - Every diorama features **1–2 named Elite Overseers** (e.g., *Overseer Kael*, *Foundry Captain*, *Arc Inquisitor*) whose patrol threads through **3+ distinct environmental accident opportunities**.
   - **Quarantine Bulkhead Seal Rule:** Eliminating the Overseer drops their gilded **Bulkhead Signet** key (distinct from Severin's Depth 18 Control Crown) and unseals the Bulkhead Lift down—carrying the tragic irony that every seal you crack opens a quarantine layer behind you while the third royal assault pushes closer to breaking the outer bridge above.
4. **Organic World Signposting (Zero Hand-Holding Arrows):**
   - Frayed crane winches next to Marksman lanes, cracked bridges under Brutes, dripping oil joints beside brazier stops, downward-welded blast doors, and falling ash/slag hints from vaulted rafters (see Overhead Fairness Rule in Pillar 6).
5. **Playful "Accident Challenges" & Mastery Unlocks:**
   - Every floor surfaces **2 room-specific Accident Challenges** (e.g., *"☠ Clean Accident"*, *"🕯 Lights Out"*, *"🎯 Et Tu?"*, *"🌉 Timber!"*, *"❄️ Quenched: Repel a Tempered Stalker with Thermal Shock"*, *"🔔 Dinner Bell: Lure a Stalker onto an Overseer's patrol"*), opening Bonus Relic Vaults, extra **Crucible Slag**, and permanent **Mastery Stamps**.

*(Explicit Guardrails: **No disguises, no body-hiding/dragging, no instant-fail stealth, and no slow locker-waiting.** Every infested room guarantees **`2+` active repel/escape outlets**—Quench Valves, Winch Gates, Crane Hooks, breakable bridges, or flank archways—keeping every diorama tight and replayable at **2.5–4 minutes**!)*

### Pillar 3 — Enemies, Constructs & *The Crucible Brood*
Enemies run a real-time alert loop (**Patrolling `UNWARY` → Investigating `❓` → Hostile `❗`**) with crisp, fair windup telegraphs (`0.56s–0.96s`):

| Enemy Archetype | Physical Trait / Armor / Role | How Players Weaponize It |
|---|---|---|
| **Powder-Bearer** *(Oil / Explosive Sapper)* | Carries a volatile keg (`volatile_keg`) and leaves oil puddles | Kick into its own squad or a wall as a **live bomb**, spark its trail mid-sprint, or detonate in Bullet-Time |
| **Iron Shield-Warden** *(Armored Front-Guard)* | High **Armor** + directional Tower Shield — blocks frontal light strikes & kicks | Crack guard with Heavy Strike, flank/backstab, melt armor with **Acid**, shatter while **Brittle**, conduct **Lightning**, or drop a Chandelier |
| **Line-of-Fire Marksman** *(Crossbow / Ballista)* | Sweeps a laser sight, locks the lane (`0.72s`), then fires a real physical bolt | Jump/sidestep for **friendly fire**, **LMB/RMB parry** the bolt back, or line it up to snap a **Chandelier**, **Oil Pipe**, or **Oil Cask** |
| **Foundry Brute** *(Heavy Juggernaut)* | Massive weight + Armor; telegraphs a straight-line bull charge | Dodge aside so it smashes a **Pillar**, skids across **Ice**, bowls through allies, or snaps a **Wooden Bridge** |
| **Arc Zealot** *(Elemental Caster)* | Channels visible Lightning / Pyre orbs (`0.96s` cast ring) | Kick to interrupt, **parry** the orb, or drop a **90° Prism in `Shift` Bullet-Time** to bounce chain lightning back |

#### The Deep Escalation (Ch. III–VI — *The Crucible Brood* & Rogue Constructs)
| Threat | Metallurgy / Behavior | Counterplay Rules |
|---|---|---|
| **Rogue Warplate Construct** | Hollow furnace armor stuck in autonomous purge protocol on overrun Ch. V decks | Conducts electricity, vulnerable to heavy blunt impact, acid & steam shocks; ignores fear/lures |
| **Vitrified Clutches & Slag-Cocoons** | Pulsing slag-crusted egg-sacs incubating beneath warm beds & catwalks | **Fragile & Destructible!** Smash, burn with oil/fire, or melt with Vitriol Acid *before* they rupture |
| **Untempered Hatchlings** | Pale, soft-shelled skitterers racing toward molten slag beds to temper their hide | **Killable by normal weapons, kicks & fire**—but emit piercing **shrieks** that summon Mature Stalkers |
| **The Tempered *(Mature Stalker)*** | Eyeless, soot-black apex predator whose obsidian-iron shell glows with coal-amber seams | **Strictly UNKILLABLE by hand weapons!** Sparks harmlessly off forged steel (*Perfect Parry / Sweet-Spot Heavy* only deflects a lunge to escape). **Walks straight through dry fire!** Visibly crack outer crust & banish **`45–60 s`** via **Thermal Shock** (cold water, ice, quenched Casting-Bed steam), **Vitriol Acid**, **Heavy Industrial Mass** (cranes, chandeliers, ore carts, explosions), or **chasm drops** (*climbs back up `~50 s` later*). Bait into Severin's guards with loud sound! |

### Pillar 4 — Hybrid Continuous Bodies + Mass-Conserving Cellular Elements
- **Continuous 60 FPS Entities & Rolling Props** interact seamlessly with our **strictly mass-conserving cellular grid** (`FluidPhysics.gd` ticking smoothly in real time on `sim_dt`):
- **Strictly 3 Floor Liquids:** `WATER` (blue), `OIL` (glossy dark amber), `ACID` (neon vitriol green — melts Armor & Wood Bridges/Doors).
- **Strictly 2 Air-Layer Clouds:** `SMOKE / STEAM` (`+2` Heat → `SCALDING_STEAM`) and `EXPLOSIVE_GAS` (drifts with Wind; sparks into thermobaric blast + **Vacuum Pull**).
- **Strictly 2 Floor Solid States:** `ICE` (near-zero friction + `BRITTLE` shatter) and `BURNING` (racing multi-tile firefronts with fair dash-clear grace).

### Pillar 5 — Handcrafted 3D Forward+ Interconnected Diorama Floors + 5-Layer "Random Fun" Engine
- Compact, intentionally authored 3D Forward+ multi-elevation arenas (**2–3 routes**, high balconies overlooking lower kill-floors, **3–5 overlapping kinetic machines**).
- **5 Dynamic Replayability Layers:** (1) Authored Physics Sockets (`FLUID_PIPE`, `VOLATILE`, `HEAVY`, `CONDUIT`), (2) Swapped Enemy Puzzle-Squads + horizontal/vertical floor mirroring, (3) Floor Mutators ("Crucible Conditions"), (4) Physics-Bending Relics, (5) Wildcard Encounters (roaming loot saboteurs, secret cracked vaults, physics shrines).

### Pillar 6 — Three-View Spatial Lens (Mouse Wheel) × `Shift` Temporal Lens
- **Orthogonal Systems:** The **Mouse Wheel** shifts *where* your mind sits (**Floor-Sense** Isometric `1.12–1.96` ↔ **Fight-Space** 3rd-Person OTS `2.65` ↔ **Iron-Sight** First-Person `3.20`; hotkeys deferred), completely decoupled from **`Hold Shift`** (`0.2×` Crucible Focus bullet-time). Every view remains 100% playable with passive, geometric advantages and zero punitive flat stat debuffs.
  - **Isometric (*Floor-Sense*):** Horizontal omniscience — room topology, behind-wall patrols/vision cones, 2D fluid/fire footprints, unexplored Abbey Blueprint ink, and passive machine-link hover traces.
  - **3rd-Person OTS (*Fight-Space*):** Footwork, acrobatics & crowd melee — best view for moving planks/hoists and chasm jumps (boots, jump arc, landing ring, and full `z_prec = 1.0` rim-catch in frame), plus 180° Cut-Plant Pivots and cliff-lip kicks.
  - **First-Person (*Iron-Sight*):** Zero-parallax precision crosshair (rigging ropes, Slag Coins, narrow archways, prism ricochets), looking *up* into vaulted rafters for optional opportunities, optical-τ looming for `115 ms` Perfect Parries & Sweet-Spot Heavy reads, and tightened stereo proximity audio.
- **Guardrails:** `~0.35 s` attunement settle (anti-strobe), `~120 ms` wheel detent catch at OTS `2.65`, yaw-align + `~250 ms` held-WASD world-vector latch on view switches (zero whiplash), and the **Overhead Fairness Rule** (all threats show ground-plane tells in Iso; ceiling space holds optional clever clues hinted by falling sparks/drips). Full spec & future prototyping backlog: [CAMERA_PERSPECTIVES_DESIGN.md](CAMERA_PERSPECTIVES_DESIGN.md).

---

## 3. The Four Canon Specialists *(+ Future Expansion)*
*(Voice clips preserved in `res://audio/voices/`, temporarily muted during gameplay iteration.)*
- **Torvald** (*Siege Juggernaut* · `Earthbreaker Maul` · `Foundry Furnace Lamp`): Follows his captured brother's Saboteur Workbenches down through the kilns—evolving from unstoppable upper-deck tank to hunted survivor pulling his brother out to bury the pit.
- **Wren** *(code alias `Nyx` · Veil-Wraith · `Twin Rime Dirks` · `Shuttered Eclipse Lamp`)*: Pulled off the gallows for a "simple Crown heist"—uncovers the Council's trap and plays the descent for her own survival and leverage.
- **Vesper** (*Crucible Alchemist* · `Brass Pressurized Bellows` · `Pilot-Flame Censer`)*: Plumbed the Great Crucible's oil lines and quenching sluices before Severin's coup—knows every cold-water valve needed to Thermal-Shock the brood and drown the nest.
- **Kiyomi** *(code alias `Seraphina` · Chronos Architect · `Chronos Spire Staff` · `Prism Chronometer Lamp`)*: Read the suppressed Cistern scout report and broke rank with Archmage Gideon to step through the rift herself before the High Circle can breed what Severin woke.

*(Expansion hooks preserved in canon: future unlockable specialists earned via Mastery Stamps, and a **4-Operative Squad Breach** co-op mode unlocked by widening the Depth 1 rift via deep Leyline Shrines.)*

---

## 4. Six-Strata Descent, Crucible Sparks & *The Crucible Hoist Ascent*
- **6 Interconnected Wings of *The Great Crucible* (Depths 1–18):**
  1. **Ch. I (Depths 1–3) · Outer Charging Kilns** — *Overseer Kael* *(flagship Foundry look from frame one; live Outer Siege Viaduct clash across the northern chasm, complacent patrols, shackled smiths, Bram's Saboteur's Workbench, Colossus vista)*
  2. **Ch. II (Depths 4–6) · Quenching Cisterns** — *Captain Garrick* *(flooded cooling reservoirs, vitriol runoff, snapped royal vanguard blades, overhead siege ash/ramming thuds; Thermal-Shock onboarding)*
  3. **Ch. III (Depths 7–9) · Pitch-Oil Fuel Vaults** — *Deacon Maren* *(overhead trebuchet tremors starving lower pens of fuel & guards; breached breeding pens, Vitrified Clutches, killable Untempered Hatchlings, shaft silhouettes)*
  4. **Ch. IV (Depths 10–12) · Optical Ignition Halls** *(Mirror Catacombs)* — *High-Cantor Orlov* *(90° sapphire prisms; **first active unkillable Mature Stalker patrols**; **Siege Inversion**—royal vanguard takes the bridgehead just as Gideon & you realize containment failed)*
  5. **Ch. V (Depths 13–15) · Quarantine Deep Smelters** — *Iron-Smith Hagan* *(outer gate falls overhead; downward-welded bulkheads, panicking guards, rogue Warplate constructs; **rescue Torvald's brother Bram & surviving smiths** holding the Main Crucible Ore-Hoist)*
  6. **Ch. VI (Depths 16–18) · The Casting Pit & Colossus Nest** — **Phase 1:** *Lord-Marshal Severin* (steel & footsies duel) → **Phase 2:** *Colossus-Nested Brood-Matriarch* (pure room-weaponry climax) → **Choice:** **Bury the Mountain (*Scorched Seal*)** vs. **The Council's Gambit (*Take or Steal the Crown*)** → **Bridge Evacuation Finale**
- **The Crucible Hoist Ascent *(5-Minute Vertical Finale, Zero Backtracking)*:** Freed smiths power the Main Crucible Ore-Hoist upward ahead of the bottom-up **Founders' Burial Protocol** collapse (with 1–2 frantic emergency deck jams and climbing Stalkers) to slam the Depth 1 Iron Gate shut. If the Crown is shattered, **runaway Depth 18 Leyline feedback** keeps `Shift` (`0.2×`) bullet-time and floor Sparks running until clearing Depth 1.
- **Per-Floor `3 Crucible Sparks`:** Dying snaps time back to that floor's Entry Gatehouse for clean replay experimentation; unspent Sparks award Flawless Gold/Silver/Scrap Mastery tiers.

---

## 5. 4-Phase Real-Time Roadmap
1. **Phase 1 (COMPLETE ✅) — Real-Time 3D Forward+ Core Engine, Combat Footsies & HUD:** 60 FPS WASD cosine speed envelope, `LMB` Light/Heavy/Sweet-Spot Heavy + Physical Inertia, `RMB` Guard/`115 ms` Timed Parry-Clash, `E` Context Interact & Universal Titan Kick, `Space` Momentum Jump, `Q` Slag Coin Lure, `Hold Shift` `0.2×` Crucible Focus, Cellular Fluid/Fire/Steam Physics, Seamless Mouse-Wheel 3-View Camera (`Iso` / `OTS` / `FP`), Forged-Bronze HUD & Neuroscience Audio/Visual Pipeline.
2. **Phase 2 (IN PROGRESS / FLAGSHIP COMPLETE) — Living Foundry Flagship (*Ch. I Outer Charging Kilns*):** Blast Furnaces, Quench Valves, Swinging Crane Hooks, Collapsible Bridge Spans, Controlled Ladle Pours, Runaway Ore Carts, Shackled Forge-Hands & Stockades, Saboteur's Workbench, Overseer Kael, Abyssal Colossus Vista, and 1P/3P Asset Upgrades.
3. **Phase 3 (NEXT) — Three-View Feel Hooks, Quiet Gait & Ch. I–III Wings:** Implement [CAMERA_PERSPECTIVES_DESIGN.md](CAMERA_PERSPECTIVES_DESIGN.md) backlog (OTS wheel detent catch, yaw/WASD transition continuity, `~0.35 s` attunement settle, passive Iso machine-link traces, FP rigging magnetism & overhead spark/drip cues), **Dim Lantern (`[L]`) Quiet Prowl Gait**, full kits for all 4 Specialists, and **Outer Charging Kilns → Quenching Cisterns → Pitch-Oil Fuel Vaults**.
4. **Phase 4 (DEEP CRUCIBLE & FINALE) — The Crucible Brood, Ch. IV–VI & *Hoist Ascent*:** Vitrified Clutches, Untempered Hatchlings, unkillable **Tempered Stalkers** (Thermal-Shock crust shatter, `45–60 s` magma re-temper & chasm re-climb), Rogue Warplate Constructs, **Optical Ignition Halls → Quarantine Deep Smelters → The Casting Pit & Colossus Nest**, Depth 18 Two-Phase Climax, **5-Minute *Crucible Hoist Ascent*** & Mastery Relic Loop.
