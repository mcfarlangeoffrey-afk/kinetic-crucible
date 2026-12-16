# Kinetic Crucible — Combat Balance & Footsies Specification

Authoritative reference for future handcrafted maps, boss encounters, trap cadences, and Accident Challenges.  
All runtime constants live in a single source of truth: `CombatFootsies.BALANCE` ([CombatFootsies.gd](../scripts/CombatFootsies.gd)).  
World scale reference: `TILE_SIZE = 48 px` (`1 tile = 48 px`, `RealTimeController.gd` / `Main.gd`).

---

## 1. Design Philosophy: Low Skill Floor, High Skill Ceiling

- **Zero casual penalty:** Holding backpedal never feels sluggish (`>= 0.74x` global floor; every hero still backpedals faster than the fastest standard enemy sprint of `112 px/s`), the `115 ms` input buffer prevents dropped clicks during hitstop/recovery, and standard projectile parries stay 100% intact outside the Perfect Parry window.
- **High-skill expression (SC2 Micro + Street Fighter Footsies + Dark Messiah Billiards):**
  - Turning forward between swings (SC2 stutter-stepping) unlocks **+41.0%** more movement speed than blind backpedaling across all 4 heroes (`220 px/s` vs. `156 px/s`), plus Gear-3 **Momentum Stride**, **Cut-Plant Pivot Kicks**, and honest **Momentum Jumping**.
  - **On-Hit-Only** recovery cancels reward clean confirms while keeping whiffs honest.
  - Reading enemy **WINDUP (`COUNTER!`)** and whiff **RECOVERY (`PUNISH!`)** windows turns spacing into explosive kinetic launchers and Armor Crack setups.
  - **Perfect Parry Chains** and **Mid-Air Volley Spikes** deliver high-skill clip moments without enabling infinite cheese.

---

## 2. Directional Speed Envelopes & Hero Profiles

### Sector Geometry (Cosine-Blended, Zero Speed Cliffs)
Movement angle is evaluated via `dot = normalize(move_dir) · normalize(aim_dir)`:

| Sector | Dot Range | Angle From Aim | Stride Behavior |
| :--- | :---: | :---: | :--- |
| **FORWARD** | `dot >= 0.55` | `0° – 56.6°` | Base `1.00x`, ramping smoothly over **`0.65s`** unobstructed run (`vel >= 0.45 * base_spd`) up to hero **Gear-3 Momentum Stride** (`<= 1.14x`). Nose-grinding a wall (`hold >= 0.14s` and `vel < 0.35 * base_spd`) bleeds stride at `2.6/s`. |
| **STRAFE** | `-0.25 <= dot < 0.55` | `56.6° – 104.5°` | Uniform `0.91x` (`182.0 px/s`); gently bleeds Momentum Stride (`0.85/s`). |
| **BACKPEDAL** | `dot < -0.25` | `104.5° – 180°` | Uniform `0.78x` (`156.0 px/s`, hard floor `>= 0.74x`); bleeds stride (`2.20/s`). |

> **Continuity:** `speed_mult` uses C1 cosine transitions across `[-0.70 -> 0.00]` and `[0.10 -> 0.58]`, so sweeping the cursor never causes abrupt velocity cliffs. Existing 2-Gear takeoff (`0..0.14s` micro-step `0.66 -> 0.86`, `0.14..0.28s` sprint ramp `0.86 -> 1.00`) remains untouched underneath.

### Standardized Hero Speed Envelope (`AbilitySystem.gd` + `CombatFootsies.gd`)

All 4 heroes (`Torvald`, `Nyx`, `Vesper`, `Seraphina`) share the **exact same base move speed (`200.0 px/s`)** and **identical directional curve** so map jumps, traps, enemy chases, and future combo spacing balance uniformly across the entire cast:

