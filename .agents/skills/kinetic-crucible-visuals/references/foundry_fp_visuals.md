# Foundry Flagship 1P & 3P Visual Contracts (Waves B–H2, `535efcc`)

Detailed contracts for the Chapter V Obsidian Foundry first-person & over-the-shoulder visual overhaul, preserving exact Isometric baselines (`MI <= 290`, `omni <= 10`, `AbyssBackdrop3D == 8`, `FoundryOverlookVista3D == 2`, `bw98 <= 0.05%`).

## 1. Lazy Action-View Canopy (`FoundryFPCeilingCanopy3D`)
- Built lazily in `Diorama3DBuilder.build_foundry_fp_ceiling_canopy()` on first OTS/FP entry (`ceil=null` at Iso spawn; `visible=false` on return to Iso).
- Strictly **2 `MeshInstance3D`s**, **`0` lights**, `SHADOW_CASTING_SETTING_OFF`, `layers = 2` (`30am-1` enforced):
  1. `FoundryCalderaCeilingDomeMI`: `40×10` crag-modulated inward dome (`r_base=152`, `y=24..68 m`) using duplicated `_fmat_abyss_cavern_basalt` (`_fmat_fp_caldera_dome`: `rock_color=(0.68,0.68,0.74)`, `roof_rock_color=(0.055,0.062,0.078)`, `magma_glow_strength=4.6`, `underlight_height=118`, `ceiling_fissure_strength=0.88`, `0 discard`/`exp`/`pow` even in comments).
  2. `FoundryOverheadTrussCanopyMI`: **1 MI with 2 surfaces** (`material_override = null`) — Surface 0 (`_fmat_foundry_trim_canopy_dark`, `B=0.0` dust) holds 6 pointed Gothic ribs (`y=-4..15.6..20.8..24.4..26.4 m`), 4 longitudinal purlins, ridge spine, collar ties, knee-brace gussets, outer-slope X-bracing, crown bosses, and 12 hanging riveted octagonal brazier cages (`y=12.2..16.2 m` anchored to inner purlins at `y=23.70`); Surface 1 (`_fmat_fp_canopy_brazier_core`, `emit_blackbody=true`, `emit_e=1.35`, pulse `1.6/0.22`) holds faceted ember cores.

## 2. Forged Cast-Iron Overlook Balustrades & Material Polish
- `Diorama3DBuilder.gd` (`if is_foundry_chap:` parapet branch, `+0` MIs/draws): beveled kick-plate (`h=0.12`), chamfered handrail (`fy+0.54`), diagonal X-brace lattice struts (`pw >= 0.85`), riveted bronze kick-plate studs, and tiered antique-bronze spear-finial stanchions (`Color(0.68, 0.50, 0.24)`).
- `Diorama3DRenderer._apply_biome_to_3d()`: darkens `trim_stone` `biome_tint × 0.72` for `chap >= 5` only.
- `CharacterRig3D.gd`: hides stray `icosphere` helper mesh in all 4 hero GLBs, lifts `cape_pivot` onto true shoulder/mantle heights (`crag_forge` `(0, 0.29, -0.165)` + `scale=(1.06,1,1)`), and restrains `gothic_cloak.glb` clasp trim (`trim_c.darkened(0.24)`, `metallic=0.72`, `roughness=0.44`).
- `models/foundry/blast_furnace.glb`: `704` `iron` + `128` `stone` vertical chimney faces UV-remapped (`dv 0.0188 → 0.0605..0.0630`) and re-exported with `export_materials='EXPORT'` (`1` mesh, `4` slots `['stone','iron','brass','ember']`, `COLOR_0`, `0` embedded PNGs).

## 3. FP Shaders, `fp_view` Sync & Environment Transitions
- **Viewmodel:** `models/weapons/fp_gauntlet_arm.glb` (`1078` verts, `2004` tris, `COLOR_0`, `0` embedded PNGs, mounted at `grip_local_y=0.42`, pivot base `y=-0.50`) + `shaders/diorama_3d_fp_weapon.gdshader` (`0 discard`, `0 exp/pow`, head-only thermal mask `head_y_min=0.84..0.96`, SFU-free forged rune-veins capped `vec3(0.36,0.17,0.05)`, live `env_bounce_col` + `bellows_pulse`).
- **Furnace firebox blackbody fix:** `diorama_3d_molten_hearth.gdshader` `mode == 0` uses charcoal blackbody albedo `(0.010,0.004,0.002)`, `rough=0.92..0.88`, `metal=0.0`, `SPECULAR=0.0` + `vf_e = 1.10 * bf_pulse_mult * lerpf(1.0, 0.45, _cam_fp_blend)`.
- **4-Step Steep POM & grazing calm:** `diorama_3d_world.gdshader` and `diorama_3d_world_wall.gdshader` blend 4-step linear Steep Parallax (`orm_tex.a` mip-0) + 1 intersection step at `fp_view * (1.0 - smoothstep(5.5, 12.0, cam_d))` (`+16%` close-up `NORMAL_MAP_DEPTH`, FP `worn_lane` lift `1.12 → 1.05`). `_sync_fp_visual_state()` syncs `fp_view` onto `_world_shader_mats`, godrays, `iron_deck_plate`, and 7 cached Foundry `grounded_pbr` mats (`30am-1` round-trip asserted), transitions `mesh_lod_threshold` (`3.5 → 0.80`), lowers `fog_height` (`→ -1.8`), sets Foundry FP/OTS `vfog` (`0.0056`, `(0.28,0.17,0.13)`), and restores all cached base values cleanly at `0.0` Iso. `_update_motes_3d()` uses `FP_MOTE_CULL_D2 = 2.8^2` with `kind_m == 0` embers scaled to `0.62`.

