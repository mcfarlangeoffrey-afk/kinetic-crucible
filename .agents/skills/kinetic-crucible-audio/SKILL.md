---
name: kinetic-crucible-audio
description: >-
  Use this skill whenever adding, tuning, or debugging audio inside the Kinetic
  Crucible repository (e.g., new hero combo audio for Nyx/Vesper/Seraphina,
  Foley swaps, Foundry loops, music stems, stingers, mixer UI, or audio tests).
---

# Kinetic Crucible Audio Runbook

Pair this with the global `godot-aaa-audio` skill for general mastering and ear-critic rules.

## 1. Repository Layout & Tools (`tools/` is gitignored)
- **Runtime scripts:** `scripts/AudioFX.gd` (engine, 16 buses, 48-voice pool + 4 stereo tail players), `scripts/AudioCue.gd` (multi-layer cue library, 234+ cues), `scripts/MusicDirector.gd` (5-state dual-deck `AudioStreamSynchronized` + beat clock), `scripts/SaveManager.gd` (`user://audio_settings.cfg`), `scripts/AudioAuditionUI.gd` (`F9`, 7 tabs incl. `Innovation (P8)`). *(3D diorama toggle is `F8`.)*
- **Manifests & credits:** `data/voice_manifest.json` (52 legacy `audio/voices/*.mp3`, muted by default via `voices_enabled = false`), `CREDITS_LICENSES.md`.
- **Mastered assets (`audio/`):** `sfx/` (`.wav`, PCM16, 44.1 kHz), `ambience/` (12 stereo `.ogg`, `amb_ch{1..6}_{a,b}`), `loops/` (16 `.ogg`, incl. 4 surface boulder loops), `tails/` (18 stereo OpenAIR `.ogg`, `tail_{blast,steel,horn}_ch{1..6}`), `music/` (18 stereo `.ogg`, D minor `A4=440`), `stingers/` (11 stereo `.ogg`).
- **Offline pipelines (run via Blender 5.3 `--background --factory-startup --python <script> -- ...`):**
  - `tools/master_audio_aaa.py` — `--fetch`, `--master`, `--only-amb`, `--only-loops`, `--only-sfx`, `--filter <substr>`. Guards the 9 `music-composer`-owned tuned WAVs (`chime_d5/f5/g5/a5/c6/d6`, `combo_glint_pause`, `combo_glint_air`, `combo_perfect_ring`).
  - `tools/generate_adaptive_music.py` — `--only <list>` for targeted rebuilds. Uses `VSCO 2 CE` Catmull-Rom sampler + 19-hit Foundry rack + FluidSynth + 6 OpenAIR IRs.
  - `tools/audit_audio_report.py` — `--summary-only` (must exit `0` with `0 FAIL`).
  - `tools/build_audio_reels.py` — `--tag <name>` / `--mix-only` to build Wave A/B reels & 4-speaker mixdowns in `<scratch>/audio_reels/`.
- **External caches (NEVER inside repo):** `<scratch>/cc0_audio_raw/`, `<scratch>/ir_raw/`, `<scratch>/music_tools/` (`vsco2/`, FluidSynth, `MuseScore_General.sf2`), `<scratch>/audio_reels/`.

## 2. Sonic Conventions & Musical Identity
- **Key & tempos:** **D minor (`A4=440 Hz`)** across all stems, stingers, chimes, and glints.
  - `TITLE` / `EXPLORE` / `TENSION`: **92 BPM**, 16 bars = exact **`1,840,696` samples** (all `mus_explore_ch1..6.ogg` + `bed` + `tension_pulse` + `motif` alias must match sample-for-sample).
  - `COMBAT`: **102 BPM**, 16 bars = exact **`1,660,235` samples** (`base`, `perc`, `lead`, `lead_b`, `ch5_foundry`; seamless 32-bar `lead ↔ lead_b` rotation, `get_current_chord_root()`, and `trigger_combat_accent()` micro-ITPRA breath).
  - `APEX`: **124 BPM**, 16 bars = **`1,365,678` samples** (`base`, `perc`, `brass`).
  - `BOSS_KAEL`: **122 BPM**, 16 bars = exact **`1,388,066` samples** (`base`, `perc`, `p2_lead`).
- **16-bus tree (parent before child):** `Master`, `Music`, `Ambience`, `SFX`, `World_SFX`, `World_Mid`, `World_Far` (slapback delay), `World_Occ1`, `World_Occ2`, `Foley`, `Machinery`, `Hero_Combat`, `Tail_Reverb`, `Voice`, `Telegraphs` (Focus-exempt), `UI` (Focus/Pause-exempt).
- **Hero signatures (use when adding new martial combos):**
  - **Torvald (`crag_forge` / `MAUL`):** heavy low-mid punch, riveted plate, forged hot-steel glint, gravelly emblem.
  - **Nyx (`night_veil` / `DIRK`):** razor `4–12 kHz` whips, frosty rime crit/glint, quiet cloth, airy whisper emblem.
  - **Vesper (`cinder_pact` / `BELLOWS`):** pneumatic puff, warm brass glint/ping, clinking vials, muffled respirator emblem.
  - **Seraphina (`rime_court` / `STAFF`):** harmonic arc, clockwork/astrolabe crystal glint, silk hem, reversed-reverb emblem.
