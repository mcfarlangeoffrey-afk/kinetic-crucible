---
name: kinetic-crucible-maps
description: >-
  Use this skill whenever editing, rebuilding, generating, scoring, or
  verifying curated maps, Map Maker tools, or Rubric v6.0 inside the Kinetic
  Crucible repository.
---

# Kinetic Crucible Map Maker & Rubric v6.0 Runbook

Pair this with the global `godot-aaa-maps` skill for general tactical map design, rubric principles, and adversarial QA methodology.

## 1. Core Files & Offline Tools (`tools/` is gitignored)
- **Schema & rubric:** `scripts/MapSchema.gd` (`RUBRIC_VERSION := "6.0"`, serialization, `continuous_flow`, `sim_verified_hash`, `compute_blueprint_hash`, `compile_to_floor_gen`, `build_grand_foundry_doc()`), `scripts/MapRubricV5.gd` (`class_name MapRubricV5`, **zero** preload of `MapSchema.gd` to avoid circular dependencies).
- **Map Maker studio:** `scripts/MapMakerController.gd` (3-tier fast rebuild, Clear-Check), `scripts/MapMakerUI.gd` (8 tabs; keep playtest `top_bar` `30r-1`/`30v-1` untouched), `scripts/MapMakerOverlays.gd`, `scripts/MapMakerStamps.gd` (12 built-ins), `scripts/MapMakerAutoTools.gd` (`21` deterministic `[Fix]` IDs), `scripts/MapMakerGenerator.gd` (Best-of-4 draft builder).
- **Curated maps (`data/maps/`):**
  - `crucible_foundry_grand_01.json` — Ch. 5 flagship baseline (`50×32`, `biome_depth=13`, `662` playable tiles). **Canonical source** read directly by `MapSchema.build_grand_foundry_doc()`.
  - Untouched maps (do not edit unless asked): `foundry_gauntlet_01.json` (`36×24`), `ch2_ember_manifold_01.json` (`44×28`), `ch3_vitriol_cisterns_01.json` (`44×28`), `ch4_prism_catacombs_01.json` (`44×28`), `ch6_throne_convergence_01.json` (`56×36`).
- **Offline QA CLI (use `BypassSandbox: true` for external binaries; delete `tools\__pycache__` if Python creates it):**
  - Godot 4.7.2 console: `C:\Users\mcfar\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
  - Blender 5.3 Python (stdlib + NumPy): `C:\Program Files\Blender Foundation\Blender 5.3\5.3\python\bin\python.exe`
  - Fast static bot (all 6 maps): `Godot --headless --path . -s res://tools/sim_map_bot.gd -- all --skip-live`
  - Live Diff 1–3 bot (single map; add `--stamp-sim` **only** when explicitly requested): `Godot --headless --path . -s res://tools/sim_map_bot.gd -- crucible_foundry_grand_01`
  - Atlas + per-room live Vulkan tour + Rec.709 luma: `python tools\capture_map_atlas.py crucible_foundry_grand_01 --room-tour --out <scratch>\tour`
- **Docs:** `docs/MAP_DESIGN_RUBRIC.md` (v6.0 spec).

## 2. Rubric v6.0 Quick Contract
- **12 smooth pillars = `100` base pts** (`4` beauty = `46`: `opening 9`, `layout_silhouette 12`, `spectacle_secrets 13`, `visual_grandeur 12`; plus `pacing 7`, `combat_staging 9`, `routing 7`, `obstacles 7`, `synergy 7`, `enemies 6`, `heroes 6`, `difficulty 5`).
- **Grades:** `S+` (`95–100`, requires `0` pen + valid `[SIM ✓]`, else capped at `94 S`), `S` (`88–94`, requires `0` pen, else capped at `87 A`), `A` (`78–87`), `B` (`68–77`), `C` (`55–67`), `D` (`40–54`), `F` (`0–39`).
- **36 exploit penalties & 21 auto-fixes:** Includes v6.0 `#33 prop_patrol_overlap (-5, [Fix])`, `#34 prop_scenic_overlap (-4, [Fix])`, `#35 south_wall_hazard (-5)`, `#36 sparse_empty_room (-5)`.
- **12 exported `extra_metrics`:** `empty_4x4_ratio`, `worst_room_tpg`, `decor_scar_per_100`, `squad_count`, `mixed_squad_count`, `max_archetype_share`, `surface_pct`, `rooms_with_surf_ratio`, `objective_tour_tiles`, `opened_fill_ratio`, `frame0_vista_hits`, `v6_exploits_count`.
- **`continuous_flow` contract (`wall_hazards`):** Optional `bool` (default `false`); preserved in `deserialize_from_json_dict`, `from_diorama_dict`, and `compile_to_floor_gen`; emitted in `serialize_to_json_dict` **only when `true`** (preserves byte-identical JSON & blueprint hashes on all other maps). At runtime, `Main.gd:_generate_and_build_floor()` keeps `ruptured = false`, sets `aqueduct_flowing = true`, and calls `arch.prime_aqueduct_spillway(wh_k, false, true)` (skipping `hot_casting_beds` and `player_pos`). Note: because `aqueduct_flowing` is already `true` on frame 0, pulling `bellows_damper_upper` triggers Thermal Shock immediately (intentional).
- **Reset clear stamps when editing a map:** Set `"verified_diffs": []`, `"verified_hash": ""`, and omit `"sim_verified_hash"` unless explicitly stamping.