| Hero (`hero_id`) | Base Speed | Backpedal (`mult` / `px/s`) | Strafe (`mult` / `px/s`) | Gear-3 Forward Max (`mult` / `px/s` / `tiles/s`) | Stutter-Step Gain (`Fwd Max / Back`) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **All 4 Heroes** (`crag_forge`, `night_veil`, `cinder_pact`, `rime_court`) | `200 px/s` | `0.78x` (`156.0 px/s`) | `0.91x` (`182.0 px/s`) | `1.10x` (`220.0 px/s` / `4.58 t/s`) | **+41.0%** |

### Universal Spacebar Momentum Jump (`CombatFootsies.BALANCE` + `RealTimeController.gd`)
All bespoke per-hero Spacebar dashes (`Ram Charge`, `Shadow Blink`, `Blast-Hop`, `Phase-Step`) are retired in favor of one standardized physical Jump:

| Parameter / Rule | Value | Design Intent |
| :--- | :---: | :--- |
| **Standing Jump** (`vel < 20 px/s`, no WASD) | `vel_z = 6.2`, `g = 29.0` (`~0.43s` airtime, `0.66 m` apex, `0 px` drift) | Pure vertical hop straight up; preserves hero facing. |
| **Momentum Jump** (moving / running) | `vel_z = 6.2..6.7`, `g = 29.0` (`~0.43–0.46s` airtime, `0.66–0.77 m` apex) | Carries live velocity with **zero free speed boost** (`~1.4 tiles` backpedal, `~1.8–2.1 tiles` Gear-3 forward sprint — clears 1-tile chasms cleanly). |
| **Air Control** | `air_steer_accel = 2.2`, capped `<= launch_speed` (`<= 48 px/s` from stand) | Subtle landing correction; cannot accelerate or air-dash mid-air. |
| **Floor Hazard Clearance** | `height_z > 0.14 m` | Physically jumps over floor fire, puddles, flood currents, pressure plates, and floor spikes. |
| **Anti-OP Combat Guardrails** | **0 i-frames**, no mid-air double-jump, no door-bash, no monster phase-through, sheer 2-tier cliffs (`z=0 -> z=2`) blocked | Bolts, melee swings, and blast waves still hit airborne heroes; ramps/stairs stay mandatory. |
| **Anti-Bunnyhop Guardrails** | `0.35s` grounded `jump_cd` (ticks only after touchdown) + `0.10s` `0.78x` landing settle | Repeated jumping is strictly slower than Gear-3 forward sprinting. |

### Enemy Chase Speed Reference (from `RealTimeController.gd`)
- `POWDER_BEARER`: `112 px/s` (`2.33 t/s`)
- `GOBLIN` / Standard Melee: `96 px/s` (`2.00 t/s`)
- `MARKSMAN` / `ARC_ZEALOT`: `78 px/s` (`1.63 t/s`)
- `SHIELD_WARDEN` / `FOUNDRY_BRUTE`: `72 px/s` (`1.50 t/s`)
- `BOSS`: `68 px/s` (`1.42 t/s`)

> **Takeaway:** Every hero backpedaling (`156.0 px/s`) outpaces every standard enemy on flat stone (`<= 112 px/s`), while Ice (`1.18x`), Oil (`0.86x`, slippery `accel = 6.5`), and Wet (`0.84x`) tiles shift kiting margins and footing stability meaningfully without breaking chasm spacing.

### Standardized Core Controls Across All 4 Heroes
- **Left-Click (`LMB`, instant on press — Hold-LMB removed):** Standardized across all 4 heroes as an immediate close-range weapon melee strike (`trigger_melee()`) sharing the unified melee cleave, projectile parry / `PERFECT PARRY!` chain, melee clash parry, `COUNTER!` / `PUNISH!`, and on-hit recovery cancel pipeline:
  - **Torvald (`crag_forge`):** Earthbreaker Maul (`2H` cleave + Batter Up!)
  - **Nyx (`night_veil`):** Twin Rime Dirks (rapid slash + `3x` Stealth/Flank/Air crits)
  - **Vesper (`cinder_pact`):** Brass Pressurized Bellows (heavy weapon melee swing; Bandolier vial-throwing removed, `[Q]` uses standard Hitman Slag Coin Lure)
  - **Seraphina (`rime_court`):** Chronos Spire Staff (close-range staff strike; ranged Kinetic Lance removed)