## 4. Wave D Verification Baseline (`44805ef`)
- Live Vulkan (`1280×720`, 8 shots `00..07`): `0` script/shader errors, **all `8/8` `bw98 <= 0.0055%`**, `abyss=8`, `omni=10`, Iso restored (`lod=3.50`, `fh=0.260`, `vf=0.0180`, `ceil=null`/`hidden`, `wpn=null`/`hidden`); 5-frame boot exit `0`; headless suite **`478/478` PASS (`0` FAIL)** (`30am-1 MI=276<=290`, `30an-4 MI=269<=290`, `30aq-1 Foundry(108)`).
- Honest un-curved scores: **Tech `9.1 / 10` | Look & Layout `7.9 / 10` | Density `7.6 / 10`**.

## 5. Waves E–G Wall & Asset Rebuilds
- Enforced `30ar-1` wall/framing contract and rebuilt `23` Wave G Foundry GLBs (`27,484 → 24,522` tris total across rebuilt set), bringing `models/foundry/` to **`52`** Foundry GLBs total (`0` embedded PNGs, linear `COLOR_0`).

## 6. Wave H Hero Props, Fixtures & Test Sync
- **Rebuilt hero meshes:** `models/foundry/blast_furnace.glb` (`4,120 / 4,600` tris — explicit interior backwall normal flip + `BVHTree.ray_cast()` assert, un-clamped tiling stone UVs, bevel UV recovery, `BMVert` object-identity dedup, full-`V` bronze accents) and `models/foundry/foundry_rubble_skirt.glb` (`162 / 180` tris).
- **Procedural fixtures & rock silhouettes:** Upgraded `WATER_GRATE` (`d_off == flow_dir` plinth suppression, `+Z` cap under `Basis(Vector3.RIGHT, PI * 0.5)`, wheel spokes via `Basis(Vector3.BACK, -angle)`), `OIL_PIPE`, `7`-gon triplanar slag rocks, and sibling valves/fixtures.
- **Test contract sync:** Updated `tests/headless_suite.gd` `30ae-2` `ValveWheelPivot` count `5 → 6`.

## 7. Wave H2 Real Firebox Flames, Non-Tinsel Waterfall & `535efcc` Baseline
- **Real curl-advected firebox flames:** `FoundryFurnaceFlamesMM3D` (`20` instances = `4` quads × `5` furnaces, guarded by `is_foundry_chap and` in `Diorama3DBuilder.gd` so stale `scenic_landmarks` never bleed into synthetic non-Foundry rebuilds). `_mats["fire_furnace"]` uses `diorama_3d_fire.gdshader` with `render_priority=3`, `arch_clip=1.0`, `billboard_y=0.0`, `0.42×` local sway, `bellows_boost`, semicircular arch/sill mask, rational AgX shoulder, `soft_depth=0.08`, excluded from `wind_lean`, and live `_bellows_pulse` modulation.
- **Soot-charred firebrick & dark coke hearth:** `diorama_3d_molten_hearth.gdshader` adds `coal_hearth_mode=1.0` (`0 discard`, `fbm3`-warped soot-charred firebrick + matte dark coke bed with tight ember cracks).
- **Non-tinsel cool aqua-slate waterfall & drip suppression:** `diorama_3d_waterfall.gdshader` (`fluid_mode == 0`) uses broadened `0.64× / 1.05×` domain-warped UVs calibrated to `vfx_water_ns_512.png` A-channel percentiles (`p10=0.000, p50=0.255, p90=0.604`), `METALLIC=0.0`, `SPECULAR=0.34`, `ROUGHNESS=0.26..0.64`, cool aqua-slate `EMISSION` scatter, `16×16` mirrored double-sheet ribbon + closed-center 3-ring `20`-seg planar-UV `COLOR.a`-faded plunge boil disc. `FoundryWowVFX3D._init_micro_drips()` skips active pouring `WATER_GRATE`s and shrinks ambient drips to `0.024 × 0.08..0.18 m`, `alpha=0.42`.
- **Verified `535efcc` baseline:** Live Vulkan `00_iso_spawn` **`dc_on=167`**, **`MI=269 <= 290`**, `abyss=8`, `omni=10`, **`bw98=0.0000%`**, all **`8/8` `bw98 <= 0.0041%`**, `bfs=5`, `valves=6`, `glbs=52`, `wavs=488/488`, `bad=[] PASS`, **`480` suite assertions**; honest un-curved scores: **Tech `9.5 / 10` | Look `9.3 / 10` / Layout `9.1 / 10` | Density `8.9 / 10`**. *(Minor pre-existing note: faint soft circular `FoundryFurnaceHazeMM3D` halo visible against the darker kiln cavity at `~4 m`.)*