## 3. Current v6.0 Calibration Reference
| Map | v6.0 Score | Grade | Base | Pen | Beauty `/46` |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `crucible_foundry_grand_01` *(flagship baseline)* | `94` | `S` | `100` | `0` | `46/46` |
| `ch3_vitriol_cisterns_01` | `66` | `C` | `76` | `-10` | `30/46` |
| `ch6_throne_convergence_01` | `54` | `D` | `73` | `-19` | `29/46` |
| `ch4_prism_catacombs_01` | `51` | `D` | `76` | `-25` | `29/46` |
| `ch2_ember_manifold_01` | `47` | `D` | `73` | `-26` | `27/46` |
| `foundry_gauntlet_01` | `43` | `D` | `58` | `-15` | `20/46` |
| Raw `generate_draft()` (Ch. 1–6, seed `1001`) | `61–69` | `C–B` | `71–74` | `-5..-10` | `25–27/46` |
| Pre-rebuild `foundry_v4_before` | `54` | `D` | `73` | `-19` | `35/46` |

> **Calibration & taste note (user feedback):** After Packages A/B/C, the user judged `crucible_foundry_grand_01` (*`94 [S]`, internal critic `9.6/10`*) as **"good, not great yet"** — and expects us to **match *Diablo IV* caliber**. Treat `94 [S]` as *"structurally & technically complete baseline (`~7.0–7.5/10` good),"* never *"great."* Report **Technical Hygiene** separately from **External Commercial Bar** without self-awarding `9.5+/10` or "box-art/AAA" hype. When pushing a map from *good* to *great*, focus beyond surface polish on **"wow, they thought of that?" details** — small unexpected systemic interactions, reactive world details, and emergent moments that reward player curiosity.

> **Campaign 1–2 calibration note:** After Packages A/B/C (*"good, not great yet"*), adding 24 emergent interactions (**Wow-Factor**), **Campaign 1 (*Cathedral of Iron*)**, and **Campaign 2 (*Living Crucible*)** brought the flagship to `90%` per user feedback (after Wow) and C2 R2 critic **`9.4/10` Technical & Hygiene / `8.4/10` External Commercial Bar / `8.7/10` "They Thought of That?" Density** (`0` blockers, `26/26` PNGs `<= 0.0449%` blown white, pending human playtest).

> **Campaign 3 calibration note (*Obsidian Monument*):** Direct pixel inspection showed C2's `8.4/10` was curve-graded on a soft indie curve; re-anchored **strictly un-curved** against *Diablo IV* / *PoE 2* / *BG3* Grymforge, C2 scored **`5.5` look / `7.0` layout**. Campaign 3 (51 direct-download `CC0 1.0` scans/textures, `2K` 8-band PBR trim sheet, `42` Foundry GLBs, rigged 41-joint thralls, contiguous volcanic caldera, hardware-bilinear tectonic lava, and `194` generic organic breakup meshes) reached R3 `APPROVED` (`0` blockers): **`8.6` Technical & Hygiene / `8.1` Look / `8.2` Layout / `8.9` "They Thought of That?" Density** — while keeping `crucible_foundry_grand_01.json` **strictly `0`-byte diff & unstamped** (`94 [S]`).

