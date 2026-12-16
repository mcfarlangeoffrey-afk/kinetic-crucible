# Kinetic Crucible — Spell, Ability, Belt & Relic Design Bible

**Status:** Canonical Combat Kit Specification (`v2.3`)  
**Applies To:** `scripts/AbilitySystem.gd`, `scripts/RelicSystem.gd`, `scripts/Main.gd`, `scripts/RealTimeController.gd`, `scripts/UIController.gd`, `scripts/heroes/*Tech.gd`, `scripts/HeroDrillLibrary.gd`.

---

## 1. The 7-Gate Spell Audit & Creation Method

Every existing or proposed ability MUST pass all **7 mandatory gates** before entering the active spellbook:

| Gate | Rule | Failure Routing |
| :--- | :--- | :--- |
| **G1. Catalyst, Not Architecture / Gadget** | Manipulates energy, physical forces, phase states, or existing room objects — never conjures persistent room props (`Boulder`, `Prism`) or duplicates bottled fluids/smoke on infinite cooldowns. | Route to **Tactical Belt** (finite or recoverable physical tool). |
| **G2. Zero Kit Overlap** | Never duplicates any hero's built-in `LMB`, `Hold LMB`, `Space`, `Shift`, `[Q]`, a Belt item, or another spell's primary role. | **Cut**, **rework**, or **fold** into a Hero Passive / Relic. |
| **G3. Floor + Ceiling** | Delivers tactical value even in a bare stone room with 2 foes (**Floor**) AND triggers `>= 3` emergent reactions with terrain, fluids, props, or projectiles (**Ceiling**). | **Modify** to lift Floor/Ceiling, or **Cut**. |
| **G4. 1-Click Unambiguous Aim** | Resolves in **1 click / keypress** at the cursor with unmistakable preview (zero 2-step targeting, zero finicky wall-normal math). | Simplify targeting or **Cut**. |
| **G5. `0.2×` Slow-Mo Multiplier** | Creates a standout timing or mid-air intercept highlight inside `Hold Shift` Focus. | Demote to **Belt prep tool** or **Passive**. |
| **G6. 0.5-Second Trailer Clarity** | A viewer watching a muted 5-second clip immediately understands what physical force acted on the room. | Upgrade VFX/telegraph or **Cut**. |
| **G7. Economy Fit** | Infinite CD makes combat smarter → **Active Spell**; infinite spam bypasses room design → **Belt Charge**; numeric/slot perk → **Hero Passive / Relic / Upgrade**. | Place in correct economy bucket. |

### 4-Step Modification Recipe (When Sharpening Surviving Spells)
1. **Replace Static Painting with Motion:** Add a directional vector or physical wave so aim angle matters.
2. **Reward Primed Surfaces 2×:** Make casting onto existing fluids/fire/ice dramatically stronger than casting on bare stone.
3. **Add an Architecture Hook:** Touch at least two room toys (`Chandeliers`, `Cracked Walls`, `Pillars`, `Wood Bridges`, `Iron Doors`, `Pylons`, `Projectiles`).
4. **Add a `0.2×` Mid-Air Payoff:** Ensure aiming at airborne props, foes, or bolts during Focus yields a crisp interaction.

---

## 2. The Tactical Belt Contract

Physical deployables and bottled reagents live on the **Tactical Belt** under four ironclad rules:

1. **Conflict-Free Quick-Cast Hotkeys:**
   - **`[F]`** — Instant-casts the active Belt tool at the mouse cursor **without** overwriting the bound `RMB` spell.
   - **`[C]`** — Cycles through carried Belt tools.
   - **`[E]`** — Reclaims intact player-deployed `Pocket Prisms` (plus passive walk-over reclaim after a `0.8s` placement grace timer).
2. **Estus-Style Floor Recharge:** Every carried Belt tool refills to its `max_charges` when descending stairs to a new floor or activating a Leyline Shrine (prevents *"Too Good To Use"* hoarding).
3. **Recoverable Deployables:** Physical placed gadgets (`Pocket Prism`) return `+1` charge when reclaimed unbroken; a charge is only permanently spent for the floor if the prism is shattered.
4. **Mid-Floor Scavenging:** Supply Crates and defeated elite foes can refill `+1` Belt charge or grant an additional Belt tool (up to 3 carried slots).

### Canonical 7-Item Tactical Belt Catalog