- **`[E]` Smart Interact & Universal Kick (`trigger_interact()` + `trigger_kick()`):** Hold-LMB and all 4 per-hero Hold-LMB overrides (`Titan Punt`, `Vault-Kick / Hook`, `Bellows Airblast`, `Hold-LMB Chronos Stasis`) are retired/paused. Pressing **`[E]`** uniformly handles context interactions (`Stairs`, `Shrines`, `Crown`, `Prisms`, `Wall Grates / Oil Pipes`, `Chandelier Winches`, quiet `Open/Close Door`, and `Overturn Brazier`) AND executes the standardized Universal Kick (`kick_cd = 0.38s`, `kick_force_mult = 1.00`) to kick **Boulders**, kick/overturn **Oil Casks** (lofted barrel toss that shatters into 3×3 Oil on impact / vaults 1-tile ravines), and kick **Enemies** along cursor aim (`COUNTER!`, `PUNISH!`, `VOLLEY SPIKE!`, `MOMENTUM KICK!`, `LEDGE TEETER`). Open doors behind/beside the player never steal `[E]` from an aimed enemy, boulder, or barrel.

### Cut-Plant Pivot & Momentum Transfer
- Triggered on 180° sprint reversal (`vel > 0.65 * base_spd`, `move_in · vel_dir < -0.45`):
  - Opens **`0.28s`** `cut_plant_window_t` for a **`PIVOT KICK!`** (`1.22x` impulse, `+1` force).
  - Opens **`0.15s`** pivot acceleration assist (`get_pivot_accel_mult()` smoothly tapers `1.12x -> 1.00x`, strictly `<= 1.12x`).
- Triggered on full forward stride (`momentum_stride >= 0.75`):
  - **`MOMENTUM KICK!`** (`1.18x – 1.20x` impulse, `+1` force).
- **Hard Rules:** Consuming either window resets stride/pivot charge and applies a **`1.20s` cooldown**. Momentum Transfer **never** bypasses `_is_immovable` or Boss knockback/poise gates.

---

## 3. Input Buffer, Hit-Confirm Cancels & SC2 Move-Cancel

| Mechanic | Window / Rule | Notes |
| :--- | :--- | :--- |
| **Input Buffer** | `0.115s` (`115 ms`) TTL | Ticks on `real_dt`; latest-wins single slot; drains on first legal frame after cooldown/hitstop. |
| **Hit-Confirm Cancel** | `0.22s` (`220 ms`) on `player_dt` | **ON-HIT ONLY** (pauses during hitstop; **whiffs NEVER open hit-cancel**). |
| **SC2 Move-Cancel** | `0.06s` delay -> `0.16s` active | Late-swing movement release for crisp hit-and-step kiting after connecting. |

### Hit-Confirm Cancel Matrix

| Source Verb (On-Hit) | `MELEE` | `KICK` | `JUMP` | `SPELL` | `BELT` |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **`MELEE`** | **NO** *(anti-spam)* | **YES** | **YES** | **YES** | **YES** |
| **`KICK`** | **NO** | **NO** | **YES** | **YES** | **YES** |
| **`PARRY`** | **YES** | **YES** | **YES** | **YES** | **YES** |

---

## 4. Frame States (`COUNTER!` / `PUNISH!`), Perfect Parry & Volley Spike

### Street Fighter Frame-State Evaluation

