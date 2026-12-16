# Kinetic Crucible — Curated Map Design Rubric & Adversarial Scoring System (v4.1)

> **Purpose:** Authoritative, **anti-gaming, anti-rush, multi-floor-verified, lore-grounded, visually breathtaking** standard for designing, stress-testing, and certifying every handcrafted diorama in *Kinetic Crucible*. Mirrors the live automated evaluator in `MapSchema.score_map()` ([MapSchema.gd](../scripts/MapSchema.gd)), the 6-Strata Crucible canon in [LORE_BIBLE.md](LORE_BIBLE.md), and the live **Map/Check** Scorecard in Map Studio ([MapMakerUI.gd](../scripts/MapMakerUI.gd)).

---

## 1. Why v4.1 Exists: Anti-Gaming + Diegetic World-Function + Anti-Rush + Precision + Scenic Grandeur + Fair Platforming + Zero-Bloat Scarcity + Foundry WOWs

1. **Adversarial Anti-Gaming (v2.0):** A naive additive rubric rewards kitchen-sink clutter while missing fatal level-design breaks like a **floating gate players can walk around**, an **unguarded highway bypassing the entire gauntlet**, or a **crumbling chasm slab whose Apex collapse timer (`0.38s`) is tighter than the hero's grounded `jump_cd` (`0.35s`)**.
2. **Diegetic Industrial Coherence (v2.1):** *The Crucible* is a seized 18-level subterranean abbey **converted by Lord-Marshal Severin into a vertical war-foundry**. Every machine on a floor must make literal physical & industrial sense for **what that stratum actually produces, pumps, refines, wards, or defends**.
3. **Anti-Rush Strategic Pacing (v2.2):** A player must **never** be able to snipe/drop the Overseer and sprint straight past the rest of the floor onto the Exit Stairs. Both live gameplay (**Industrial Seal Lock Valves**, **Contested Extraction & `1.45s` Hatch Unlatch**, **Garrison Lockdown Alarm Bulkheads**) and the rubric (**`Overseer-Sprint Cheese -7`**) enforce thoughtful, multi-wing tactical play without punishing Ghost stealth.
4. **Objective-Loop & Geometric Precision Verification (v3.0):** Adversarial playtesting on 5-elevation Grand Maps proved that **proximity checks alone can still pass "theme-park" flaws**. Rubric v3.0 added **7 deep geometric & multi-floor exploit detectors**: full **Objective-Loop Zero-Machine Bypass**, **Cardinal Prism Ray Verification**, **Pressure-Plate Jet Hit Verification**, **Chandelier Winch Stealth Clearance**, **Cosmetic Cracked-Wall Detour Value**, **Door-on-Ramp 3D Seam Prevention**, and **Blind Elevated Gallery** sightline audits.
5. **Breathtaking Visual Grandeur & Zero Dead Doors (v3.1):** Great Crucible maps must **take the player's breath away**. Rubric v3.1 promoted **Pillar 10: Visual Grandeur, Landmarks & Scenic Beauty (`8 pts`)**, added Exploit #17 (**`Redundant / Dead-End Door -4`**), and added **Human Gate #7: The Breathtaking Screenshot Test**.
6. **Authentic Foundry Craft & Landmark Coherence (v3.2):** Chapter V–VI war-foundries (`biome_depth >= 13`) must read unmistakably as roaring heavy metallurgical ironworks—**not** stained-glass cathedral crypts. Rubric v3.2 introduced Exploit #18 (**`Theme / Landmark Clash -4`**) and authentic 5-stage foundry landmarks (`ORE_RAIL`, `BLAST_FURNACE`, `BELLOWS_RIG`, live `CASTING_BED`, `GANTRY_CRANE`, `MOLTEN_CASCADE`, `FOUNDRY_WHEEL`, `CRUCIBLE_CAULDRON`, `INGOT_STACK`).
7. **Moving-Platform Platforming Craft & Fairness (v3.3):** Rideable chasm `SAW_TRACK` carriages, reciprocating `RAIL_SHUTTLE` ore carts, and vertical counterweight `FORGE_HOIST` elevators turn industrial machinery into active kinetic platforming—paired with Exploit #19 (**`Unfair Moving-Platform Timing / Missing Landings -6`**).
8. **Zero-Bloat Scarcity, Open Multi-Tier Vistas & Climax Tension (v4.0):** Even a "100/100" v3.3 map could hide empty 240-tile commuter hallways behind stray crates, stack 5 redundant crossings on one narrow chasm, spawn the hero inside a walled closet, or end in an empty Lockhouse anticlimax. Rubric v4.0 closes every single one of those loopholes with **4 new hard exploit detectors** (**Exploit #20 `Crossing Redundancy -5`**, **Exploit #21 `Blind Spawn Closet -5`**, **Exploit #22 `Climax-Zone Vacuum -4`**, **Exploit #23 `Diluted Dead Space -4`**), upgrades `dead_sectors` to require **real gameplay activity** (`<= 20%` empty sectors, ignoring lone doors/crates!), and introduces two high-skill interactive foundry levers (`BELLOWS_DAMPER` and `SLAG_SLUICE`) plus visible zero-text conduits (`SLAG_CHANNEL`, `SPILLWAY_GUTTER`).
9. **Foundry "WOW" Setpieces, Wordless Environmental Storytelling & Caltrops Purge (v4.1):** Chapter V–VI foundries purge out-of-theme medieval `CALTROPS` traps (now penalized under Exploit #18 `theme_landmark_clash -4`), add 2 new foundry mechanisms (`SLAG_SEALED_GATE` melted open via Over-Stoke/Thermal Shock and one-way `SABOTEUR_PULLEY` escape winches), and introduce 4 wordless storytelling landmarks (`DERAILED_CART`, live molten `COLOSSUS_MOLD`, `SABOTEUR_WORKBENCH`, `WARPLATE_STAGING`) alongside rideable Endless Waterfall flumes.

Rubric **v4.1** pairs **10 Hardened Craft Pillars (100 Base Points)** with **23 Explicit Adversarial Exploit Penalties** and a **7-Gate Human Playtest Sign-Off** required for S-Tier ship certification:

$$\text{Final Score} = \text{clamp}\!\left(\sum_{i=1}^{10} \text{Pillar}_i - \sum \text{Adversarial Penalties},\; 0,\; 100\right)$$

---

## 2. The 6-Strata Crucible Industrial Pipeline (What Is Done / Made Here)

Gravity feeds raw cargo, water, pitch-oil, and vitriol **top-to-bottom** down the mountain, while volcanic kiln heat and leyline ward-charge surge **bottom-to-top**:

| Ch. | Depths | Stratum | Boss | What Is Done / Processed / Made Here | Native Working Machinery | Secondary | Anachronistic (Penalized) |
|:---:|:---:|---|---|---|---|---|---|
| **I** | 1–3 | **Sunken Undercroft** | *The Crucible Warden* | **Outer Gatehouse, Cargo Intake & Anti-Army Kill-Boxes.** Controls mountain water intake, supply hoists, and bottleneck chokepoints built to slaughter royal regiments four abreast. | `DRAWBRIDGE`, `WINCH_GATE`, `CRUMBLING_SLAB`, `RAIL_SHUTTLE`, `FORGE_HOIST` | `FLAME_VENT` *(oil-spillway fire locks)* | `FORGE_PISTON`, `SAW_TRACK`, `SHOCK_COIL` |
| **II** | 4–6 | **Ember Crypts** | *Deacon Maren* | **Pitch-Oil Refining & Gravity Fuel Manifolds.** Royal tombs gutted into pressurized tar-boiling vats and gravity lamp-oil conduits (plumbed by Vesper) feeding the deep kilns below. | `FLAME_VENT` *(vapor purge vents)*, `WINCH_GATE` *(firebreaks)*, `CRUMBLING_SLAB`, `RAIL_SHUTTLE`, `FORGE_HOIST` | `DRAWBRIDGE` *(tar-trench spans)* | `FORGE_PISTON`, `SAW_TRACK`, `SHOCK_COIL` |
| **III** | 7–9 | **Flooded Cisterns** | *Captain Garrick* | **Hydro-Cooling Reservoirs & Vitriol Acid-Etching Vats.** Captures mountain water to quench deep kilns while Vesper's caustic vitriol vats pickle iron plate & dissolved the first royal vanguard. | `DRAWBRIDGE` *(sluice spans)*, `WINCH_GATE` *(floodgates)*, `CRUMBLING_SLAB` *(eroded spans)*, `RAIL_SHUTTLE`, `FORGE_HOIST` | — | `FORGE_PISTON`, `SAW_TRACK`, `FLAME_VENT`, `SHOCK_COIL` |
| **IV** | 10–12 | **Mirror Catacombs** | *High-Cantor Orlov* | **Astral Prism-Ward Relays & Leyline Power Grid.** Channels volcanic leyline charge through 90° sapphire prisms & arc capacitors to power the anti-extraction ward blocking Gideon's rift. | `SHOCK_COIL` *(ward capacitors)*, `WINCH_GATE`, `DRAWBRIDGE`, `CRUMBLING_SLAB`, `RAIL_SHUTTLE`, `FORGE_HOIST` | — | `FORGE_PISTON`, `SAW_TRACK`, `FLAME_VENT` *(soot ruins optical prisms)* |
| **V** | 13–15 | **Obsidian Foundry** | *Iron-Smith Hagan* | **Volcanic War-Kilns, Stamp Mills & Plate-Shearing Bays.** Captive royal siege-smiths (including Torvald's brother) crush ore, stamp siege-plate under drop-hammers, cut armor/timbers on rail saws, and assemble furnace automatons. | `FORGE_PISTON`, `SAW_TRACK`, `FLAME_VENT`, `DRAWBRIDGE`, `WINCH_GATE`, `CRUMBLING_SLAB`, `RAIL_SHUTTLE`, `FORGE_HOIST`, `BELLOWS_DAMPER`, `SLAG_SLUICE`, `SLAG_SEALED_GATE`, `SABOTEUR_PULLEY` | `SHOCK_COIL` *(kiln arc-igniters fed from Ch. IV)* | — |
| **VI** | 16–18 | **Crucible & Throne Sanctum** | *Lord-Marshal Severin* | **Volcanic Crown Re-Tempering Altar (All-Strata Convergence).** Unites pitch-oil (Ch. II), quench/vitriol (Ch. III), astral prism-arcs (Ch. IV), and drop-forging (Ch. V) to awaken the stolen Crown. | **ALL 14 Machines** *(convergence terminus)* | — | — |

### Diegetic Industrial Role of Every Machine
- **`FLAME_VENT`:** Pressurized pitch-vapor relief nozzle (Ch. II), gatehouse oil-spillway burner (Ch. I), or blast-furnace slag exhaust port (Ch. V–VI).
- **`SHOCK_COIL`:** High-voltage astral leyline capacitor pylon sustaining the Mirror Catacombs' anti-extraction ward (Ch. IV) or firing deep kiln ignition relays (Ch. V–VI).
- **`FORGE_PISTON`:** Hydraulic/steam ore-crushing and armor-plate stamping drop-hammer (Ch. V–VI) — wedging a basalt counterweight Boulder or Forge Anvil underneath physically jams the press.
- **`SAW_TRACK`:** Steam-driven iron-plate shearing and siege-timber cutting blade on recessed foundry floor rails (Ch. V–VI). Chasm-spanning rails expose a rideable iron carriage housing (`0.42m` deck) accessed strictly via `Space` Jump while keeping ground-level blades lethal; `LMB` while riding performs an **Express Reverse**!
- **`RAIL_SHUTTLE`:** Counterweighted reciprocating narrow-gauge ore shuttle ferrying heroes, boulders, oil casks, and guards across chasms (`0.16m` deck, All Strata) — wire a Floor Switch to hold & load rolling firebombs!
- **`FORGE_HOIST`:** Vertical chain-driven counterweight cargo lift cycling cleanly between lower and upper floor tiers (`elev_lo ↔ elev_hi`, `0.08m` deck, All Strata) with rim-alignment docking guards and `[E]`/Strike Counterweight **Snap-Latch** express transit!
- **`BELLOWS_DAMPER`:** Monumental Blast Furnace Over-Stoke Throttle (Ch. V–VI): `[E]`/Kick/Melee/Fire/Gale/Bolt **Over-Stokes** a 380 px/s Thermal Gale, melts `SLAG_SEALED_GATE` bulkheads open, re-melts `CASTING_BED`s, auto-fires nearby `SLAG_SLUICE`s, and collides with an active Endless Aqueduct into **Thermal Shock Cataclysm**!
- **`SLAG_SLUICE`:** Iron ladle diverter valve (Ch. V–VI): `[E]`/Strike/Bolt pours live molten iron down a recessed floor gutter (`5.5s`), creating temporary `hot_casting_beds` that flash Oil or combine with Water into a huge Quench Steam curtain!
- **`SLAG_SEALED_GATE`:** Heavy armored vault bulkhead welded shut by cooled iron slag (Ch. V–VI, impassable to weapons & `[E]`). Melts wide open when the Blast Furnace is Over-Stoked or during Thermal Shock Cataclysm — optional high-skill shortcut!
- **`SABOTEUR_PULLEY`:** One-way hidden brass escape winch & zipline cable (Ch. V–VI) launching the hero from a hidden abyssal grotto straight up onto a linked flanking overlook (`linked_switch_pos`)!
- **`CRUMBLING_SLAB`:** Age-fractured abbey masonry, water-rotted spillway span, or kiln-cracked slag catwalk (All Strata).
- **`DRAWBRIDGE`:** Counterweighted cargo, sluice-inspection, or molten-pit gantry retracted during siege lockdown (All Strata).
- **`WINCH_GATE`:** Heavy lockhouse portcullis, oil firebreak shutter, floodgate bulkhead, or warded vault seal (All Strata). Slams shut automatically during **Garrison Lockdown** unless its counterweight switch is held!
- **`SEAL_LOCK`:** Pressurized shaft interlock valve (Aqueduct Sluice Valve, Pitch Fuel Wheel, Prism Ward Relay, or Kiln Counterweight Wheel) placed in distinct facility wings (All Strata). Requires a deliberate `1.25s` `[E]` crank (interrupted by damage or movement) before the Descent Hatch can unlatch.

### Moving-Platform Authoring Rules (v3.3)
- **Rideable Saw-Carriages:** Chasm-spanning `SAW_TRACK` spans MUST start & terminate on solid non-chasm rims (`lane[0]` & `lane[-1]`) with `period >= 2.82s` (`Apex period * 0.64 >= 1.8s`). Pair with perpendicular `FLAME_VENT` cross-lanes to reward mid-ride `Space` Jumps (passive riders have `air_above_deck_z == 0.0` and take honest damage!).
- **Chasm Ore-Shuttles (`RAIL_SHUTTLE`):** Require `active_dur >= 0.86s` (`Apex dwell * 0.64 >= 0.55s`) and solid boarding landings at both ends. Shuttles carry both heroes and kicked props/guards, enabling rolling-cask deliveries and mid-span chasm kicks!
- **Vertical Counterweight Hoists (`FORGE_HOIST`):** Place in a carved shaft bordered by `>= 2` walkable non-wall/non-chasm landings at distinct elevations (`elev_lo` and `elev_hi`, auto-detected from cardinal rims) with `active_dur >= 0.86s` (`Apex dwell * 0.64 >= 0.55s`).
- **3-Beat Wave Corridors:** Stagger sequential `FORGE_PISTON` and `FLAME_VENT` units along the same `period` (e.g., `3.3s`) at `0.0 / 1.1 / 2.2` phase offsets so players read a rhythmic gallop instead of chaotic noise!

### The 4-Stage Facility Flow Rule (How to Lay Out a Believable Floor)
Every handcrafted floor should read spatially as a real working bay:
1. **Intake / Loading:** Arrival gatehouse, elevated ramps (`z=2`), supply casks, basalt counterweights, or aqueduct inflow grates.
2. **Workfloor / Processing:** The chapter's signature working machinery lined cleanly along operating lanes (e.g., stamping presses → shearing rail → quench trough in Ch. V; oil manifolds → boiler vaults → purge vents in Ch. II).
3. **Drainage / Exhaust / Waste:** Sunken `z=0` troughs, iron floor drain grates (`~`), wall pipes (`WATER_GRATE` / `OIL_PIPE`), scorch marks, or slag pits showing where runoff visibly goes.
4. **Foreman's Control / Lockhouse:** Elevated winch alcoves, chandeliers, iron bulkheads, and a patrolling **Overseer VIP** whose route inspects the machinery.

---

## 3. The 10 Hardened Craft Pillars (100 Base Points)

| # | Pillar | Max | Core Question & Anti-Gaming Standard |
|---:|---|:---:|---|
| **1** | **Opening Vantage & Spatial Legibility** | **10** | Safe spawn (`0` close LOS aggro), framed/elevated arrival, *live LOS sightline* onto a moving threat/obstacle/chasm, and deliberate visual signposting (`3+` clerestory, `3+` braziers, `3+` scars + carpets). |
| **2** | **Routing Topology & Anti-Bypass Resistance** | **14** | Guaranteed reachability, zero wooden-bridge soft-locks, `2–3+` *structurally separated* corridors (real walls/chasms between path checkpoints), 4-spine support, **and no unguarded "Free-Walk" highway** bypassing all obstacles/guards. |
| **3** | **Mechanical Mastery & Focused Obstacles** | **12** | Focused motif mastery (**2–5** intentional obstacle types—never kitchen-sink dumping), **LOS-verified** Double-Duty overlap with patrol lanes, staggered phase offsets (`3+`), jump-clearable hazards (including chapter-native pressure jets & 1-tile chasm spans!), sabotageable variety, and physical feasibility. |
| **4** | **Physics & Elemental Synergy Quality** | **12** | **LOS-verified** chain-reaction clusters within honest kick/launch radii (`2–5.5t`), distinct elemental + kinetic pairings, and disciplined prop economy (no trivializing spam). |
| **5** | **Enemy Choreography, Cover & Living Roles** | **11** | Complementary roles scaled to playable area, multi-point patrol loops, **hard cover** along Marksman/Zealot lanes, and an **Overseer VIP** patrolling through `3+` LOS-verified accident hooks (never cheaply snipeable from spawn). |
| **6** | **4-Hero Parity & Counterplay Breadth** | **9** | Genuine signature loops for **Torvald** (heavy kinetics/breach/jam), **Nyx** (doors/darkness/flanks/jump vaults), **Vesper** (oil/fire/catalysis/armor melt), and **Seraphina** (water/conduction/prisms/bullet-time). |
| **7** | **Difficulty Escalation Integrity (`1 → 2 → 3`)** | **9** | **Standard → Hard → Apex** escalates *mechanics*: new obstacles/chokes, tactical guard swaps, **freebie tightening** (fewer free casks/prisms on Hard/Apex), escalating Crucible Conditions, and `0` errors across all 3 tiers. |
| **8** | **Pacing, Spatial Contrast & Dead-Zone Discipline** | **7** | **Spatial contrast** (mix of tight `2`-tile chokes AND `3–5`-tile footsie pockets), low **Dead-Sector ratio** across walkable `8×8` quadrants, 2 room-specific Accident Challenges, and clean Validator status. |
| **9** | **Diegetic World-Function & Stratum Coherence** | **8** | Declared `industrial_purpose` (`>= 18` chars explaining what this floor makes/processes/guards), `100%` chapter-aligned machinery (zero out-of-stratum anachronisms), visible plumbing/drainage (`~` grates, wall pipes, or `z=0` troughs), chapter-signature fluid/prop coupling, and lived-in facility supervision (named zones/decor/scars + Overseer). |
| **10** | **Visual Grandeur, Landmarks & Scenic Beauty (v3.2)** | **8** | **Breathtaking architectural spectacle:** dramatic multi-tier verticality (`3–5` distinct elevation levels), signature kinetic landmarks (multi-floor waterfalls, abyssal chasm bridges, chandeliers/molten ladles, shrines, and Chapter V–VI metallurgical setpieces: `BLAST_FURNACE`, `BELLOWS_RIG`, live `CASTING_BED`, `GANTRY_CRANE`, `ORE_RAIL`, `INGOT_STACK`), dual-temperature volumetric lighting contrast (smoky molten furnace amber vs cool quench azure + glowing abyss), and rich axial framing (deck plates/carpets, battle scars, curated zone decor & named wings). |

---

## 4. Adversarial Exploit Penalties (Hard Deductions)

Every detected structural or lore exploit subtracts points immediately and prints clickable tile coordinates in Map Studio so the designer can snap straight to the flaw:

| Exploit | Penalty | Exact Mechanical / Lore Check |
|---|:---:|---|
| **Floating / Unframed Gate or Door** | **`-10` / `-5`** | A `WINCH_GATE` (`-10`) or Door (`-5`) lacks solid walls/chasms framing two opposite sides (`N+S` or `E+W`), allowing players to walk around it in open space. |
| **Unfair Chasm-Jump Crumble Timer** | **`-8`** | A `CRUMBLING_SLAB` bordered by chasms has an effective Hard/Apex collapse time `< 0.50s` — tighter than `CombatFootsies.BALANCE["jump_cd"]` (`0.35s` grounded) + `0.10s` landing settle. |
| **Free-Walk Bypass Highway** | **`-8`** | Lowest-resistance Dijkstra from Spawn → Exit finds a path encountering `0` obstacles, `0` chasms, `0` close guard threat lanes (`<= 2.5t`), and `0` barred/iron chokes. |
| **Overseer-Sprint Cheese** | **`-7`** | Killing the Overseer leaves an unobstructed low-friction dash straight to Exit (`0` wing-distributed `SEAL_LOCK` valves `>= 7t` from Exit / `>= 5.5t` from Spawn AND post-Overseer mechanical resistance `< 4` — no framed Portcullis/Iron Lockhouse/Drawbridge/Hazard checkpoint). |
| **Stratum Machinery Anachronism** | **`-4` / `-6`** | Placing `1` (`-4`) or `2+` (`-6`) out-of-stratum obstacle kinds for the map's `biome_depth` chapter (e.g., Obsidian Foundry `FORGE_PISTON`/`SAW_TRACK` or Mirror Catacomb `SHOCK_COIL` inside a Chapter I Undercroft or Chapter II Ember Crypts). |
| **Dead-Wall Obstacle Stub** | **`-6`** | A directional obstacle (`FLAME_VENT`, `SHOCK_COIL`, `SAW_TRACK`) hits a solid wall or map border after `< 2` tiles. |
| **Freebie Spam / Economy Bloat** | **`-6`** | `> 2` Leyline Shrines on one floor OR free Oil Casks exceeding `guards + 2`. |
| **Ghost-Town Dead Sectors (v4.0)** | **`-5`** | `> 20%` of playable `8×8` map sectors contain `0` guards/patrol segments, `0` obstacle lanes, `0` traps, `0` wall hazards, `0` chandeliers, `0` shrines, and neither Spawn nor Exit (stray doors/crates no longer mask hollow hallways!). |
| **Kitchen-Sink Overcrowding** | **`-4`** | Stuffing `>= 6` distinct obstacle types into a compact arena (`< 360` playable tiles) without thematic restraint. |
| **Zero-Machine Objective Bypass (v3.0)** | **`-7`** | On large/multi-floor maps (`>= 550` playable tiles, `>= 3` periodic hazards), the full `Spawn → Seal Locks → Overseer → Exit` loop can be sprinted touching `0` hazard lanes, `0` traps, `0` chasm crossings, and `0` Winch Gates. |
| **Dead Prism Alignment (v3.0)** | **`-4`** | A Diff-1 Optical `PRISM` hits `0` guard patrol segments, conductive/explosive props (`FORGE_ANVIL`, `OIL_CASK`, `BRAZIER`, `SHOCK_COIL`), or fluid pools on all 4 cardinal rays. |
| **Misaligned Plate Jet (v3.0)** | **`-4`** | A Diff-1 `PRESSURE_PLATE` Wall Jet fires a dead lane intersecting `0` guard patrol corridors, flammables (`OIL`/gas), bridges, or props. |
| **Unsafe / Dead Chandelier Winch (v3.0)** | **`-4`** | A Diff-1 Chandelier's `winch_pos` sits `< 1.8t` from a guard patrol (forcing face-pull) OR its `3×3` drop zone hits `0` patrol segments or flammables. |
| **Cosmetic Cracked Walls (v3.0)** | **`-4`** | On large or multi-breach maps, every `CRACKED_WALL` sits beside an open door/archway so the best breach saves `<= 6` tiles. |
| **Door-on-Ramp Seam (v3.0)** | **`-4`** | A hinged Door sits flush on a Ramp's entry/exit axis without a 1-tile flat threshold landing. |
| **Blind Elevated Gallery (v3.0)** | **`-4`** | A high-elevation ranged unit (`z >= 3`) has `< 3` open cliff/chasm overlook rim tiles in LOS (excluding ramp stairwells) because solid walls enclose its gallery. |
| **Redundant / Dead-End Door (v3.1)** | **`-4`** | A hinged Door opens into a solid wall/chasm, sits within `<= 8` steps of an open archway or duplicate doorway into the same room, OR a `PORTCULLIS_GATE` (`G`) backs flush into solid bedrock looking like a door going nowhere. |
| **Theme / Landmark Clash (v4.1)** | **`-4`** | Placing Gothic cathedral stained-glass `ROSE_WINDOW` landmarks OR medieval dungeon `CALTROPS` traps inside a Chapter V–VI (`biome_depth >= 13`) heavy war-foundry instead of authentic industrial landmarks (`BLAST_FURNACE`, `BELLOWS_RIG`, `CASTING_BED`, `COLOSSUS_MOLD`, `DERAILED_CART`, `SABOTEUR_WORKBENCH`, `WARPLATE_STAGING`, `GANTRY_CRANE`, `ORE_RAIL`, `INGOT_STACK`) and Steam Floor Grates. |
| **Unfair Moving-Platform Timing (v3.3)** | **`-6`** | A `RAIL_SHUTTLE` (`active_dur * 0.64 < 0.55s` or missing solid end landings), `FORGE_HOIST` (`active_dur * 0.64 < 0.55s` or `< 2` walkable adjacent landings), or chasm-spanning rideable `SAW_TRACK` (`period * 0.64 < 1.8s` or missing solid pads at `lane[0]` / `lane[-1]`). |
| **Crossing Redundancy (v4.0)** | **`-5`** | `>= 4` parallel crossings piled within `6` tiles on the same contiguous chasm component, OR an unconditional free static `WOOD_BRIDGE` sitting within `<= 3` Manhattan tiles of a moving `SAW_TRACK` / `RAIL_SHUTTLE` bridging the same chasm. |
| **Blind Spawn Closet (v4.0)** | **`-5`** | On multi-tier curated maps (`>= 3` elevation tiers, `>= 500` playable tiles), Spawn is sealed in a tight box (`< 28` visible non-wall tiles in radius `6` OR `0` lower-elevation / chasm tiles visible from Spawn or within `2` steps). |
| **Climax-Zone Vacuum (v4.0)** | **`-4`** | On Grand maps (`>= 550` playable tiles), zero active Diff-1 machinery (excl. `SEAL_LOCK`), chandeliers, or traps sit within `8` tiles of Exit Stairs (`stairs_pos`). |
| **Diluted Dead Space (v4.0)** | **`-4`** | On Grand maps (`>= 550` playable tiles), encounter density bloats beyond `playable_tiles / max(1, d1_guards) > 115.0` due to empty commuter hallways. |
| **Critical Soft-Lock / Instant Spawn Aggro** | **Cap `39 (F)`** | Exit Stairs unreachable from Spawn, OR guard starts in direct close LOS (`<= 6.5t`) of Spawn. |

---

## 5. Grade Scale

| Grade | Score | Certification Meaning |
|:---:|:---:|---|
| **S** | **90–100** | **Crucible Masterpiece** — Zero exploit penalties, believable in-world facility function, crisp identity across all 4 heroes & 3 difficulties. |
| **A** | **80–89** | **Strong Curated Floor** — High craft and replayability; 1–2 targeted refinements away from S-tier. |
| **B** | **70–79** | **Solid Blueprint (Has Exploits or Thin Pillars)** — Fun core loop, but has real mechanical, lore-fit, or topology gaps to fix before shipping. |
| **C** | **55–69** | **Early Draft** — Noticeably linear, anachronistic machinery, sparse synergies, dead sectors, or flat difficulty tiers. |
| **D** | **40–54** | **Weak Structure** — Major mechanical gaps, heavy exploit penalties, or poor pacing. |
| **F** | **0–39** | **Broken / Soft-Locked** — Unreachable exit, spawn aggro break, or empty shell. |

---

## 6. Manual Playtest Sign-Off (7 Human Gates for Ship-Ready S-Tier)

Automated scoring catches geometry, physics math, LOS, economy, and stratum anachronisms—but final S-tier certification requires one live playtest pass checking:
1. **The 5-Second Sightline Read:** Without opening a guide, can a fresh player immediately spot at least 2 clever ways to kill the Overseer or cross the arena?
2. **The Diegetic Facility Read:** Can a player tell in 10 seconds *what this room does for Severin's war-machine* (intake, fuel manifold, vitriol bath, prism relay, stamping mill, or Crown altar) purely from its architecture, pipes, drainage, and machinery?
3. **Hero Balance Feel-Check:** Beat the map on **Hard** with both **Torvald** (heavy kinetics) and **Nyx** (stealth/acrobatics)—does each feel distinct and earned?
4. **Destruction Trade-Off Check:** If you deliberately smash through a solid wall (`60 HP`) with Torvald/Vesper, does the `11`-tile acoustic alert create an exciting scramble instead of silently trivializing the whole room?
5. **Camera & Telegraph Clarity:** Are all `FORGE_PISTON` shadows, `SAW_TRACK` rails, and `FLAME_VENT` grates clearly readable at `39.5°` camera angle with zero south-wall occlusion surprises?
6. **Tempo & Retry Joy:** Does a clean run take **2.5–4 minutes**, and does dying on Apex make you immediately want to hit `[R]` and try a tighter combo?
7. **The Breathtaking Screenshot Test (v3.1):** Stop in **3 distinct wings** of the map (e.g., High Summit Overlook, Chasm Bridge / Waterfall Plunge, and East Vaulted Lockhouse) — would a single uncropped screenshot from each spot make a player pause and think *"whoa, this looks incredible — I want to explore every inch of this place"*? If any wing feels flat, bare, or monochrome, layer verticality, lighting contrast, landmark silhouettes, or living atmospheric motion before shipping!