| Belt ID | Name | `kinetic_kind` | Base Max | Starter Owner | Rules |
| :--- | :--- | :--- | :-: | :--- | :--- |
| `belt_siege_stone` | **Siege Stone** | `CONJURE_BOULDER` | `2` | **Torvald** | Drops a heavy rolling 3D Boulder — topples Pillars, snaps Bridges, blocks Lasers, or feeds Maul Bank-Shots. |
| `belt_smoke_pellet` | **Smoke Pellet** | `SMOKE_VEIL` | `2` | **Nyx** | Silent (`0` noise) 3×3 Stealth Smoke veil that breaks Enemy Vision Cones & sets up 3× Backstab crits. |
| `belt_fume_canister` | **Fume Canister** | `EXPLOSIVE_GAS_VENT` | `2` | **Vesper** | Releases a drifting 3×3 Explosive Gas cloud to herd with Bellows/Gale and detonate in a Vacuum Blast. |
| `belt_pocket_prism` | **Pocket Prism** | `CONJURE_PRISM` | `2` *(+1 w/ Prism Lens)* | **Seraphina** | Places an angled 90° mirror Prism (`NE`/`NW` by aim); **press `[E]` or walk over to reclaim** while intact! |
| `belt_oil_flask` | **Oil Flask** | `COAT_OIL` | `2` | Loot / Shrine | Splashes downhill volatile Oil that floats and burns right on top of Water. |
| `belt_acid_vial` | **Vitriol Vial** | `COAT_ACID` | `2` | Loot / Shrine | Splashes corrosive Acid that permanently melts heavy Armor and silently dissolves Wood Doors & Bridges. |
| `belt_blackout_dust` | **Blackout Pellet** | `SNUFF_ECLIPSE` | `2` | Loot / Shrine | Silently snuffs Braziers & Fires in 3 tiles into Steam/Smoke; panics patrols **when light sources are snuffed** (feeds `NyxTech.on_light_snuff()`). |

---

## 3. Canonical `4 × 3 = 12` Zero-Overlap Active Spell Roster

Every hero begins Floor 1 with **1 unique Elemental Fundamental + 2 unique Signature Force Spells** (zero shared starting spells across the 4 heroes) + **1 Starter Belt Tool**. The remaining **9 spells** enter the Floor-Clear / Shrine Arcane Tome draft pool.

| Hero | Starter Element | Signature #1 | Signature #2 | Starter Belt `[F]` |
| :--- | :--- | :--- | :--- | :--- |
| **Torvald** (`crag_forge`) | **Gale Thrust** (`elem_air`) | **Seismic Stomp** (`h_torv_2`) | **Lodestone Surge** (`h_torv_3`) | **Siege Stone ×2** |
| **Nyx** (`night_veil`) | **Riptide Surge** (`elem_water`) | **Phase Swap** (`h_nyx_2`) | **Kinetic Tether** (`h_nyx_tether`) | **Smoke Pellet ×2** |
| **Vesper** (`cinder_pact`) | **Spark Snap** (`elem_fire`) | **Catalyst Boil** (`h_vesp_boil`) | **Vacuum Implosion** (`h_vesp_vac`) | **Fume Canister ×2** |
| **Seraphina** (`rime_court`) | **Arc Conduit** (`elem_elec`) | **Glacial Runway** (`h_sera_3`) | **Ricochet Ward** (`h_sera_ward`) | **Pocket Prism ×2** |