| Enemy `combat_phase` | Grade | Impulse Mult (Normal / Boss) | Bonus Dmg | Hitstop | Focus Refund | Armor Crack | Interrupt Windup? |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **`WINDUP`** | **`COUNTER`** | `1.28x` / `1.12x` *(also hyper-armor)* | `+1` (`+2` heavy melee) | `32 ms` | `+6.0` | `0.0s` | Normal: **YES** / Boss or Hyper-Armor: **NO** |
| **`RECOVERY`** *(not in DR)* | **`PUNISH`** | `1.42x` / `1.20x` | `+2` | `42 ms` | `+12.0` | **`3.5s`** (`-1` armor, floor `0`) | **YES** *(sets `punish_dr_until = now + 3.0s`)* |
| **`RECOVERY`** *(in 3.0s DR)* / **`IDLE`** / Props | *(neutral)* | `1.00x` | `0` | `0 ms` | `0.0` | `0.0s` | **NO** |

### Universal `PERFECT PARRY!` Escalating Chain (Projectiles & Melee Clash)
Chain timer decays after **`1.60s`** real-time quiet without a Perfect Parry.

| Chain Hit (`chain_count`) | Timing Window (`tti <=`) | Focus Gain | Instant Parry CD Reset? | Bolt Return Speed / Dmg | Hitstop |
| :---: | :---: | :---: | :---: | :---: | :---: |
| **1st** *(chain 0 -> 1)* | `0.115s` (`115 ms`) | `+14.0` | **YES** | `1.55x` / `1.50x` | `45 ms` |
| **2nd** *(chain 1 -> 2)* | `0.105s` (`105 ms`) | `+11.0` | **YES** | `1.55x` / `1.50x` | `45 ms` |
| **3rd** *(chain 2 -> 3)* | `0.095s` (`95 ms`) | `+8.0` | **YES** | `1.55x` / `1.50x` | `45 ms` |
| **4th** *(chain 3 -> 4)* | `0.088s` (`88 ms`) | `+6.0` | **YES** | `1.55x` / `1.50x` | `45 ms` |
| **5th** *(chain 4 -> 5)* | `0.088s` (`88 ms`) | `+5.0` | **YES** *(final reset)* | `1.55x` / `1.50x` | `45 ms` |
| **6th+** *(chain 5+ -> 6+)* | `0.088s` (`88 ms`) | `+5.0` | **NO** *(normal CD until 1.6s quiet)* | `1.55x` / `1.50x` | `45 ms` |

### Mid-Air `VOLLEY SPIKE!` Billiard Redirection
- **Eligibility:** Movable target (`hp > 0`, not immovable prop) with `volley_spike_count < 2` AND (`vel.length() >= 95 px/s` OR `is_rolling` OR `height_z > 0.14` OR `elev_jump_z > 4.0`). Static terrace `visual_elev_y` is intentionally ignored so stationary foes on `z=2` High Dais terraces never false-trigger spikes.
- **Output:** Redirects along `aim_dir` at `clamp(max(460, cur_spd * 1.30), 460, 680) px/s`, `force_level = 5`, `hitstop = 42 ms`, `focus_gain = +8.0`.
- **Reset Rule:** `volley_spike_count` clears back to `0` only after the body remains grounded and slower than **`35 px/s`** for **`0.35s`**.

---

## 5. Anti-Exploit Guardrails Summary

