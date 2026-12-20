---
name: kinetic-crucible-gameplay
description: >-
  Use this skill whenever editing, tuning, extending, or testing Kinetic
  Crucible combat math, Pure-Steel progression, Inertia bursts, Poise/Stagger,
  Heavy/Light strike silhouettes, Level-Up UI, Dojo drills, Save/Load run
  state, or the continuous scroll-zoom Heroic Over-the-Shoulder (OTS) 3D camera.
---

# Kinetic Crucible Gameplay & Camera Runbook

Pair with `kinetic-crucible-visuals` and global `godot-aaa-visuals` (`references/ots_camera_and_combat_vfx.md`) when modifying 3D combat VFX, telegraphs, or camera shaders.

## 1. Combat Math, Pure-Steel Progression & Inertia Architecture
- **`scripts/CombatMath.gd`:** Zero real-time misses (`hit = true`); bell-curve `heroes.json` weapon/armor dice (`2d6` Maul, `2d5` Plate + `1d3` Greaves); `100%` guaranteed Skill Crits (`SWEET-SPOT`, `PARRY RIPOSTE`, `PUNISH`, `AIR`, `BACKSTAB`, `FLANK`); bounded `8%..28%` Lucky Crit (`1.45×`); `12%..22%` Stagger-Spark / armor-dent procs.
- **`scripts/ProgressionSystem.gd`:** `XP_THRESHOLDS`, Torvald per-level gains (`+5 max_hp`, even `+1 str`, odd `+5 inertia_cap_bonus`), `TORVALD_ACTIVE_CAP = 3`, `4` physical actives + `8` branching morphs (`h_torv_stomp` [`stomp_shatter`/`stomp_aftershock`], `h_torv_chain` [`chain_shackle`/`chain_anchor`], `h_torv_ram` [`ram_battering`/`ram_cleave`], `h_torv_warcry` [`warcry_brace`/`warcry_bellow`]), `5` unlockable Martial Combos, and balanced 3-card Level-Up drafts.
- **`scripts/AbilitySystem.gd`:** Pure-Steel Depth-1 Torvald (`[]` spells, `[]` belt, `active_cap = 3`, zero cross-class/elemental drafts); legacy aliases (`h_torv_1/2 → h_torv_stomp`, `h_torv_3/4/h_bram_1/h_lyra_2/h_sera_4 → h_torv_chain`); mass-scaled `inertia_cap` / `inertia_mass_mult` across all 4 heroes.
- **`scripts/CombatFootsies.gd`:** Unified **Universal Physical Inertia Bursts** — `0` gain while idle/guarding/wall-grinding/backpedaling; bursts from unobstructed sprint (`> 0.35 s`), jump takeoff (`+22`), downhill/ice slides, high-ground drop (`+45`), wall/pillar slam (`+30`), and Timed Parry (`+55`); discharged via `consume_physical_inertia()` on Light Cleave, Heavy Slam, Kick, and actives.
- **`scripts/RealTimeController.gd`:** `LMB` tap Cleave vs. hold Charged Heavy (`0.16 s` charge, `0.42–0.62 s` Sweet-Spot glint/chime/rising `_charge_coil` loop); `RMB` Guard (`50%` Amber chip, `0` Inertia) & `0.16 s` Timed Parry-Clash (`0` dmg, `+55` Inertia, `18` Poise stagger, `0.28 s` anti-mash `parry_cd`); `1–8` direct-cast; Enemy Poise/Stagger (`10/16/22/28/40`, boss `3.5 s` DR); `HEAVY_SLAM` Red Unblockable; `stomp_shatter` real `brittle_turns >= 3`; zero `SceneTreeTimer`s.
- **Player-facing reference:** `docs/COMBAT_STRIKES_REFERENCE.md` (strike comparison table, pros/cons, Inertia rules, RNG breakdown, 4 actives / 8 morphs).