- **Preserved "Top 5" anchors (do not regress):** `combo_anvil_drop`, `brute_horn`, core world loops (`molten`, `fire_burn`, `waterfall`, `boulder_roll`, `valve_crank`), core steel (`hit_iron`, `hit_armor`, `parry`, `cask_shatter`, `ice_shatter`, `oil_ignite`, `pillar_crumble`, `gear_plate`, `exit_sealed_rattle`), and `amb_ch3_a` / `amb_ch5_a+b`.
- **Chapter OpenAIR IR mapping:** Ch.1 Tyndall Bruce, Ch.2 Maes Howe, Ch.3 Purnodes Tunnel, Ch.4 St Albans Lady Chapel, Ch.5 R1 Reactor Hall, Ch.6 York Minster.

## 3. Adding or Updating Audio (Checklist)
1. Regenerate only affected cues (`--filter` / `--only`) and run `tools/audit_audio_report.py --summary-only` (`0 FAIL`).
2. Register new cues/variants in `scripts/AudioCue.gd` and load streams in `scripts/AudioFX.gd` (attach `tail_family` for heavy/metallic/horn impacts; pass `"elev_delta"` on spatial world calls).
3. Run Godot `--headless --path . --import --quit`. If any **new** `.wav` files were added in `audio/sfx/`, flip their `.wav.import` sidecars from `compress/mode=2` to `compress/mode=0` (PCM16) and re-run `--import --quit`.
4. Confirm `used_raw_file_fallback_count == 0` on both `AudioFX` and `MusicDirector`.
5. Rebuild & listen to the affected reel via `read_file` (`tools/build_audio_reels.py`).
6. Keep `ObstacleSystem` listener sync from overwriting `RealTimeController`'s `in_combat` / `waterfall_wpos` state.
7. Run the 5-frame live Vulkan boot check (`--path . --quit-after 5`) and `tests/headless_suite.gd` (relevant sections: `14a`, `14e`, `21a–d`, `28m-5`, `30a-6`, `30l-4`, `30m-1`, `30w-1..4`, `30y-1..4`, `30z-1..3`).
   - **Test pitfall:** All suite tests run in one synchronous tick where `AudioDriverDummy` leaves active voices marked `playing`. Always flush `ma.sfx` voice pools before asserting a new playback succeeds or checking `max_instances=1` cues (like `emblem_*`).
   - Update exact count assertions in `30y`/`30z` when intentionally adding cues, buses, tabs, loops, or stems. Keep Foundry audio perf `< 500 µs/frame`.

## 4. Music Overhaul & NeuroMusic v2 Sandbox
- **Isolation rule:** Keep all iterative music pilots (`r1/`–`r20/`+), NeuroMusic v2 scratch packages (`neuro_music_creator/`), tuning caches, scripts, and audition reels strictly in external conversation scratch directories — **never** inside `kinetic-crucible-godot/` until the user approves final `.ogg` stem integration.
- **Pure acoustic stack (D minor, `A4=440 Hz`, `102 BPM` pilot track):** `HeadroomPiano` (`max_level=3`, Decca/Close FLACs), `VSCO 2 CE` (sanitized cello/viola/horn/trombone + `vsco_vl_warm <= G4` only), `Virtuosity Drums`, `Karoryfer` (`meatbass_pizz`, `karo_stac`), and `OpenAIR` IRs — `$0`, `0%` synth/AI/GM, `0` `CC BY-NC`/`ND`.
- **Read-only tuning caches & R20 baseline:** `0884c181-...\scratch\music_pilots\r19\piano_tuning_cache.json` (`300` offsets, `max_err = 1.77c` unpanned), `r19\sampler_tuning_cache.json` (`604` VSCO2/Karoryfer pitch audits dropping outlier takes), and `r20\pilot_F16c_litany.wav` (`18/18` R20 gates).
- **NeuroMusic v2 Phase 1 flagship (`c9cb98af-...\scratch\neuro_music_creator\`):** `F16c_neuro` (`out_r21/pilot_F16c_neuro_litany.wav/.mp3`) passes **`24/24` gates** (`18/18` R20 + `6/6` neuroscience gates; `R_voic 0.1435`, `H_voic 0.5239`, `beta=1.03`, `p1p2=0.5656`, `meanSMR=+19.22 dB`, `GR_p99=0.00 dB`, `GR_max=0.38 dB`, `max_vl_midi=0`). Expressive contrast `F16c_neuro_vivid` passes `23/24` (`6/6` neuro; `-0.1pp` shy on `sub_bloom_arc`).
- **Live Phase 2 NeuroMusic v3 score (`23/23` `audio/music/*.ogg`):** All 5 adaptive states + 2 transition fills are now 100% pure-acoustic NeuroMusic v3 (`e667d3b` Tier 1, `6268b69` Tier 2, `eebf30f` Tier 1 Vorbis tail-guard polish; `570/570` Blender audit PASS, `0` raw fallbacks, `461/461` headless assertions). Note `30ak-2` asserts **`20`** `GROUP_CONFIG` stems and **`23`** `audio/music/*.ogg` files, and Blender Vorbis encoders must apply the `88`-sample cosine taper + `128`-sample zero guard to prevent final-packet seam spikes (`see godot-aaa-audio/references/neuromusic_pipeline.md §6`). `MuseScore_General.sf2` / `FluidSynth` remain solely for unchanged legacy `audio/stingers/*.ogg` and tuned chime WAVs.
- **Windows Python binary & sandbox note:** Run pilot scripts via `C:\Users\mcfar\AppData\Local\Python\bin\python.exe` (bare `python` is blocked Windows Store stub); output audition MP3s `< 3 MB` (`< 2 MB` for the 40 s un-ducked SFX coexistence reel). Note cross-conversation scratch/repo `audio/sfx/` reads may require `BypassSandbox: true` on Windows.