## 4. Engine & Map-Builder Gotchas
- **Exact world scale:** `SCALE_2D_TO_3D = TILE_3D / TILE_SIZE = 2.0 / 48.0`, `ELEV_STEP = 1.15`, pitch `~38.4°` (`dy_eff = dy + (orig_el - tgt_el) * 0.725`).
- **3D god-ray cap:** `Diorama3DBuilder` caps volumetric shafts at `max_godrays = 10` by array order — place priority rooms inside `clerestory_spots[0..9]`.
- **Budgets (`30s-3` / `30q-1` / `30ah-4` / `30ai-1..3`):** Keep flushed `Diorama3D` `MeshInstance3D <= 290` (flagship is currently **`269`** early / **`278`** steady, `12` headroom), `world_OmniLight3D <= 10` (`2` hero + `8` pool), `0` culled MMIs (`visibility_range_end = 0.0` on all 59 MMIs; `30s-4` checks `is_zero_approx(vr)`), `0` unnamed `@MultiMeshInstance3D` nodes, and live `RenderingServer` `HUD_OFF` `dc_med <= 214` (hard cap `218`; currently **`190`** matched R3 / **`196`** wider cam) & `prims <= 325k` (currently **`258,860`** matched / **`290,592`** wider).
- **Theme hygiene (Ch. 5 Foundry):** `0` `ROSE_WINDOW`, `0` `BONES`, `0` `CALTROPS`.
- **Foundry systemic & living-world layers (zero JSON edits):** `scripts/FoundryWowSystem.gd` (24 interactions), `scripts/FoundryLivingSystem.gd` (crane hooks at `chan_nave (29,14)` / `chan_lockhouse (41,14)` / permanent bridge `(21,19)`; collapsible bridge `(19..23, 19)`; pour valves at `(27,13)` / `(38,14)` leaving permanent drop winches `(26,10)` / `(38,16)` untouched; `6` neutral rigged 41-joint thralls + `4` `FoundryThrallToolsMM3D` & `2` split stockades outside `m.entities`; Acts 1–3; Kael banner & spectacle-only Phase 2; `3` continuous molten footprints), `scripts/FoundryThralls3D.gd`, `scripts/FoundryWowVFX3D.gd`, `scripts/FoundryWowUI.gd`, `scripts/FoundryAtmosphere.gd` (incl. `compute_organic_breakup_placements` for generic Ch. V+ cliff rocks, parapets, buttresses & rubble skirts). Keep `wow.reset_floor()` **strictly before** `living.reset_floor()` in `Main.gd` (live `Main.gd` does not retain a `decor_props` array — `m.wow._decor_by_tile` caches all 50 decor tiles for thrall placement exclusions). Keep single-source-of-truth hooks: `ObstacleSystem.gd` owns `on_overstoke` & `on_seal_lock_released`, `ArchitectureSystem.gd` owns `on_chandelier_dropped` (preserving `"Molten Ladle"` log substring for `30l-3`), and `FoundryWowSystem` does not duplicate them.
- **Engine-accurate rules:** Unwary patrols ignore `PRESSURE_PLATE` (`RealTimeController.gd:7861`); `FLAME_VENT` ignites direct-overlap tiles while adjacent `BRAZIER + OIL` is intentional; `active_elev_tiers` requires `>= 10` interior tiles per tier; `SHRINE` occupies flanking `(-1,0)/(+1,0)` tiles with statues; both `ElementalResolver.gd` and `Main.get_conductive_network(..., allow_uphill_waterfall = false)` block uphill waterfall conduction (`k_up`) across sheer cliffs; `Main.gd:2689` ignores `abyss_glow_override` for `cur_chapter == 5` outside Map Maker; `ElementalResolver.gd` chains on `OIL_CASK` without checking `ruptured` (use `_consume_prop_silently` when consuming casks in backdrafts); `RealTimeController.last_kick_preview["points"]` must be typed `Array[Vector2]` (not `PackedVector2Array`); `overseer_vip` omits `size_tiles` (1t vs 2t boss height).
- **API pitfalls in scratch scripts:** `from_diorama_dict(raw, slug, biome_depth)` takes 3 args; `create_blank_map(w, h, title, biome_depth)` takes 4 args; `MapMakerGenerator.generate_draft()` returns a wrapper dict (`res["doc"]`); `DioramaLibrary.has_method()` cannot be called statically.

## 5. Verification Checklist
1. `sim_map_bot.gd -- <slug>` (live Diff 1–3, confirm `0 blk, 0 wrn, PASS`, `IDLE 1-3 OK/OK/OK`).
2. `capture_map_atlas.py <slug> --room-tour --out <scratch>\tour` + live Vulkan action-state shots; inspect every PNG via `read_file` until `VERDICT: APPROVED`.
3. Update `tests/headless_suite.gd` map coordinates/assertions if changed (sections `28p`, `30e`, `30j–30p`, `30r-2`, `30s-4`, `30aa–30ai`; current total **`455`** assertions; place heavy rebuild subtests inside `_run_30af_and_finish` with `PROCESS_MODE_DISABLED` + `await process_frame` flushes).
4. Run full suite redirected cleanly: `Godot --headless --path . -s "res://tests/headless_suite.gd" > <scratch>\headless.log 2>&1` (avoid `Tee-Object`), then `--headless --path . --import --quit` (`391/391` SFX WAVs PCM16 `compress/mode=0`), then `--path . --quit-after 5` (live Vulkan boot, `0` shader/script errors).
5. Confirm `git status --short` has no stray files or `tools\__pycache__`, `0` new `OmniLight3D`s, and `data/maps/*.json` remain `0`-byte diff (restore any unintended `verified_diffs` auto-stamp left by live capture scripts).
