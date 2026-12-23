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
- **Runtime scripts:** `scripts/AudioFX.gd` (engine, 16 buses, 48-voice pool + 4 stereo tail players), `scripts/AudioCue.gd` (multi-layer cue library, 296 cues incl. `breath_exert`, `breath_recover`, `breath_lowhp`), `scripts/MusicDirector.gd` (5-state dual-deck `AudioStreamSynchronized` + beat clock + chord charts), `scripts/SaveManager.gd` (`user://audio_settings.cfg`), `scripts/AudioAuditionUI.gd` (`F9`, 7 tabs incl. `Innovation (P8)`). *(3D diorama toggle is `F8`.)*
- **Manifests & credits:** `data/voice_manifest.json` (52 legacy `audio/voices/*.mp3`, muted by default via `voices_enabled = false`), `CREDITS_LICENSES.md`.
- **Mastered assets (`audio/`):** `sfx/` (488 `.wav`, PCM16, 44.1 kHz), `ambience/` (12 stereo `.ogg`, `amb_ch{1..6}_{a,b}`), `loops/` (18 `.ogg`, incl. 4 surface boulder loops), `tails/` (24 stereo OpenAIR `.ogg`: 18 late + 6 early), `music/` (25 stereo `.ogg`, D minor `A4=440`), `stingers/` (11 stereo `.ogg`, pure-acoustic).
- **Offline pipelines (run via Blender 5.3 `--background --factory-startup --python <script> -- ...`):**
  - `tools/master_audio_aaa.py` — `--fetch`, `--master`, `--only-amb`, `--only-loops`, `--only-sfx`, `--filter <substr>`. Guards the 9 `music-composer`-owned tuned WAVs (`chime_d5/f5/g5/a5/c6/d6`, `combo_glint_pause`, `combo_glint_air`, `combo_perfect_ring`).
  - `tools/generate_adaptive_music.py` — **retired** (legacy `FluidSynth` / `MuseScore_General.sf2` script kept solely for historical reference). Pure-acoustic score, stingers, chimes, and A2 SFX DSP scripts live in external scratch (`c9cb98af-...\scratch\neuro_music_creator\`).
  - `tools/audit_audio_report.py` — `--summary-only` (must exit `0` with `0 FAIL`).
  - `tools/build_audio_reels.py` — `--tag <name>` / `--mix-only` to build Wave A/B reels & 4-speaker mixdowns in `<scratch>/audio_reels/`.
- **External caches (NEVER inside repo):** `<scratch>/cc0_audio_raw/`, `<scratch>/ir_raw/`, `<scratch>/music_tools/` (`vsco2/`; legacy `MuseScore_General.sf2`/FluidSynth retired), `<scratch>/audio_reels/`, `c9cb98af-...\scratch\neuro_music_creator\`.

## 2. Sonic Conventions & Musical Identity
- **Key & tempos:** **D minor (`A4=440 Hz`)** across all stems, stingers, chimes, and glints.
  - `TITLE` / `EXPLORE` / `TENSION`: **92 BPM**, 16 bars = exact **`1,840,696` samples** (all `mus_explore_ch1..6.ogg` + `bed` + `tension_pulse` + `motif` alias must match sample-for-sample).
  - `COMBAT`: **102 BPM**, 16 bars = exact **`1,660,235` samples** (`base`, `perc`, `lead`, `lead_b`, `ch5_foundry`; seamless 32-bar `lead ↔ lead_b` rotation, `get_current_chord_root()`, and `trigger_combat_accent()` micro-ITPRA breath).
  - `APEX`: **124 BPM**, 16 bars = **`1,365,678` samples** (`base`, `perc`, `brass`, `brass_b`; seamless 32-bar `brass ↔ brass_b` rotation).
  - `BOSS_KAEL`: **122 BPM**, 16 bars = exact **`1,388,066` samples** (`base`, `perc`, `p2_lead`, `p2_lead_b`; seamless 32-bar `p2_lead ↔ p2_lead_b` rotation).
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
3. Run Godot `--headless --path . --import --quit`. If any **new** `.wav` files were added in `audio/sfx/`, inspect their generated `.wav.import` sidecars (Godot 4.7 defaults them to `compress/mode=2` QOA), rewrite to `compress/mode=0` (PCM16, LF, no BOM), re-run `--import --quit`, and verify `N/N` PCM16.
4. Confirm `used_raw_file_fallback_count == 0` on both `AudioFX` and `MusicDirector`.
5. Rebuild & listen to the affected reel via `read_file` (`tools/build_audio_reels.py`).
6. Keep `ObstacleSystem` listener sync from overwriting `RealTimeController`'s `in_combat` / `waterfall_wpos` state.
7. Run the 5-frame live Vulkan boot check (`--path . --quit-after 5`) and `tests/headless_suite.gd` (462 assertions total; relevant sections: `14a`, `14e`, `21a–d`, `28m-5`, `30a-6`, `30l-4`, `30m-1`, `30w-1..4`, `30y-1..4`, `30z-1..3`, `30aa-3`, `30ak-1..4`).
   - **Test pitfall:** All suite tests run in one synchronous tick where `AudioDriverDummy` leaves active voices marked `playing`. Always flush `ma.sfx` voice pools before asserting a new playback succeeds or checking `max_instances=1` cues (like `emblem_*`).
   - Update exact count assertions in `30y`/`30z` when intentionally adding cues, buses, tabs, loops, or stems. Keep Foundry audio perf `< 500 µs/frame`.

## 4. Music Overhaul & NeuroMusic v2 Sandbox
- **Isolation rule:** Keep all iterative music pilots (`r1/`–`r20/`+), NeuroMusic v2 scratch packages (`neuro_music_creator/`), tuning caches, scripts, and audition reels strictly in external conversation scratch directories — **never** inside `kinetic-crucible-godot/` until the user approves final `.ogg` stem integration.
- **Pure acoustic stack (D minor, `A4=440 Hz`, `102 BPM` pilot track):** `HeadroomPiano` (`max_level=3`, Decca/Close FLACs), `VSCO 2 CE` (sanitized cello/viola/horn/trombone + `vsco_vl_warm <= G4` only), `Virtuosity Drums`, `Karoryfer` (`meatbass_pizz`, `karo_stac`), and `OpenAIR` IRs — `$0`, `0%` synth/AI/GM, `0` `CC BY-NC`/`ND`.
- **Read-only tuning caches & R20 baseline:** `0884c181-...\scratch\music_pilots\r19\piano_tuning_cache.json` (`300` offsets, `max_err = 1.77c` unpanned), `r19\sampler_tuning_cache.json` (`604` VSCO2/Karoryfer pitch audits dropping outlier takes), and `r20\pilot_F16c_litany.wav` (`18/18` R20 gates).
- **NeuroMusic v2 Phase 1 flagship (`c9cb98af-...\scratch\neuro_music_creator\`):** `F16c_neuro` (`out_r21/pilot_F16c_neuro_litany.wav/.mp3`) passes **`24/24` gates** (`18/18` R20 + `6/6` neuroscience gates; `R_voic 0.1435`, `H_voic 0.5239`, `beta=1.03`, `p1p2=0.5656`, `meanSMR=+19.22 dB`, `GR_p99=0.00 dB`, `GR_max=0.38 dB`, `max_vl_midi=0`). Expressive contrast `F16c_neuro_vivid` passes `23/24` (`6/6` neuro; `-0.1pp` shy on `sub_bloom_arc`).
- **Live pure-acoustic score, stingers & chimes (`25/25` `audio/music/*.ogg`, `11/11` stingers, `9/9` tuned chimes/glints):** All 5 adaptive states, 2 transition fills, 11 stingers, and 9 mono PCM16 chimes/glints are 100% pure-acoustic (`e667d3b` Tier 1, `6268b69` Tier 2, `eebf30f` Tier 1 Vorbis tail-guard, `3cb4fbc` Campaign A1, `3a12792` Campaign A2; `578/578` Blender audit PASS, `0` raw fallbacks, `462/462` headless assertions). `30ak-2` asserts **`22`** `GROUP_CONFIG` stems and **`25`** `audio/music/*.ogg` files, and Blender Vorbis encoders must apply the `88`-sample cosine taper + `128`-sample zero guard to prevent final-packet seam spikes (`see godot-aaa-audio/references/neuromusic_pipeline.md §6`). `MuseScore_General.sf2` / `FluidSynth` are **100% retired** and unused anywhere in the game.
- **Windows Python binary & sandbox note:** Run pilot scripts via `C:\Users\mcfar\AppData\Local\Python\bin\python.exe` (bare `python` is blocked Windows Store stub); output audition MP3s `< 3 MB` (`< 2 MB` for the 40 s un-ducked SFX coexistence reel). Note cross-conversation scratch/repo `audio/sfx/` reads may require `BypassSandbox: true` on Windows.

## 5. Campaigns A1–A2 Architecture (Harmonic Fusion & Psychoacoustic SFX)
- **Harmonic combat-score fusion (`3cb4fbc`):** `MusicDirector.gd` carries 16-bar chord charts for all 5 states (`TITLE`, `EXPLORE`/`TENSION`, `COMBAT`, `APEX`, `BOSS_KAEL`), `CHORD_HARMONIC_CHIMES` (excluding `"chime_c6"` on `"A7SB9"` and `"chime_a5"` on `"EBM7"`), and zero-alloc `get_harmonic_chime_key(step_idx)`. `AudioFX.gd` snaps `PERFECT_PARRY`, `play_combo_chime()`, `play_chain_escalation()`, and subtle `play_combo_glint()` reinforcement to active chord tones at `pitch_mult = 1.0`.
- **Psychoacoustic SFX & runtime DSP (`3a12792`):**
  - Offline DSP (`out_r25_a2/orig_backup/` idempotent backup): Neuhoff convex looming + unipolar `52–68 Hz` Arnal AM (`1.2–4.2 kHz`) on `10` telegraphs and `4` stereo pass-bys; `6` cohesive male TVA breath WAVs (`breath_{exert,recover,lowhp}_{0,1}.wav`, sourced from `s_a9_voc_m_strain.wav` & `s_a9_voc_m_exhale.wav`, `0.00% <120 Hz`).
  - Runtime `AudioFX.gd`: `6 ms` cochlear-reset vacuum (`VACUUM_ATTACK_TAU_SEC=0.004`, `VACUUM_DUCK_DB=-7.0`, `pre_impact_delay_ms`), rolling `3.2 kHz` `SFX` `EQ6` fatigue guard (`get_acoustic_fatigue_level()` / `get_fatigue_eq_cut_db()`), Zahorik D/R tail helpers (`compute_tail_dr_gain_db` / `compute_tail_predelay_ms`), and `efforts_enabled`-gated breath presence.
- **Git hygiene notes:** `tools/` is gitignored (so edits to `tools/audit_audio_report.py` won't appear in `git status`), and `headless_suite.gd` / live runs may leave `verified_diffs` dirt on `data/maps/crucible_foundry_grand_01.json` — exclude unrelated map dirt from audio commits.

## 6. AIR Studios Hybrid Remastering Pipeline (Spitfire SSO Discover + Kontakt 8 — R&D, Off-Repo)
*Current status: verified across all 5 core state previews off-repo (`cc82bd31-...\scratch\spitfire_sso\`); `audio/music/*.ogg` is unchanged until final 22-stem integration is approved.*

- **Why Pure Non-AI Hybrid Won:**
  - **Generative AI (`lyria-4`) rejected:** Even with audio references, `lyria-4` took unwanted liberties (re-tagging stems as synth/alt-rock, altering timing/performances, and triggering HTTP 400 `recitation` blocks on close format prompts). Keep OST remasters **100% non-AI** (`$0`, clean Steam disclosure, exact original notes & sample-locked loops).
  - **Pure DSP remastering ceiling:** 2-bus mastering (`pure_master`) barely moved the needle; bold per-stem racks (`pure_master_v2`) hit harder *but* sharpened cymbals/sizzle and couldn't fix thin `VSCO 2 CE` brass/string timbres.
  - **Hybrid winner (`HeadroomPiano` + AIR Studios Spitfire + refined repo rhythm/foundry):** Spitfire Discover's `Grand Piano` is miked far back in Lyndhurst Hall (dull/washed-out as a solo lead on `Title`, worsened by extra sustain pedal + cathedral IR double-reverb). Best result keeps close-miked **`HeadroomPiano`** (`1.77c` A=440 lock) up front, replaces **all orchestral sections** with isolated 5.6 GB **Spitfire Symphony Orchestra – Discover** recordings, and pairs refined Pass 2 punch on repo rhythm/bass/foundry stems with **`Natural`-style transparent mastering**.
- **Kontakt 8 Player Headless Multi Setup (`pedalboard 0.9.26`, Windows):**
  - Library: `C:\Users\mcfar\Spitfire\Spitfire Symphony Orchestra - Discover\Instruments\` | VST3: `C:\Program Files\Common Files\VST3\Kontakt 8.vst3`.
  - **9-channel multi (`[A] 1..9`):** `Ch 1` Grand Piano, `Ch 2` Celli, `Ch 3` Violas, `Ch 4` Basses, `Ch 5` Horns a2, `Ch 6` Tenor Trombones a2, `Ch 7` Tuba Solo, `Ch 8` Flute Solo, `Ch 9` Harp.
  - **Permanent headless state (external scratch):** `cc82bd31-...\scratch\spitfire_sso\kontakt_sso_9ch.bin` (`2,647,995` bytes; `spitfire_9ch.nkm` `1,985,376` bytes; empty `kontakt_def.orig.bak` `2,408` bytes).
  - **Kontakt 8 UI traps & fixes:**
    - *Audio silenced in browsers/YouTube/X:* Kontakt 8 Standalone defaults to **`WASAPI (Exclusive Mode)`**. Close Kontakt or switch `File → Options… → Audio → Driver` to **`WASAPI (Shared Mode)`**.
    - *All channels playing in unison (`Omni`):* Default View hides per-instrument MIDI routing. Press **`F10`** / **Classic View** to expose `MIDI Ch:`, set `[A] 1..9`, and save via **`KONTAKT Player ⌄ → File → Save multi as… → New (default).nkm`** (Patch Only — *not* the single-instrument floppy icon).
    - *Headless snapshot trick:* `plugin.show_editor()` hangs under `pedalboard`. Snapshot once by temporarily swapping `spitfire_9ch.nkm` → `kontakt_def.nkm`, loading `Kontakt 8.vst3` (`initialization_timeout=360.0`), saving `bytes(p.raw_state)`, and **always restoring `kontakt_def.orig.bak` (`2,408` bytes) in `finally:`**.
    - *Execution:* Requires `BypassSandbox: true` (reads `C:\Users\Public\Documents\Native Instruments\installed_products\*.json` and `AppData\Local\Native Instruments\Kontakt 8\`). Cold boot takes ~2–5 min: **render all needed stems in ONE Kontakt 8 boot** and cache raw stems as float32 WAVs for ~10 s `--remix-only` iterations.
    - *Omni-isolation guard:* Always soundcheck same-note pairs (`Ch1/Ch9`, `Ch2/Ch6`, `Ch3/Ch5`, `Ch4/Ch7`) and abort immediately if `>= 3/4` pairs match within `0.10 dB`.
- **Verified Spitfire SSO Discover Keyswitches (`KS=0..7`, isolated):**
  - `Ch 2 Celli`: `long=0`, `short=7` (`-13.24 dB` decay) | `Ch 3 Violas`: `long=0`, `short=7` (`-11.47 dB`) | `Ch 4 Basses`: `long=0`, `short=5` (`-12.78 dB`)
  - `Ch 5 Horns a2`: `long=0`, `short=5` (`-16.53 dB` — drives `Apex` staccato stabs) | `Ch 6 Tenor Trombones a2`: `long=0`, `short=4` (`-17.83 dB`)
  - `Ch 7 Tuba Solo`: `long=0`, `short=4` (`-11.44 dB`) | `Ch 8 Flute Solo`: `long=0`, `short=7` (`-13.84 dB`). *(All other `KS` in `0..7` are silent in Discover tier.)*
- **DSP & MIDI Rules Learned:**
  - **Never use `pedalboard.Limiter`:** Applies hidden auto-makeup gain (`+4..+5 dB` LUFS overshoot). Use a custom zero-makeup NumPy lookahead brickwall limiter (`5 ms` lookahead, `90 ms` release, 4× `resample_poly` true-peak ceiling guard).
  - **Zero-phase `sosfiltfilt` doubles EQ:** Always pass `gain_db * 0.5` into RBJ peaking/shelf SOS filters.
  - **Beat-locked Kontakt MIDI:** Apply `pre_roll_s` (`0.032–0.045 s`) for orchestral attack, clamp repeated same-pitch `note_off <= next_t0 - 25 ms` (prevents dropped chords across adjacent bars), emit one smooth CC1 swell per `25 ms` onset cluster, and sort strictly by `(time, priority)` (`note_off=0 < cc=1 < note_on=2`).
  - **No double reverb or pitch chorus on AIR Studios:** Lyndhurst Hall is baked into Spitfire samples — keep IR sends to subtle glue (`0.06–0.14`) and use zero-detune M/S width (`>160 Hz`), never chorus. Apply `2×`-tiled seamless `drum_room` convolution strictly to drums.
- **Verified "AIR Studios Forward v2" Preview (`hybrid_5states_v2/`):**
  - Scripts: `render_all_5_states_sso_v2.py` (`--remix-only` reuses **26 cached lossless float32 raw stems** in `raw_cache/`).
  - Mix lifts over `v1`: Flute `+3.0 dB` (`Title`), Celli/Violas `+1.7..+2.6 dB`, Horns/Trombones/Tuba `+2.0..+2.8 dB`, `Apex` `KS=5` Horn stabs `+2.8 dB`, Boss Horn/Celli counterlines `+2.0..+2.2 dB`, gentler ERB pocket, silky `5.6–6.8 kHz` air shelf.
  - Metrics (`seam = 0.000`, exact frame lock): `Title` (`-14.01 LUFS`, `TP -1.53 dB`, `corr +0.348`), `Explore Ch5` (`-15.50 LUFS`, `TP -3.85 dB`, `corr +0.193` — dial `side_hi` `1.18 → 1.06` during final export so `corr >= +0.30`), `Combat Foundry` (`-12.21 LUFS`, `TP -1.49 dB`, `corr +0.339`), `Apex` (`-11.81 LUFS`, `TP -1.39 dB`, `corr +0.374`), `Boss Kael P2` (`-11.90 LUFS`, `TP -1.35 dB`, `corr +0.369`).
  - **Pending final integration:** Render all 22 adaptive stems (incl. Lead B variants + Ch 1–4/6 Explore + Tension using Ch 9 Harp / Ch 4 Basses / Ch 8 Flute), encode 44.1 kHz loop-locked Vorbis `.ogg` via Blender 5.3 `aud` (`88`-sample cosine taper + `128`-sample zero guard), verify Spitfire Discover commercial licensing terms and update `CREDITS_LICENSES.md`, then run `tools/audit_audio_report.py` + `tests/headless_suite.gd`.
- **Verified NeuroMusic v4 & 32-bar Two-Movement Extensions (Off-Repo, `cc82bd31-...\scratch\neuro_music_v4\`):**
  - Stage 1 remix (`remix_5states_v4.py` + `audit_neuro_v4.py`): all unit tests PASS (`zero-osc=0.0`, Mayer `0.09583 Hz` `val_delta=3e-6`, BMLD `400 Hz=6.00 dB` / `3000 Hz=0.00 dB`), `Explore Ch5` mono-safe (`corr +0.193 → +0.469`), `03_combat_foundry` un-ducked SFX `mean_roex_SMR=+15.83 dB`, 4-speaker reel clean.
  - Full 32-bar `A + B` suite (`extended\`, **39** cached float32 Part B stems across `HeadroomPiano` + Kontakt `Ch 2..Ch 9` incl. Harp/Basses/Flute/`KS=5,7` shorts, `seam = 0.0` on all 5): `01_title` (`3,681,391`, `83.48 s`), `02_explore_ch5` (`3,681,391`, `83.48 s`, `corr=+0.513`, `cg_reward 0.034 → 2.781`), `03_combat_foundry` (`3,320,471`, `75.29 s`, Part B SFX `+16.23 dB` SMR), `04_apex` (`2,731,355`, `61.94 s`), `05_boss_kael_p2` (`2,776,131`, `62.95 s`, Bars 16–17 hush → Bar 18 gong drop).
  - *Integration note:* `audio/music/*.ogg` remains 16-bar untouched; integrating 32-bar stems requires updating `GROUP_CONFIG["bars"]` (`16 → 32`) and extending the 5 chord charts to 32 bars in `scripts/MusicDirector.gd` (plus Blender `aud` Vorbis tail guard).
- **From-Scratch Composition Forensics, Dopamine Orbits & `A3/A4` Hybrid Bass Sandbox (Off-Repo, `cc82bd31-...\scratch\neuro_music_v5_study\`):**
  - Negative benchmark `neuro_music_v4\alt_pendulum\alt_neuro_v4_01_pendulum.mp3` proved DSP consonance/LUFS gates alone miss composition flaws (`43.8%` same-timbre piano register hijacking `-19.46σ`, `0` phrase breaths).
  - `neuro_music_v5_study\` (`13/13` unit tests PASS in `test_v5_study.py`) encodes the corpus critic, `1–5–10` open tenths, `v5.2` Larson pitch inevitability (`study_02`), `v5.3` 6-spin 4-chord dopamine orbits (`study_03`), `v5.4a/b` un-muffled bass (`313–400 Hz` centroid) & 3-layer `Virtuosity Drums` + `46 ms` `-75..-88 dBFS` pre-drop vacuum (`study_04`, `study_05`), `v5.5` 6-pillar iconic hook basslines (`study_06`), and **`v5.6` `CC0-1.0` Studio Electric & Hybrid Orchestral Bass Engine** (`cc0_electric_bass_engine.py` + `study_07`, `492` cached WAVs in `scratch\sample_packs\cc0_electric_basses\` locked `0.028–1.816c` to `A4=440`; user-validated **`A3` Hybrid Flatwound Electric + Rectangular `< 92 Hz` Sub** for flow/grooves + **`A4` `< 4 ms` Electric-DI Transient + Spiccato Celli/Basses + Tuba** for dark-fantasy Foundry/Boss mass, paired with active concurrent melodic piano — `see godot-aaa-audio/references/neuromusic_pipeline.md §10–§12`). Keep all `v5+` assets strictly off-repo until final stem integration is approved.