## 2. 3D Combat Visuals & UI Contracts
- **`scripts/CharacterRig3D.gd`:** Light Cleaves (`play_attack`) alternate horizontal `Torvald_2H_Cleave`/`Reverse`; `play_heavy_attack()` drives overhead `Torvald_2H_Slam` and coiled `HEAVY_CHARGE` wind-up (`0.55×` speed).
- **`scripts/HeroApexSystem.gd` (preserve pure LF!):** Calls `rt.append_combat_indicators(_indicators_buf)` into pooled `ApexRing3D`/`ApexLine3D`.
- **`scripts/Diorama3DRenderer.gd`:** Lazy pooled 3D Amber/Red windup telegraphs (`ATTACK_TELE_POOL_CAP = 6`, `0` extra `OmniLight3D`s, `layers = 2`), `spawn_heavy_slam_3d()` (`90°`-rolled vertical crescent + `inner_radius = 0.90` shockwave ring), `spawn_inertia_discharge_3d()`, and `_apex_ring_mesh.inner_radius = 0.90` (separated concentric radii keep `bw98 <= 0.05%`).
- **`scripts/UIController.gd`:** `INERTIA %d%%`, `Lv %d` header, glowing `▲ LEVEL UP! (+N) [U]` pill, non-duplicate Depth-1 hotbar hints, Morph pips, `38×3 px` amber `poise_fill` under enemy HP bars (`Main.gd`), and centered `748×316` 3-card Level-Up modal using framed `IconBank` PNGs (zero Windows cartoon emojis, zero edge-panel overlap).

## 3. Continuous Scroll-Zoom → Heroic OTS 3D Contracts (`30am-1`)
- **`scripts/Main.gd`:** `GAMEPLAY_ZOOM_MIN = 1.12`, `GAMEPLAY_ZOOM_DEFAULT = 1.48`, `GAMEPLAY_ZOOM_PRECISION_CAP = 1.96`, `GAMEPLAY_ZOOM_MAX = 2.65`, `GAMEPLAY_ZOOM_PRESETS := [1.16, 1.48, 1.84, 2.55]` (`TACTICAL → BALANCED → PRECISION → HEROIC OTS`), Band-3 wheel step `0.12` (`0.10` below `1.96`), `get_zoom_precision_factor()` normalized against `GAMEPLAY_ZOOM_PRECISION_CAP` (holds `1.0` across `1.96..2.65`).
- **`scripts/Diorama3DRenderer.gd`:** `CAM_OTS_DIST_M = 5.80`, `CAM_OTS_PITCH_DEG = 21.0`, `CAM_OTS_FOV_DEG = 46.0`, `CAM_OTS_FOCUS_Y_ADD = 1.38`, `CAM_OTS_SHOULDER_MAX_M = 0.42` (zeroed when `reduced_motion_enabled == true`), Band-3 lookahead taper (`X × 0.45`, `+Z × 0.35`), negative modifier taper (`×0.25`), `_cam_base_fov_deg` composed additively with `ACT3_BREATH`, gameplay `cam_pos_3d.y >= hero_ground_y + 2.55 m` (overlook guard uses `hero_ground_y`), dynamic `cutaway_rz` (`6.4 → 7.4 m`), and horizon-safe `screen_to_sim_world()` (`dir.y < -0.025`, `t <= 65 m`, fallback `0.1 < tf <= 48 m`, forward `8.5 * TILE_3D`).
- **Cutaway shaders (`> 2.2 m` guard):** `shaders/diorama_3d_world_wall.gdshader` and `shaders/diorama_3d_vault_arch.gdshader` preserve the exact `CAMERA_POSITION_WORLD.y - hero_world_pos.y` check (`28w`) with threshold `> 2.2` so Heroic OTS peels cleanly while `_portrait_bg_cam` (`+1.56 m`) keeps solid walls.

## 4. Save/Load, Dojo Drills & Verification Checklist
- **Save/Load (`30ao-6`):** Preserve empty Level-1 `active_spell_ids: []` (do not refill starter spells on load) and round-trip `unlocked_combos`, `ability_morphs`, and `inertia_cap_bonus`.
- **Dojo (`scripts/HeroDrillLibrary.gd`, preserve pure LF!):** Audit practice-dummy HP whenever weapon dice or skill-crit multipliers change (e.g., `cd_torv1_punt = 96` so `combo_torv_1` / `30x-5` completes reliably under `2d6` + `elem_fire`).
- **Verification before release:** Run `tests/headless_suite.gd` (**`477` assertions** at `e036776`, incl. `28w`, `30x-5`, `30am-1`, `30ao-1..6`, `30ap-1..3`), live 5-frame Vulkan boot (`exit 0`, `0` shader/script errors), and live `1280×720` captures in **both Ch. I Abbey and Ch. V Foundry** (`MI <= 290`, `HUD_OFF dc <= 214`, `bw98 <= 0.05%`, `world_OmniLight3D <= 10`). Note: if `30aj-2`, `30y-4`, or `30z-3` wall-clock timers flake on a throttled CPU, re-run on idle CPU rather than loosening thresholds.
