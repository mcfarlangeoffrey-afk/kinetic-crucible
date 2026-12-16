# Kinetic Crucible

> *"Your weapon isn't your sword — it's the room."*

**Kinetic Crucible** is a dark HD-2D real-time action-physics roguelike built in **Godot 4.7.2**. Set inside **The Crucible**—a sunken, decaying alchemical foundry-citadel converted into an 18-level underground war-foundry—every floor is a compact clockwork assassination diorama where enemies are living puzzle pieces, `Hold Shift` Crucible Focus drops time to `0.2×` bullet-time, and environmental chain reactions do the heavy lifting.

---

## Core Mechanics & Pillars

- **60 FPS Action-Physics & Crucible Focus (`Hold Shift`):**
  - `WASD` / Arrow Keys — Continuous movement with doorway corner-slide, elevation ramps, ice glide, and water wading.
  - `Mouse Aim` — 360° look-at, live aim reticle, world hover tooltips, and kick-trajectory preview.
  - `LMB` — Quick directional cleave: chips unarmored foes, backstab-crits `UNWARY` targets (`2×`), shatters `BRITTLE` foes (`2×`), cracks Crumbling Pillars, ruptures wall grates, and parries/deflects incoming projectiles toward your cursor.
  - `RMB` — Heavy frontal kick launching enemies, Oil Casks, Boulders, Braziers, and Prisms with continuous 2D velocity (`vel: Vector2`).
  - `Space` — Dash / dodge-roll with invulnerability frames (i-frames).
  - `1`–`8` — Instant cursor-cast spells (or click hotbar slots for a 360° aim preview).
  - `Q` / Middle-Click — Toss a Slag Coin Lure; the nearest `UNWARY` patrol investigates (`❓`) that exact tile.
  - `E` — Context interact (tip Braziers, rotate Prisms 90°, rupture pipes, snap winch ropes, claim shrines, reclaim intact Pocket Prisms, descend stairs).
  - `F` / `C` — Quick-cast / cycle Tactical Belt deployables and reagents.
  - `Hold Shift` — **Crucible Focus (`0.2×` Bullet-Time + Instinct)** slows world time to 20% while revealing interactive prop links, pressure plates, enemy patrol loops, and vision cones.
- **3-Beat Clockwork Floor Rhythm (*Observe → Sabotage → Escalate*):**
  - Every floor opens on a safe opening vantage with zero instant spawn aggro. Quiet sabotage (coin lures, prism rotation, smoke cover, oil/water pooling) sets up multi-step engineered accidents before escalating into full real-time combat—with no instant-fail stealth penalties.
  - **Overseer VIP Targets:** Eliminating a floor's named Overseer(s) unseals the Exit Stairs; completing room-specific **Accident Challenges** unlocks bonus Relic Vaults, Crucible Slag, and Mastery Stamps.
- **Hybrid Continuous Bodies + Mass-Conserving Cellular Elements (`FluidPhysics.gd`):**
  - **3 Floor Liquids:** `WATER`, `OIL` (floats and burns on water), and `ACID` (melts armor, wood bridges, and doors).
  - **2 Air-Layer Clouds:** `SMOKE / STEAM` (`SCALDING_STEAM` when heated) and `EXPLOSIVE_GAS` (drifts with wind and detonates with vacuum pull).
  - **2 Floor Solid States:** `ICE` (near-zero friction + `BRITTLE` shatter) and `BURNING` (spreading firefronts).
- **Weaponized Enemy Archetypes:**
  - **Powder-Bearer** (volatile kegs & oil trails), **Iron Shield-Warden** (directional tower shield & heavy armor), **Line-of-Fire Marksman** (telegraphed physical crossbow bolts you can parry or bait into friendly fire/props), **Foundry Brute** (bull charges that smash pillars and bridges), and **Arc Zealot** (interruptible/parryable elemental orbs bounceable off 90° Prisms).

---

## Playable Heroes & Equipment

Currently implemented in `data/heroes.json` and `docs/SPELL_DESIGN_BIBLE.md` (with expansion to 4 starters + 6 mastery-unlockable specialists planned in Phase 3):

| Hero | Title & Archetype | Starter Element | Signature Spells | Starter Belt (`[F]`) |
|---|---|---|---|---|
| **Torvald** (`crag_forge`) | The Siege Juggernaut *(Mass & Billiards)* | Gale Thrust | Seismic Stomp, Lodestone Surge | Siege Stone ×2 |
| **Nyx** (`night_veil`) | The Veil-Wraith *(Stealth & Vertical Acrobat)* | Riptide Surge | Phase Swap, Kinetic Tether | Smoke Pellet ×2 |
| **Vesper** (`cinder_pact`) | The Crucible Alchemist *(Fluid Chemistry & Demolition)* | Spark Snap | Catalyst Boil, Vacuum Implosion | Fume Canister ×2 |
| **Seraphina** (`rime_court`) | The Chronos Architect *(Stasis, Optics & Bullet-Time)* | Arc Conduit | Glacial Runway, Ricochet Ward | Pocket Prism ×2 |