| Guardrail | Hard Limit | Exploit Prevented | `CombatFootsies.BALANCE` Key(s) |
| :--- | :---: | :--- | :--- |
| Global Forward Speed Ceiling | `<= 1.14x` | Breaking trap timings, chasm jump gaps, & patrol sync | `momentum_stride_cap` |
| Global Backpedal Floor | `>= 0.74x` | Casual players feeling sluggish when retreating | `backpedal_floor` |
| Pivot Accel Cap | `<= 1.12x` for `0.15s` | Micro-wiggle speed exploits | `pivot_accel_cap`, `pivot_accel_sec` |
| Momentum Kick Cooldown | `1.20s` | Back-to-back super-kick spam | `momentum_transfer_cd_sec` |
| On-Hit Cancel Anti-Spam | Whiff blocked; `MELEE -> MELEE` blocked | Infinite melee mash & whiff-cancel invulnerability | `hit_cancel_window_sec` |
| Punish Diminishing Returns | `3.0s` per enemy | Infinite whiff-punish stun/launch loops | `punish_dr_sec` |
| Boss / Hyper-Armor Poise | Counter `1.12x` (no interrupt); Punish `1.20x` | Stunlocking bosses mid-attack or trivially ringing them out | `counter_boss_impulse_mult`, `punish_boss_impulse_mult` |
| Perfect Parry Chain Cap | Max `5` CD resets per `1.6s` chain | Infinite turret-bolt Focus/CD farming | `parry_max_cd_resets`, `parry_chain_decay_sec`, `parry_focus_taper` |
| Volley Spike Anti-Pinball Cap | Max `2` spikes / flight; `<= 680 px/s` | Infinite wall-bounce pinball cheese & wall tunneling | `volley_max_chains`, `volley_speed_max`, `volley_rest_speed_max`, `volley_rest_sec` |

---

## 6. Map, Boss & Accident Challenge Authoring Guidelines

### Corridor Widths & Arena Runways (`1 tile = 48 px`)
- **2-Tile Chokes (`96 px`):** Tactical high-tension hallways. Players can sidestep a single melee windup or Perfect Parry bolts, but cannot freely orbit-kite at full Gear-3 stride. Ideal for Shield-Warden blocks and door-kick ambushes.
- **3-Tile Standard Lanes (`144 px`):** Sweet spot for SC2 stutter-stepping, bait-and-punish footsies, and 180° Cut-Plant pivots without scraping walls (which bleed Momentum Stride).
- **Open Chambers / Boss Arenas (`>= 7×7` tiles, `336×336 px`):** Reaching full Gear-3 Momentum Stride (`0.65s`) requires ~`120–160 px` (**2.5–3.3 tiles**) of unobstructed forward run. Design boss arenas with at least 4-tile perimeter lanes broken by pillars/hazards so Momentum Kicks are earned, not free.

### Chasm Rims & Accident Challenge Spacing
- **Player Rim Safety:** Keep walkable ledges beside chasms at least **2 tiles (`96 px`)** wide so Gear-3 sprint (`<= 1.14x`) and Cut-Plant turns never accidentally overshoot into a pit.
- **Hazard / Ring-Out Distances:**
  - Standard Kick (`~480 px/s`): reliable **2–3 tile** shove on light/medium foes.
  - **Momentum / Pivot Kick (`1.18–1.22x`)** or **`COUNTER!` (`1.28x`)**: **3–4 tile** shove — great for clearing a gap to a brazier, oil pool, or weak ledge.
  - **`PUNISH!` Kick (`1.42x`)** or **`VOLLEY SPIKE!` (`460–680 px/s`)**: **4–6 tile** launch — place signature Accident Challenge targets (chasms, crumbling pillars, spiked masonry, oil casks) **3–5 tiles** behind guard engagement anchors so skilled Punishes and 2-chain Volley Spikes score cinematic bank-shots without making casual kicks auto-clear rooms.

### Enemy Windup & Recovery Frame Authoring (`0.42–0.58s`)

