# Third-Party Asset Credits & Commercial License Provenance

Kinetic Crucible ships exclusively with commercially cleared, **100% non-AI-asset** works (CC0 Public Domain, CC-BY 4.0, CC-BY-SA, royalty-free commercial game audio bundles for embedded builds, MIT, or custom authored works).

## Motion Capture & Character Animation

### 100STYLE Human Locomotion Dataset (CC-BY 4.0)
- **Authors:** Ian Mason, Sebastian Starke, and Taku Komura (University of Edinburgh)
- **Publication:** *"Real-Time Style Modelling of Human Locomotion via Feature-Wise Transformations and Local Motion Phases"*, Proceedings of the ACM on Computer Graphics and Interactive Techniques (PACMCGIT), Vol. 5, Issue 1, 2022.
- **Official Archive:** Zenodo Record `8127870` (`https://zenodo.org/records/8127870`) / `https://www.ianxmason.com/100style/`
- **License:** Creative Commons Attribution 4.0 International (**CC-BY 4.0** — commercial distribution permitted with attribution).
- **Usage in Kinetic Crucible:** Curated locomotion styles retargeted onto Kinetic Crucible's shared humanoid rig and baked into `data/motion_db/humanoid_loco.mdb` for real-time Motion Matching.

### Quaternius Universal Animation Library (UAL1) (CC0 1.0)
- **Author:** Quaternius (`https://quaternius.com/`)
- **License:** **CC0 1.0 Universal** (Public Domain).
- **Usage in Kinetic Crucible:** Baseline retargeted adult humanoid animations in `models/animations/humanoid_aaa_anims.glb`.

### KayKit Dungeon / Adventurer Skeleton & Prop Foundations (CC0 1.0)
- **Author:** Kay Lousberg (`https://kaylousberg.com/`)
- **License:** **CC0 1.0 Universal** (Public Domain).
- **Usage in Kinetic Crucible:** Shared 41-joint humanoid skeleton topology and dungeon prop foundations.

## Photogrammetry Materials, Props & HDRI Lighting

### Poly Haven Photogrammetry PBR Textures, 3D Props & HDRIs (CC0 1.0)
- **Source:** Poly Haven (`https://polyhaven.com/`)
- **License:** **CC0 1.0 Universal** (Public Domain — commercial distribution permitted without restriction).
- **Usage in Kinetic Crucible:**
  - Dark-cathedral architectural photogrammetry PBR scans (`rock_tile_floor_02`, `large_floor_tiles_02`, `cobblestone_floor_04`, `stone_brick_wall_001`, `dark_rock_02`, `dark_wooden_planks`) color-graded and packed into `art/pbr3d/` and `models/arch/`.
  - Hero material PBR scans (`forged_iron`, `tarnished_brass`, `dark_leather`, `worn_leather`, `wool_coat`, `gambeson_linen`, `crushed_velvet`), `cathedral_hdri_1k.hdr`, and sculpted CC0 dungeon props.
  - Chapter-specific 1K `.hdr` IBL environment maps in `art/env/` (AAA Visual Innovation Pass, fetched via `tools/fetch_cc0_env_hdris.py`, all **CC0 1.0**):
    - **Ch. 1 (Sunken Undercroft):** `historic_cloister_passage` → `art/env/env_ch1.hdr`
    - **Ch. 2 (Ember Crypts):** `castle_zavelstein_cellar` → `art/env/env_ch2.hdr`
    - **Ch. 3 (Flooded Cisterns):** `drachenfels_cellar` → `art/env/env_ch3.hdr`
    - **Ch. 4 (Mirror Catacombs):** `sepulchral_chapel_rotunda` → `art/env/env_ch4.hdr`
    - **Ch. 5 (Obsidian Foundry):** `peppermint_powerplant_2` → `art/env/env_ch5.hdr`
    - **Ch. 6 (Crucible Sanctum):** `graaff_reinet_groote_kerk` → `art/env/env_ch6.hdr`
  - Dedicated Ch. 5 Obsidian Foundry 1K photogrammetry PBR scans in `art/pbr3d/` (color-graded cool-neutral and ORM-packed by `tools/bake_visual_innovation.py`, all **CC0 1.0**): `dark_brick_wall` (`foundry_wall_*`), `patterned_slate_tiles` (`foundry_floor_*`), and `metal_plate_02` (`foundry_iron_*`, with procedural seamless rivet embossing).