*(Note: Draft lore updates in `docs/LORE_BIBLE.md` stage alternate names such as `Wren` and `Kiyomi` prior to code/data integration.)*

Additional systems include a `4 × 3 = 12` zero-overlap active spell roster, 12+ physics-bending Relics (`scripts/RelicSystem.gd`), real-time Motion Matching (`data/motion_db/humanoid_loco.mdb`), and handcrafted/procedural diorama tooling (`scripts/DungeonGen.gd`, `scripts/MapMakerController.gd`).

---

## Tech Stack

- **Engine:** Godot Engine **4.7.2** (`Forward Plus` renderer, `scenes/Main.tscn`)
- **Language:** GDScript (`scripts/`)
- **Shaders & VFX:** Custom GDShaders (`shaders/`) for PBR architectural surfaces, fluid/gas/fire simulation, tactical telegraphs, and 3D live portraits

---

## Development & Roadmap Status

1. **Phase 1 (Complete):** Real-time 60 FPS core engine, action-physics kick/cleave/parry/dash, `Hold Shift` Crucible Focus (`0.2×` bullet-time), `Q` coin lure, `E` interact, real-time fluid/fire simulation, enemy alert/telegraph AI, and forged-bronze HUD.
2. **Phase 2 (Next):** Handcrafted *Hitman*-style 2D multi-elevation diorama engine, directional vision cones & acoustic tiers, Overseer VIP targets, destructible wooden bridges, hanging chandeliers/winches, toppling domino pillars, Accident Challenges, and Crucible Conditions.
3. **Phase 3:** 4 Asymmetric Starters + 6 Mastery-Unlockable Specialists, per-floor 3 Crucible Sparks, and physics relics.
4. **Phase 4:** 3 Crucible Wings (12 encounters), multi-phase real-time bosses, late-game toy mechanics, and Crucible Cam instant replay.

---

## Running Headless Tests

### Locally

Make sure **Godot 4.7.2** is available on your `PATH` (or substitute the path to your Godot binary):

```bash
# 1. Warm the project import cache
godot --headless --path . --import --quit

# 2. Run the automated headless verification suite
godot --headless --path . -s "res://tests/headless_suite.gd"

# 3. Verify live main scene boot
godot --headless --path . --quit-after 5
```

### Continuous Integration (GitHub Actions)

Automated tests run via [`.github/workflows/godot-tests.yml`](.github/workflows/godot-tests.yml) on every `push` / `pull_request` to `main` (and via manual `workflow_dispatch`). The workflow caches Godot `4.7.2-stable` on `ubuntu-latest`, warms the project cache, executes `res://tests/headless_suite.gd`, and runs a 5-second headless boot check.

---

## Documentation

- [`docs/GAME_VISION.md`](docs/GAME_VISION.md) — Locked Master North Star, core pillars, controls, and 4-phase roadmap
- [`docs/LORE_BIBLE.md`](docs/LORE_BIBLE.md) — World premise, six-strata descent, and specialist agendas
- [`docs/SPELL_DESIGN_BIBLE.md`](docs/SPELL_DESIGN_BIBLE.md) — 7-Gate spell audit, Tactical Belt contract, 12-spell roster, and relics
- [`docs/COMBAT_BALANCE_SPEC.md`](docs/COMBAT_BALANCE_SPEC.md) — Combat balance specification
- [`docs/MAP_DESIGN_RUBRIC.md`](docs/MAP_DESIGN_RUBRIC.md) — Arena and diorama design rubric

---

## Asset Credits & Licenses

Kinetic Crucible uses commercially cleared assets (CC0 1.0 Public Domain, CC-BY 4.0 with attribution, MIT, and custom-authored works), including the **100STYLE Human Locomotion Dataset** (CC-BY 4.0), **Quaternius Universal Animation Library** (CC0 1.0), **KayKit** dungeon/skeleton foundations (CC0 1.0), **Poly Haven** PBR textures, props, and HDRIs (CC0 1.0), and **Godot Engine 4.7.2** (MIT).

See [`CREDITS_LICENSES.md`](CREDITS_LICENSES.md) for full attribution details and license terms.