| Enemy Archetype | Current Windup (`RealTimeController.gd`) | Recommended Whiff `RECOVERY` | Boss / Poise Design Notes |
| :--- | :---: | :---: | :--- |
| **Goblin / Powder-Bearer** (`MELEE`) | `0.56s` | `0.42–0.46s` | Snappy bait-and-punish; light mass rewards Volley Spikes. |
| **Shield-Warden** (`SHIELD_BASH`) | `0.70s` | `0.50–0.54s` | Bait bash whiff -> side-step `PUNISH!` applies `3.5s` Armor Crack. |
| **Marksman** (`MARKSMAN_SHOT`) | `0.72s` | `0.46–0.50s` | Stagger multi-marksman salvos by `0.25–0.45s` for `2–4x` Perfect Parry chains; never force `> 5` continuous rapid bolts without a `>= 1.6s` reload pause. |
| **Arc Zealot** (`ZEALOT_ARC` / `PYRE`) | `0.96s` | `0.50–0.54s` | Long windup rewards `COUNTER!` interrupts or `1.55x` Perfect Parry return bolts. |
| **Foundry Brute** (`BRUTE_CHARGE`) | `1.10s` (`8.5t` danger lane) | `1.15s` (whiff) / `1.60s` Stun + `5.0s` Armor Crack (wall crash) | Full Matador Bull-Charge (`600 px/s × 0.72s`, `~8–9` tiles): gores player (`16/18` dmg + `520 px/s` launch), breaches `CRACKED_WALL` at `0.70x` speed, topples pillars, shatters oil casks, steamrolls allies (`-8`), plunges straight off chasms/bridges (`🐂 BULL-DROP!`), or crashes into solid stone for `1.60s` knockdown + `5.0s` Armor Crack! |
| **Bosses** (`archetype = "BOSS"` / `is_boss = true`) | `0.75–1.05s` | `0.54–0.58s` (`0.65s` after Perfect Clash) | Bosses resist `COUNTER!` windup interrupts (`1.12x` impulse) so players must respect telegraphs, then cash in on clean `PUNISH!` (`1.20x`, Armor Crack, `3.0s` DR) and `PERFECT CLASH!` staggers. |

---

## 7. Tactical Elevation, Surface Footing, Matador Bull-Charge & Waterfall Flume Catch

### Explicit High-Ground Attack Advantage (`RealTimeController.get_high_ground_modifiers`)
Applied symmetrically across **Player Melee**, **Player & Enemy Projectiles** (`src_elev` stamped at launch/parry), **Running Kicks**, **Gale Cone**, and **Enemy Melee / Shield Bash / Bull-Charge** (while preserving flat-ground Depth-1 caps):

| Elevation Delta (`attacker - defender`) | Damage Mult | Knockback Mult | Callout / HUD Readout |
| :---: | :---: | :---: | :--- |
| `<= 0` (Flat / Low Ground) | `1.00x` | `1.00x` | *(none)* |
| `+1` Tier | **`1.25x`** | **`1.20x`** | `▲ HIGH GROUND +25%` (gold popup + HUD pill when aiming at a lower foe within `8.0` tiles with LOS) |
| `+2+` Tiers | **`1.50x`** | **`1.20x`** | `▲▲ PLUNGE +50%` (bright amber popup + HUD pill) |

### Progressive Surface Footing Penalties (`RealTimeController.get_footing_modifiers`)
Airborne entities (`height_z > 0.14`) and entities standing on Moving Platforms (`platform_id != ""`) always count as **`SOLID`** footing.

| Grounded Surface | Grade | Move Speed / Accel | Atk & Kick Mult | Knockback Taken | Damage Taken | Recovery / CD Mult | Attack / Kick Slip Recoil | HUD Badge |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **Dry Stone / Platform** | `SOLID` | `1.00x` / `14.5–20.0` | `1.00x` | `1.00x` | `1.00x` | `1.00x` | `0 px/s` | *(hidden)* |
| **Water (`WET`)** | `WET` | `0.84x` / standard | `0.85x` | `1.15x` | `1.00x` | `1.10x` | `0 px/s` | `💧 HEAVY FOOTING (-15%)` |
| **Oil (`OIL`)** | `OIL` | `0.86x` / `6.5` *(slick)* | `0.75x` | `1.35x` | `1.15x` *(OFF-BALANCE!)* | `1.20x` | `55 px/s` | `🛢 POOR FOOTING (-25%)` |
| **Ice (`ICE`, Standard)** | `ICE` | `1.18x` / `2.6` *(glide)* | `0.65x` | `1.60x` | `1.25x` *(NO TRACTION!)* | `1.30x` | `125 px/s` | `🧊 NO TRACTION (-35%)` |
| **Ice (`ICE`, Torvald Cleats)** | `ICE_CLEATED` | `1.18x` / standard | `0.825x` | `1.30x` | `1.12x` *(NO TRACTION!)* | `1.15x` | `45 px/s` | `🧊 CLEATED ICE (-17%)` |