### Original In-House Procedural Assets (CC0-Equivalent, 100% Non-AI)
- **Foundry Hero & Abyss Backdrop Meshes / Blueprint:** `models/foundry/*.glb` (32 procedural Blender 5.3 `bmesh` meshes with baked linear `COLOR_0` AO/curvature/dust, 0 embedded textures) and `art/pbr3d/saboteur_blueprint.png` (procedural 512×512 NumPy parchment schematic) — original in-house procedural assets created offline in Blender 5.3 / Python (100% non-AI, CC0-equivalent).
  - `models/foundry/colossus_bust.glb` — half-forged horned Dread-Knight relief bust on a molten-casting slab (`MASTERWORK CAST!`, 1,354 tris; `iron`, `stone`, `brass`, `molten` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/ore_cart.glb` — upright riveted iron-bound mine cart with 4 flanged rail wheels and heaped amber-iron ore mound (1,028 tris; optimized 4→2 slots `iron`, `ore` with wood/iron/brass tonal & roughness differentiation baked into linear `COLOR_0`; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_exit_hatch.glb` — ornate recessed circular/octagonal vault iris hatch frame with internal blade pocket, bolted brass clamps, and glowing rune wedges (992 tris; `iron`, `brass`, `molten` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_exit_blade.glb` — single curved beveled shingled interlocking iris shutter blade (8× instanced; hinge pivot at origin `r=0.68 m`, 138 tris; `iron`, `brass` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_warplate.glb` — hollow horned Dread-Knight armor suit (cuirass, symmetric flared tassets, gorget, spiked pauldrons, horned helm) on a riveted wooden T-stand (844 tris; `iron`, `brass`, `wood` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_ingot_stack.glb` — 3-tier pyramid (`3×2 / 2×1 / 1`) of beveled trapezoidal forged-gold/brass bullion bars on a low bolted iron pallet skid (400 tris; `brass`, `iron` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_vault_arch.glb` — monumental 8 m × 7.4 m ribbed pointed gothic-iron cathedral vault arch with stone-wrapped side piers and open Warren-truss spandrel bracing (980 tris; `iron`, `stone` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_smokestack.glb` — fluted tapered industrial cast-iron chimney cowl with bolted square flange base, brass belly bands, open louver collar, and flared rain-cap hood (582 tris; `iron`, `brass` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_corner_finial.glb` — stepped gothic-iron bastion corner turret / weathered stonework cap with spiked rivet crown (332 tris; `iron`, `stone` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/abyss_colossus_blade.glb` — colossal unfinished notched Dread-Knight greatsword suspended from a top chain-hook pommel eyelet at `(0,0,0)` down to `y=-11.5 m` (636 tris; `iron`, `brass` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/abyss_colossus_gauntlet.glb` — colossal articulated horned armored gauntlet with curled clawed fingers suspended from a top wrist shackle eyelet at `(0,0,0)` down to `y=-7.2 m` (828 tris; `iron`, `brass` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/abyss_colossus_titan.glb` — colossal half-submerged horned Colossus head and asymmetric jagged spiked shoulders tilted above `y=0` with glowing molten visor slits and casting-seam cracks (1,114 tris; `iron`, `brass`, `molten` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_thrall.glb` — hunched hooded pressed forge-hand / captive smith silhouette in heavy leather smith apron with riveted iron neck collar, wrist shackles linked by a sagging chain, and diagonal forged coal shovel (484 tris; `iron`, `wood` slots with hood/tunic/apron/face-void/haft tonal differentiation baked into linear `COLOR_0`; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_stockade.glb` — compact riveted iron holding-post / work-chain stockade rack with chamfered bolted base plate, angled rear A-frame buttresses, spiked twin posts, open two-piece cross-bar yoke collar, dangling catenary shackle chain loop, and chunky ornate brass padlock (488 tris; `iron`, `brass` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).
  - `models/foundry/foundry_crane_hook.glb` — heavy curved open-throat forged-iron grappling hook with ribbed hex-shield pulley block, exposed grooved sheave wheel, downward-angled brass spring safety latch, and top brass swivel eyelet/bolts suspended from origin `(0,0,0)` down to `y=-1.25 m` (376 tris; `iron`, `brass` slots; Blender 5.3 `bmesh`, 100% non-AI, CC0-equivalent).

## Audio (Foley, Ambience, World Loops, Efforts & Barks)

All runtime Foley, ambience beds (`audio/ambience/*.ogg`), continuous world loops (`audio/loops/*.ogg`), pre-convolved stereo wet reverb tails (`audio/tails/*.ogg`), and one-shot SFX (`audio/sfx/*.wav`) are layered, EQ-shaped, loudness-normalized (ITU-R BS.1770-4 K-weighted), and mastered by `tools/master_audio_aaa.py` (Blender 5.3 / Audaspace / NumPy) from **290 studio source recordings across 84 packs** plus **6 real-world OpenAIR stereo impulse responses**, cached strictly **outside** this repository (`<scratch>/cc0_audio_raw/` and `<scratch>/ir_raw/`). Zero AI TTS, AI music, or AI SFX models are used.

> **Public Repository & Redistribution Notice:** Raw downloaded library recordings and impulse responses are **never** committed to this repository. While Kenney packs are CC0 1.0 Public Domain, the **Sonniss GDC Game Audio Bundles** are licensed royalty-free for **embedded/compiled game builds** (commercial and non-commercial, including PCK/Web/desktop exports) and **prohibit redistributing standalone raw or re-packable sound effects as a public SFX library**. If this repository is ever flipped from private to public, either remove/ignore the tracked Sonniss-derived `audio/sfx/`, `audio/ambience/`, `audio/loops/`, and `audio/tails/` assets (distributing them via private Git LFS / release artifacts or compiled `.pck` builds) or rebuild the public branch from strictly CC0 sources.

### Kenney Sound Packs (CC0 1.0)
- **Author:** Kenney Vleugels (`https://kenney.nl/assets`, mirrored at `https://gamesounds.xyz/`)
- **License:** **CC0 1.0 Universal** (Public Domain — commercial distribution and redistribution permitted without restriction).
- **Packs Used (4 packs, 110 source files):**
  - `Foley Sounds` (22 files — water drips, whooshes, sword strikes, plating, rocks, stone drags)
  - `Impact Sounds` (49 files — concrete/wood/snow footsteps, punch/soft/wood/plank/plate/metal/glass/bell/mining impacts)
  - `Interface Sounds` (10 files — tactile UI ticks, clicks, back/confirm/open/close/switch/glass/pluck cues)
  - `RPG Audio` (29 files — cloth, leather, belt, book flips/open/close, creaks, doors, knife draws/slices, coins, metal click/latch)

### Sonniss GDC Game Audio Bundles 2015–2023 (Royalty-Free Commercial License)
- **Publisher:** Sonniss.com (`https://sonniss.com/gameaudiogdc`, mirrored at `https://gamesounds.xyz/`)
- **License:** **Sonniss GDC Royalty-Free License** — worldwide, perpetual, royalty-free, commercial and non-commercial use in unlimited embedded projects without mandatory attribution; no resale or standalone redistribution as an SFX library (see notice above).
- **Packs Used (80 packs, 180 source files):**
  - **GDC 2015 (1 pack):** `Soundopolis - Blades`
  - **GDC 2016 (8 packs):** `Game Audio Factory - GAFSFX07 - Yellowstone Geysers`, `Levan Nadashvili - Soldier Footsteps`, `Mattia Cellotto - Rocks Momentum`, `Mononeshot - MOS001 WATER, Dam`, `SoundBits - Just Whoosh 3 _ Whoosh Essentials`, `SoundBits - Screams & Shouts 2 - Humans`, `SoundBits - Screams & Shouts 2 - Monsters`, `The AudioVille - Wooden Staffs and Sword Fight`
  - **GDC 2017 (24 packs):** `Alexander Ahura - Locks & Keys`, `Chris Skyes - Shards Broken Glass`, `Double Trouble Audio - Flowing Water`, `Double Trouble Audio - Medieval Armor and Impacts`, `Double Trouble Audio - Wood Impacts and Debris`, `Eiravaein Sound - Latchlocker`, `Gamemaster Audio - Explosion Sound Pack`, `Gamemaster Audio - Human Vocalizations`, `Gamemaster Audio - Punch Sound Pack`, `Gamemaster Audio - Troll Monster Vocalizations`, `Kevin Durr - Essential Water Sounds Vol. 2`, `Mattia Cellotto - Water Volumes`, `Mechanical Wave - Rock,Brick and Dirt - Part 02`, `Mindful Audio - Elements - Gears`, `Mononeshot - MEDIEVAL, Smithy`, `RedSonic - Frying Water`, `SoundBits - Drag & Slide`, `SoundBits - Electro-Mechanics ToolKit`, `SoundBits - Just Impacts - Extension II`, `SoundBits - The Blacksmith`, `SoundBits - Whooshes & Impacts 2`, `SoundHolder - Water Flow`, `The Soundcatcher - Antique Mills`, `Tovusound - Edward – Foleyart Collection Add-On Extended Footsteps`
  - **GDC 2018 (13 packs):** `Articulated Sounds - Bones & Blood - Gore Elements`, `Discover Oregon - Lava from the Kilauea Volcano in Hawaii`, `Gamemaster Audio - Footstep and Foley Sounds`, `Gamemaster Audio - Punch and Combat Sounds`, `Gregor Quendel - Designed Ice`, `Gregor Quendel – Designed Fire`, `Hear and Now Sound - High Voltage Electricity - The Essential Collection`, `Olivier Girardot - Underground Atmospheres`, `Pole Position - The Burning House Library`, `Soundrangers - Hydrology Bubbles and Splashes`, `The Chris Alan - Hand-to-Hand Combat - Body Hits & Vocal Excursions`, `The Sound Keeper - Small Fire`, `TheWorkRoom Audio Post - Cloths & Sponges Foley`
  - **GDC 2019 (9 packs):** `Articulated Sounds - Fight Vocalizations`, `BlueZone - Dark Mesa Industrial Ambiences and SFX`, `BlueZone - Heavy Metal Impact Sound Effects`, `Federico Soler Fernández - Effective Trailer Alarms`, `InspectorJ - UI - Mechanical`, `PMSFX - STEPS Dirt & Gravel`, `Sound Ex Machina - Rolling Objects`, `Sound Spark LLC – Metal Hits, Scrapes and Squeaks`, `Studio 23 - Ultimate Footstep Collection`
  - **GDC 2020 (11 packs):** `344 Audio - Medieval Battle`, `344 Audio - Trailer Instruments Designed`, `Bluezone - Splash`, `Conor Bradley - Metal Chains`, `David Dumais Audio - Weapon Sounds - Weapon Swings`, `Federico Soler Fernandez - Effective Trailer Braams`, `Ivo Vicic - Industrial hall`, `Ivo Vicic - Watermill`, `On The Fly Audio - Steam Engines Real & Foley`, `SmartSoundFX – Medieval`, `Wav Junction Sound Effects - Power Tools`
  - **GDC 2021–2023 (14 packs):** `344 Audio - Epic Impacts Vol. 1`, `344 Audio - Intense Trailer Elements`, `BluezoneCorp - Building Collapse`, `BluezoneCorp - Ice Cracking`, `BluezoneCorp - Steampunk Mechanical Sounds`, `David Dumais Audio - Magic Sound FX Pack 2`, `David Dumais Audio - Melee Weapons Sound Effects Pack 1`, `David Dumais Audio - Monster Sound FX Pack 2`, `InspectorJ - Essentials 04 Chains`, `Ivo Vicic - Bellmen - Folk Custom`, `Justsoundeffects - Metal Movements`, `Pole Position Production - The Grunts Library`, `RYK-Sounds - Footstep`, `Sound Design Tiedemann - Metal Gears Cast Iron`

### Real-World Impulse Responses (OpenAIR, University of York)
- **Archive:** Open Acoustic Impulse Response Library (OpenAIR), AudioLab, University of York (`https://webfiles.york.ac.uk/OPENAIR/IRs/`, license metadata verified verbatim via `http://reverbjs.org/`). Raw IR files live strictly outside the repository (`<scratch>/ir_raw/`).
- **Commercial Clearance:** Exclusively non-NC, non-ND recordings (**CC0 Public Domain** or **CC BY-SA**; commercial use permitted with attribution; ShareAlike applies to redistributed IR derivatives where required by CC BY-SA). All `-NC` / `-ND` OpenAIR spaces and EchoThief IRs were explicitly excluded.
- **Usage in Kinetic Crucible:** Used offline for 100% wet stereo convolution of the 18 pre-baked chapter tails in `audio/tails/` (`tail_{blast,steel,horn}_ch1..6.ogg`), subtle spatial halos on selected voice emblems, and offline room convolution of adaptive music/stinger stems:
  - **Ch. 1 (Sunken Undercroft):** *Tyndall Bruce Monument, Falkland* — `tyndall_bruce_ortf.wav` (`https://webfiles.york.ac.uk/OPENAIR/IRs/tyndall-bruce-monument/stereo/tyndall_bruce_ortf.wav`, 48 kHz 24-bit stereo ORTF, 4.80s) — **CC BY-SA**
  - **Ch. 2 (Ember Crypts):** *Maes Howe, Orkney* — `mh3_000_ortf_48k.wav` (`https://webfiles.york.ac.uk/OPENAIR/IRs/maes-howe/stereo/mh3_000_ortf_48k.wav`, 48 kHz 24-bit stereo ORTF, 1.00s) — **CC BY-SA**
  - **Ch. 3 (Flooded Cisterns):** *Purnodes 80m Railroad Tunnel* — `PurnodesRailroadTunnel.m4a` (`http://reverbjs.org/Library/PurnodesRailroadTunnel.m4a`, decoded to 44.1 kHz stereo PCM16, 1.53s) — **Public Domain (CC0)**
  - **Ch. 4 (Mirror Catacombs):** *Lady Chapel, St Albans Cathedral* — `stalbans_a_ortf.wav` (`https://webfiles.york.ac.uk/OPENAIR/IRs/lady-chapel-st-albans-cathedral/stereo/stalbans_a_ortf.wav`, 44.1 kHz 24-bit stereo ORTF, 6.00s) — **CC BY-SA**
  - **Ch. 5 (Obsidian Foundry):** *R1 Nuclear Reactor Hall, KTH Stockholm* — `r1_ortf.wav` (`https://webfiles.york.ac.uk/OPENAIR/IRs/r1-nuclear-reactor-hall/stereo/r1_ortf.wav`, 44.1 kHz 24-bit stereo ORTF, 20.28s) — **CC BY-SA**
  - **Ch. 6 (Crucible Sanctum):** *York Minster Gothic Cathedral* — `minster1_000_ortf_48k.wav` (`https://webfiles.york.ac.uk/OPENAIR/IRs/york-minster/stereo/minster1_000_ortf_48k.wav`, 48 kHz 24-bit stereo ORTF, 10.00s) — **CC BY-SA**

### Adaptive Music, Stingers & Tuned Chimes (Offline-Rendered)
All adaptive score stems (`audio/music/*.ogg`), musical stingers (`audio/stingers/*.ogg`), and tuned D-minor chime/glint WAVs (`audio/sfx/chime_*.wav`, `combo_glint_*.wav`, `combo_perfect_ring.wav`) are generated offline by `tools/generate_adaptive_music.py` — no raw sample library, SoundFont, IR, or synthesizer binary is bundled in this repository or in exported game builds (100% non-AI acoustic studio recordings):
- **Versilian Studios Chamber Orchestra: Community Edition (VSCO 2 CE)** (`https://github.com/sgossner/VSCO-2-CE` / `http://vis.versilstudios.net/vsco-community.html`) — **CC0 1.0 Universal** (Public Domain; verbatim `LICENSE` verified). Recorded by Sam Gossner & Simon Dalzell; sample cutting by Elan Hickler / Soundemote. Used offline (684 curated WAVs: Cello/Viola/Violin sections susvib/spic/trem/pizz, Solo Contrabass, Concert Harp, French Horn, Tenor Trombone, Tuba, Flute, Timpani, Gran Cassa, Anvil, Brake Drum, Gong, Suspended Cymbal, Glockenspiel) alongside `MuseScore_General.sf2 v0.2.0` (choir/dulcimer/celesta/church bell/taiko), Sonniss GDC studio transients, and the OpenAIR IRs above.
- **MuseScore_General.sf2 v0.2.0** (`https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/`) — **MIT License**. Built on FluidR3 (Copyright © 2000–2002, 2008 Frank Wen, MIT), mono conversion FluidR3Mono (Copyright © 2014–2017 Michael Cowgill, MIT), adapted by S. Christian Collins (Copyright © 2018–2019, MIT); includes Temple Blocks (Ethan Winer, © 2002) and Drumline Cymbals (Michael Schorsch, © 2016).
- **FluidSynth v2.6.4** (`https://github.com/FluidSynth/fluidsynth`) — **LGPL-2.1** (offline CLI renderer only; not distributed with the game).

### Exact File-Level Provenance
- Full key-to-URL mapping (`https://gamesounds.xyz/<relative-path>`) for every single raw file is tracked directly in `tools/master_audio_aaa.py` (`SOURCES`).

## Engine & Rendering
- **Godot Engine 4.7.2** — MIT License.