### Spell Reference Summary
1. **`elem_fire` — Spark Snap (`IGNITE_TILE`, CD 1):** Universal ignition trigger for Oil, floating Oil-on-Water, Carpets, Wood Bridges/Doors, Gas, Casks, Ice melting, Chandelier snapping, and `5` burn DMG on bare stone.
2. **`elem_water` — Riptide Surge (`COAT_WET`, CD 2):** Directional hydraulic wave coating 3×3 downhill Wet + Wet Film while washing loose Casks, floating Oil slicks, and light/medium foes `1–2` tiles along aim vector.
3. **`elem_air` — Gale Thrust (`PUSH_TARGET`, CD 2):** 360° directional wind cone — blasts foes/props, deflects bolts, fans fire, surges fluids over cliffs, herds Gas/Smoke, snaps Chandeliers, snuffs lit Braziers (feeding `NyxTech`), and triggers Wall/Ramp/Self Recoil Leaps.
4. **`elem_elec` — Arc Conduit (`BEAM_LIGHTNING`, CD 2):** 360° chain lightning bouncing off Prisms & Ricochet Wards, conducting through Water/Wet Film/Iron Doors/Anvils/Metal Armor, powering Pylons, and snapping Chandeliers.
5. **`h_torv_2` — Seismic Stomp (`RADIAL_PUSH`, CD 2):** 360° shockwave launching foes & boulders airborne, breaching Cracked Walls, **shattering toppled Crumbling Pillars into live rolling Boulders**, shattering Brittle Ice, rattling nearby Chandeliers, briefly staggering armored Wardens, and sloshing adjacent puddles outward.
6. **`h_torv_3` — Lodestone Surge (`MAGNET_PULSE`, CD 2):** Wide magnetic vortex yanking armored foes, iron-hooped Casks & flying Marksman Bolts (flipped to `PLAYER`) into one kill-tile, while discharging Forge Anvils & powering Arc Pylons.
7. **`h_nyx_2` — Phase Swap (`PHASE_SWAP`, CD 2):** Instant position & velocity swap with any visible non-anchored Foe, Burning Cask, or Prop (`0.22s` i-frames, feeds `NyxTech.on_phase_swap()`).
8. **`h_nyx_tether` — Kinetic Tether (`KINETIC_TETHER`, CD 2):** 1-click elastic energy link binding the cursor target to the nearest foe/prop within `3.2` tiles (`5s`). The next shove, kick, blast, or chasm drop on either target copies full impulse to the other and snaps the tether.
9. **`h_vesp_boil` — Catalyst Boil (`CATALYST_BOIL`, CD 2):** 3×3 thermal-pressure surge. Bare-stone floor: superheats armored/metal foes (`5` dmg + `0.8s` guard break) & cooks Oil Casks (`1.35×` blast). Room ceiling: flashes ground `Oil` → Explosive Gas, `Water` → Scalding Steam, `Acid` → Corrosive Mist, and `Ice` → Water + Brittle shatter!
10. **`h_vesp_vac` — Vacuum Implosion (`VACUUM_IMPLOSION`, CD 2):** Tight `2.6`-tile inward pressure collapse sucking light/medium foes, Casks, Boulders, and drifting Gas/Smoke/Steam clouds onto one kill-tile while interrupting enemy attack windups.
11. **`h_sera_3` — Glacial Runway (`FREEZE_LINE`, CD 2):** 360° 5-tile frost rail. Freezing `Wet`/Film creates long-lasting **Deep Brittle Ice** (`+shatter`); freezing bare dry stone creates a brief `4s` **Rime Skidway**; quenches Fire into Steam.
12. **`h_sera_ward` — Ricochet Ward (`RICOCHET_WARD`, CD 2):** 1-click glowing repulsor rune (`6s`, max `2` active) on any wall, pillar, or open floor tile. `Kinetic Lance`, `Arc Conduit`, and enemy projectiles hitting it **auto-ricochet toward the nearest enemy within `6.5` tiles** (flipping enemy bolts to `PLAYER`), and slammed foes/boulders rebound off it at **`1.8×` velocity**.

*(Note: `Chronos Stasis` is exclusively Seraphina's `Hold LMB` signature — never duplicated as a spell slot. Seraphina's `Prismwright` passive refills `+1` `Pocket Prism` charge on Temporal Paradox Collapse and Prism-bounced kills.)*

---

## 4. Real-Time Crucible Relic Parity (`RelicSystem.gd`)

All 12 relics MUST fire in **both** Real-Time (`RealTimeController.gd`) and Turn-Based (`Main.gd`) combat:
* **Gale Dynamo (`RELIC_VACUUM_GALE`):** Casting `Gale Thrust` shaves `-1.0s` (`-1t` TB) off all other active spell cooldowns.
* **Rime Cleats (`RELIC_RIME_CLEATS`):** Foes shoved across Ice take `+3` Shatter DMG on wall/cliff slam.
* **Impact Resonator (`RELIC_LODESTONE`):** Wall/cliff slams emit a `3` DMG shockwave to adjacent foes within `1.35` tiles.
* **Molten Core (`RELIC_MOLTEN_BOULDER`):** Rolling boulders ignite Oil & erupt in Fire (`+2` heat) whenever they slam walls or crush foes.
* **Prism Lens (`RELIC_PRISM_LENS`):** Bouncing `Arc Conduit` off a Prism deals `+5` DMG, resets `Arc Conduit`'s cooldown, **and grants `+1` max `Pocket Prism` Belt charge**.
* **Hourglass Shard (`RELIC_HOURGLASS`):** Reduces all active spell cooldowns by `-25%` (`min 0.6s` RT / `-1t` TB).
* *(Plus unchanged working relics: `Scalding Kettle`, `Tesla Coil`, `Napalm Pitch`, `Aegis Ward`, `Blast Powder`, `Titan Knuckles`.)*
