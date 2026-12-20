# Combat Strikes & Kinetic Mechanics Reference (Phase 1 — Torvald)

All numbers below come directly from [CombatMath.gd](file:///C:/Users/mcfar/.gemini/antigravity/scratch/kinetic-crucible-godot/scripts/CombatMath.gd), [CombatFootsies.gd](file:///C:/Users/mcfar/.gemini/antigravity/scratch/kinetic-crucible-godot/scripts/CombatFootsies.gd), [AbilitySystem.gd](file:///C:/Users/mcfar/.gemini/antigravity/scratch/kinetic-crucible-godot/scripts/AbilitySystem.gd), [ProgressionSystem.gd](file:///C:/Users/mcfar/.gemini/antigravity/scratch/kinetic-crucible-godot/scripts/ProgressionSystem.gd), and [RealTimeController.gd](file:///C:/Users/mcfar/.gemini/antigravity/scratch/kinetic-crucible-godot/scripts/RealTimeController.gd).

---

## 1. Master Strike & Defense Comparison (Torvald, Depth 1 Pure Steel)

*Torvald baseline: `2d6` Earthbreaker Maul, `STR 6`, `melee_dmg_bonus = +4`, `melee_reach = 96 px`, `melee_cd = 0.42 s`, `melee_knockback = 270 px/s`, `backstab_mult = 1.6×`, `inertia_cap = 100`, `inertia_mass_mult = 1.35`, `2d5` Plate + `1d3` Greaves.*

| Action / Strike | Input & Hold Window | Reach & Lunge | Damage Formula *(Zero RNG Misses)* | Crit Rule | Poise Damage | Knockback & Force | Cooldown / Mobility | Shield / Wall Break | Inertia Interaction | Visual & Audio Telegraph |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Light Cleave** | `LMB` tap (`< 0.16 s`) | `96 px`, no lunge | `1.0×` (`2d6 + STR + 4 + Inertia`) | Skill Crits (`100%`, `1.6×`, min `10`) or Lucky Crit (`8%–28%`, `1.45×`) | `6.0 × Inertia` *(+3 Spark proc)* | `270 px/s × Inertia` · Force `3` *(+1–2 Inertia)* | `0.42 s` CD · full stride | Blocked by frontal `Shield-Warden` | Consumes Inertia `>= 30%` on swing | Alternating horizontal sweeps (`Torvald_2H_Cleave` / `Reverse`) + horizontal slash ribbon |
| **Standard Heavy** | `LMB` hold (`0.16–0.41 s` or `> 0.62 s`) | `108 px` (`+12`) + `24 px` lunge | `1.28×` (`2d6 + STR + 4 + Inertia`) | Lucky Crit (`8%–28%`, `1.45×`) or active Skill Crit | `14.0 × Inertia` *(+3 Spark proc)* | `356 px/s` (`1.32×`) `× Inertia` | `0.54 s` CD (`1.28×`) · `0.68×` charge walk | **Cracks `Shield-Warden` guard** (`-2` armor, `4.0 s`) | Consumes Inertia `>= 30%` on swing | Coiled `HEAVY_CHARGE` wind-up + shrinking amber ring -> overhead `Torvald_2H_Slam`, vertical orange cleavage arc & `2.15 m` ground shock-ring |
| **Sweet-Spot Heavy** | `LMB` hold & release (`0.42–0.62 s`) | `116 px` (`+20`) + `34 px` lunge | `1.55×` (`2d6 + STR + 4 + Inertia`) | **`100%` Guaranteed Skill Crit (`1.6×`, min `10`)** | `22.0 × Inertia` *(+3 Spark proc)* | `427 px/s` (`1.58×`) `× Inertia` | `0.48 s` CD (`1.15×`) · `0.68×` charge walk | **Cracks `Shield-Warden` guard** (`-2` armor, `4.0 s`) + heavy wall/pillar impact | Consumes Inertia `>= 30%` on swing | Blazing **solar-gold glint + chime** at `0.42 s`, pulsing gold aim line -> overhead `Torvald_2H_Slam`, vertical gold arc & `2.85 m` crater ring |
| **Inertia-Charged Bonus** *(Stacks on Light, Heavy, or Active)* | Built via movement/parry; auto-consumed at **`>= 30%`** | Same as strike | Ready (`30–64%`): `+2..+3` dmg · Super (`65–100%`): **`+4..+5` dmg** | Adds `+8% × frac` to Lucky Crit & `+10% × frac` to Spark proc | `1.25× → 1.85×` Poise mult | `1.18× → 1.48×` KB *(× mass)* · **`+1` / `+2` Force** | Zero extra CD | Higher Force slams foes harder into walls/pillars | Zeroes Inertia on discharge | Amber ring (`>= 30%`), **double gold/amber ring + glint + dash trails** (`>= 65%`), burst wave ring + trail on discharge |
| **Titan Kick** | `[E]` (smart interact / kick) | Close front cone | Env/collision/wall-slam & Momentum kick scaling | Triggers `COUNTER!` / `PUNISH!` frame states | High stagger on clash/slam | `STR 6` (`1.24×` base) + run-up + Inertia | `0.38 s` CD | Breaks doors, tips braziers, launches casks/boulders | Triggers `MOMENTUM` / `PIVOT` transfer + discharge VFX | Heavy 2H-grip boot (`Torvald_2H_Punt`) + shock-cone |
| **Iron Guard / Brace** | `RMB` hold (after `0.16 s`) | Frontal arc | Incoming Amber dmg: **`50%` post-armor chip** (`0` if `<= 2`) | N/A | N/A | Knockback anchored (`×0.35`) | `0.65×` braced walk | **Shattered by Red Unblockables** (`0.35 s` lockout) | **0 Inertia gain** & `1.5×` faster decay while holding | Braced stance; zero-cost defensive anchor |
| **Timed Parry-Clash** | `RMB` tap (`0.16 s` window, `+0.04 s` w/ *Taunt & Brace*) | Frontal Amber melee & projectiles | **`0` damage taken** | Next strike gets **`100%` Parry Riposte Crit** | **`18.0` Poise dmg** *(staggers melee instantly)* | Deflects bolts at `1.55×` speed / `1.50×` dmg | `0.28 s` anti-mash `parry_cd` | **Cannot parry Red Unblockables** (`GUARD BROKEN!`) | **Spikes `+55` Physical Inertia Burst!** | `PERFECT PARRY!` burst, hitstop, chime & golden ring |

### Bounded RNG Details (`CombatMath.gd`)
- **Zero real-time melee misses:** Every connected strike always hits (`hit = true`).
- **Bell-curve dice:** `2d6` averages `7.0` (`±15–20%` spread); armor mitigation sums `2d5 + 1d3` scaled by `0.35×` (`floor`, clamped so unguarded hits still deal `>= 1`).
- **Guaranteed Skill Crits (`100%`):** `SWEET-SPOT HEAVY`, `PARRY RIPOSTE`, `PUNISH CRIT` (on `STAGGERED` foes), `BACKSTAB` (unwary/smoke), `FLANK CRIT`, and `AIR EXECUTION`.
- **Lucky Crit (only when not already a Skill Crit):** `clamp(8% + 1.5% × DEX + 8% × inertia_frac + 2% × crit_red, 8%, 28%)` -> **`1.45×`** damage.
- **Stagger-Spark / Armor-Dent Proc:** `clamp(12% + 10% × inertia_frac, 12%, 22%)` -> **`+2` bonus damage, `+3` Poise damage, and `1` temp armor shred (`3.5 s`)**.

---

## 2. Pros, Cons & When to Use Each Strike

### Light Cleave (`LMB` Tap)
- **Pros:** Fastest recovery (`0.42 s`), full walking speed, zero commitment drag on hit-confirm, safe for finishing low-HP foes, parrying bolts, or keeping combos moving.
- **Cons:** Lowest damage (`1.0×`) and Poise (`6.0`); bounces off frontal `Shield-Warden` shields; accidentally wastes a high Inertia bar if you meant to save it for a Heavy or Active.
- **Best for:** Chasing down goblins, finishing `STAGGERED` foes quickly, interrupting fast Amber swings, and clearing barrels/pillars without slowing down.

### Standard Heavy (`LMB` Hold `0.16–0.41 s` or `> 0.62 s`)
- **Pros:** Cracks `Shield-Warden` frontal guard cleanly, strong Poise (`14.0`), `1.28×` damage, forward lunge (`24 px`), unmistakable overhead slam.
- **Cons:** Slower walk (`0.68×`) during charge and longer recovery (`0.54 s`) than Light Cleave; no automatic Skill Crit if you miss the Sweet-Spot.
- **Best for:** Opening up shielded foes safely when timing pressure makes hitting the exact `0.42–0.62 s` window risky.

### Sweet-Spot Heavy (`LMB` Hold & Release `0.42–0.62 s`)
- **Pros:** Highest raw strike payoff (`1.55× × 1.6× = ~2.48×` effective damage, guaranteed Skill Crit min `10`), **`22.0` Poise break** (staggers nearly every standard enemy outright!), longest reach (`116 px`) and lunge (`34 px`), **shorter recovery (`0.48 s`) than overheld Standard Heavy**.
- **Cons:** Tight `200 ms` release window; holding too long drops back to Standard Heavy; `0.68×` charge speed exposes you to Red Unblockables if mis-spaced.
- **Best for:** Punishing `STAGGERED` or recovering enemies, deleting `Shield-Warden` fronts, or cashing in a Supercharged (`65%+`) Physical Inertia Burst.

### Iron Guard (`RMB` Hold) vs. Timed Parry-Clash (`RMB` Tap)
- **Guard Pros / Cons:** Safe emergency mitigation against Amber hits and knockback; **cannot** build Inertia, slows movement (`0.65×`), takes chip on big blows, and loses badly to Red Unblockables.
- **Parry Pros / Cons:** Massive reward (`0` dmg, `+55` Inertia, instant `18` Poise stagger, `100%` Riposte Crit window); `0.28 s` anti-mash cooldown punishes button spamming, and Red Unblockables still break you.

---

## 3. Universal Physical Inertia Burst Rules

| Trigger | Inertia Gain | Notes |
| :--- | :--- | :--- |
| **Idle, Wall-Grinding (`< 0.45×` speed), Backpedaling, or Guarding** | **`0`** | Strictly anti-cheese (zero jogging-in-circles charge) |
| **Unobstructed Forward Sprint** (after `0.35 s` run-up) | `+68 / s` | Requires `dot >= 0.55` and realized speed `>= 45%` |
| **Ice Slide** (`>= 55%` speed) | `+85 / s` | Fast kinetic buildup across frozen runways |
| **Downhill Movement** (`>= 45%` speed) | `+48 / s` | Rewards high-ground-to-low-ground dives |
| **Jump Takeoff (`Space`)** | **`+22`** | Mass-scaled (`×1.05` on Torvald) |
| **High-Ground Drop / Apex Landing** | **`+45`** | Rewards vertical play |
| **Wall / Pillar Slam** | **`+30`** | Rewards billiards & destruction |
| **Timed Parry-Clash (`RMB` Tap)** | **`+55`** | Instant battle-tempo reversal |

- **Carry grace & decay:** Holds for `0.55 s` (`0.65 s` on burst triggers), then decays at `95 / s` (`1.5×` faster while holding Guard).
- **Hero Mass Scaling (`inertia_cap` / `inertia_mass_mult`):** Torvald `100 / 1.35×` · Vesper `80 / 1.05×` · Nyx `70 / 0.90×` · Seraphina `65 / 0.85×`.

---

## 4. Torvald's 4 Physical Actives & 8 Branching Morphs *(Max 3 Active Slots)*

All 4 run on clean tactical cooldowns and **consume Physical Inertia (`>= 30%`)** to supercharge radius/force/Poise/damage (firing the 3D golden burst ring + trail!).

| Active (`[1–3]` Direct-Cast) | Base CD | Base Effect | Branch A Morph | Branch B Morph |
| :--- | :--- | :--- | :--- | :--- |
| **Seismic Stomp** (`h_torv_stomp`) | `3.0 s` | `360°` shockwave (`2.6` tiles), pops foes airborne, breaches Cracked Walls, topples Pillars, `18–26` Poise dmg | **Shatter-Quake:** `+40%` radius, drops shields, `-3` temp armor crack (`5 s`), applies **`brittle_turns >= 3`** | **Aftershock Ring:** Delayed `0.65 s` second tremor pulling staggered foes inward with double Poise hit |
| **Iron Chain-Yank** (`h_torv_chain`) | `3.2 s` | `7`-tile iron hook-chain pulls foe/cask/boulder into Maul range, breaks Guard, `14–20` Poise dmg | **Twin-Shackle:** Links & collides 2 nearby targets for slam damage + `+3` XP | **Anchor-Reel:** Auto-staggers armored foes on arrival; missing onto a wall/pillar vaults Torvald forward |
| **Bull-Charge Ram** (`h_torv_ram`) | `3.6 s` | `0.34 s` armored rush (`430–520 px/s`), Unflinching Poise, pins & slams foes, snaps barred doors | **Battering Ram:** `520 px/s` knockback, `24` Poise dmg, breaches Cracked Walls & topples Pillars on contact | **Juggernaut Cleave:** Wider `64 px` sweep drags clusters together & primes `+4` dmg on next Maul swing |
| **Siege Warcry** (`h_torv_warcry`) | `4.5 s` | Shock cone interrupts windups, taunts foes, grants `+4` Ward & `+25` Inertia spark (if empty) | **Taunt & Brace:** `+8` Ward, **`+40 ms` Parry window for `4.0 s`**, full-radius aggro pull | **Concussive Bellow:** `5.5`-tile cone pushes foes back (`18` Poise dmg) & rattles Chandeliers |