### Reworked Matador Foundry Brute Bull-Charge (`RealTimeController.gd`)
- **Initiation:** `FOUNDRY_BRUTE` triggers `BRUTE_CHARGE` (`1.10s` windup, wide `8.5`-tile `408 px` danger corridor telegraph in both 2D & 3D) when player is `1.5–8.5` tiles away with clear LOS and no chasm directly between them.
- **Locomotive Drive:** Launches at `600 px/s` for `0.72s` (`~8–9` tiles, drag `0.45`, `kinetic_force = 6`, `attack_cd = 2.60s`), bypassing chasm ledge-teetering (`bypass_teeter = true`) so baited charges plunge straight into chasms or collapse wooden bridges (`🐂 BULL-DROP!`).
- **Impacts:**
  - **Player Gore (`height_z <= 0.60`, `elev_diff <= 1`):** `16` (`Depth 1`) / `18` (`Depth 2+`) base dmg (`* hg_mult * dmg_taken_mult`), `520 px/s` launch (`* kb_taken_mult`), `55 ms` hitstop (`🐂 GORE CHARGE!`).
  - **Cracked Wall (`CRACKED_WALL`):** Breaches immediately (`🐂 WALL BREACH!`) and continues charging at `0.70x` speed.
  - **Solid Wall / Cliff / Closed Door / Gate:** Ends charge in **`💫 WALL CRASH STUN!`** (`1.60s` knockdown + `1.60s` recovery + `5.0s` Armor Crack + `+16` Focus).
  - **Allies & Props:** Topples `CRUMBLING_PILLAR`, shatters `OIL_CASK`, tips `BRAZIER`, and steamrolls fellow monsters (`🐂 STEAMROLLED -8!` + heavy knockback + `friendly_fire` challenge) without stopping.
  - **Whiff Finish (`charge_timer <= 0`):** Transitions to `1.15s` `RECOVERY` (`😮‍💨 WINDED!`) for guaranteed `PUNISH!` follow-ups.

### Slow Endless Aqueduct Waterfall & Flash `[E]` Hidden-Grotto Catch
- **Continuous Stately Flow:** Opened `WATER_GRATE` hazards stay `continuous_flow = true`, gently topping up their origin tile to `target_vol = 3` every **`1.65s`** so the natural `0.85s` gravity heartbeat cascades smoothly across all 3 tiers (`z=4 -> z=2 -> z=0`), quenching `CASTING_BED`s and flooding `SHOCK_COIL`s without double-pumping spread.
- **Full 3-Tier Plunge & Flash `[E]` Catch:** Jumping into active waterfall `entry_tiles` (`(16,3..8)`) or stepping off the spillway crest (`(16,8)`) launches a `1.95s` (`sim_dt`-scaled, so holding `Shift` `0.2x` Focus slows the plunge cleanly!) straight-down plunge to the `z=0` Quench Vault (`(16,21)`, wet boots, 0 fall damage).
  - Between `u = [0.34, 0.64]` (`~0.58s` real-time, `~2.7s` in Focus), a gold-cyan 3D catch glint and HUD banner flash **`⚡ [E] CATCH GROTTO LEDGE!`**.
  - Pressing `[E]` calls `divert_flume_to_secret()`, splicing a `0.65s` arc into the Hidden Saboteur's Grotto (`(20,15)`), refunding **`+16.0` Focus**, and landing safely behind the waterfall!
  - Double-duty kicked props/guards ride straight down from `entry_tiles` to `(16,21)`, or directly east into the Hidden Grotto `(20,15)` from `side_entry_tiles` (`(16,15)`, `(17,15)`).
