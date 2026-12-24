# Wave 3 — W3-M3: Vertical Slice Voice Script & Cost Proposal

> **Approval & Spend Status:** **$0.00 spent during Waves 1–4.** Zero TTS or audio generation API calls have been executed. This document is **ready for explicit user approval** prior to generating any voice assets.
> **Canon & Manifest Lock:** 100% aligned with `docs/LORE_BIBLE.md` (Draft 6.1) and the `18` staged `voices_vs` entries in `data/voice_manifest.json` — uses **Archmage Gideon**, **Overseer Kael**, **Torvald**, **Freed Smiths**, **Bram**, **Lord-Marshal Severin**, **Control Crown**, **Outer Charging Kilns**, **Outer Siege Viaduct**, and **Main Ore-Hoist** exclusively. Zero non-canon names, zero outside IP.

---

## 1. Executive Summary

- **Current Paid Credit Spend (Waves 1–4):** **`$0.00`** (strict zero-spend policy enforced).
- **Vertical Slice Scope:** **18 spoken lines** (`246` words, `1,532` characters, `72.6 s` estimated total runtime) covering the **Grand Obsidian Foundry** (`crucible_foundry_grand_01`, Depth 1: *Outer Charging Kilns*) with **Torvald** as Vertical Slice Hero #1.
- **Target Deliverable Format (Post-Approval):** `audio/voices_vs/<line_id>.ogg` — `44.1 kHz` OGG Vorbis, normalized to **`-16 LUFS`** integrated (`-1.0 dBTP` true-peak ceiling), routed onto the existing `Voice` bus in `scripts/AudioFX.gd`.
- **Recommended Option:** **Google Gemini 3.8 Flash TTS (`gemini-3.8-flash-tts`)** using `speech_metadata` style annotations — estimated **`~$0.017`** single-pass / **`~$0.050`** for a 3-take audition pass, capped under an explicit **`$0.25`** hard ceiling (or **`< $0.50`** hard API ceiling for ElevenLabs Flash v2.5 / Multilingual v2).
- **Decision Gate:** Awaiting **explicit one-command user approval** before any paid API call is executed.

---

## 2. Vertical Slice Script Table (18 Lines)

All `line_id` values and spoken scripts match `data/voice_manifest.json` 1:1 (`res://audio/voices_vs/<line_id>.ogg`). Word and character counts reflect the exact spoken script strings.

| `line_id` | Speaker | Beat / Trigger | Exact Spoken Script | Word & Char Count | Est. Duration (s) | Voice / Delivery Direction | DSP / Bus Spec |
| :--- | :--- | :--- | :--- | :---: | :---: | :--- | :--- |
| `gideon_arrival_01` | **Archmage Gideon** | Depth 1 Insertion — Arrival in *Outer Charging Kilns* (`FoundryLivingSystem._trigger_depth1_arrival_whisper`) | Breach held. The third assault has Severin's legion pinned on the bridge—kill Severin, take his Control Crown, and leave the lower shafts welded shut. | `24w` / `150c` | `5.8 s` | Cool, clipped High Circle pragmatist; hushed astral tether whisper with measured command and zero panic. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 94)` |
| `gideon_overlook_01` | **Archmage Gideon** | Northern Overlook — Sighting the chained *Iron Colossus* & *Outer Siege Viaduct* (`on_overlook_vista_enter`) | Severin's unfinished war-statue in the northern pit—his legion is still hoisting its iron shoulder while the royal army bleeds on the viaduct. | `22w` / `142c` | `5.4 s` | Tight tactical urgency over faint tether shimmer; crisp consonants, subtle pause at the em-dash. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 92)` |
| `gideon_act2_01` | **Archmage Gideon** | Act II *OVERSTOKED CRUCIBLE* — Bellows over-stoked / thermal warning (`_advance_to_act2`) | Bellows pressure spiking across the deck—keep Kael's crew off the main valves and stay clear of the quench line. | `19w` / `112c` | `4.6 s` | Sharp, urgent tactical warning; first audible strain in composure over rising furnace roar. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 90)` |
| `gideon_clean_accident_01` | **Archmage Gideon** | Zero-Weapon *Clean Accident* reaction (`FORGEMASTER'S IRONY!` / no-weapon industrial kill) | Clean industrial work. Let Kael's foremen blame the furnace pressure instead of a High Circle blade. | `16w` / `100c` | `4.4 s` | Dry, approving intellectual detachment; faint wry edge on "High Circle blade." | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 86)` |
| `gideon_act3_coverup_01` | **Archmage Gideon** | Act III *UNSEALED* — Stalker cover-up whisper as exit hatch unseals (`_trigger_act3_exit_hatch_dread_beat`) | Just slag-pressure venting from the lower kilns. Keep moving—Severin's Crown won't wait. | `12w` / `88c` | `4.2 s` | Deliberate, rushed cover-up whisper; calm surface masking tension over distant shaft scrapes. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 95)` |
| `gideon_low_spark_01` | **Archmage Gideon** | Last Crucible Spark (`1` Capacitor Left) — Emergency tether warning | Last capacitor on this floor! One more fatal hit and I can't pull you back to the gatehouse! | `18w` / `92c` | `4.0 s` | Tight, clipped alarm over crackling tether static; urgent, stripped of calm detachment. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 96)` |
| `kael_aggro_01` | **Overseer Kael** | Boss Aggro — Spot / Boss Banner (`OVERSEER KAEL: MASTER OF THE KILN`, `on_overseer_aggro`) | Another High Circle rat past the wards? Shovel what's left into the kiln! | `13w` / `73c` | `3.8 s` | Booming, iron-rasped foundry foreman baritone; sneering arrogance snapping into a barked order. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (spatial, prio 92)` |
| `kael_phase2_01` | **Overseer Kael** | Phase 2 *OVERSTOKED CRUCIBLE* — 50% HP armor shatter roar (`_check_kael_phase2`) | Stoke the risers! Melt the floor under their boots—nobody opens that hatch! | `12w` / `75c` | `3.9 s` | Explosive, unhinged roar; pride cracking into desperate fury, hammering "nobody opens that hatch!" | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (spatial, prio 95)` |
| `kael_crust_shatter_01` | **Overseer Kael** | Crust Shattered — Thermal Shock / cold quench / ladle pour stagger bark | My slag-plate—cold water?! Get those sluices shut before the iron cracks! | `11w` / `73c` | `3.8 s` | Winded, shocked snarl mid-stagger; guttural disbelief on "cold water?!" turning into a panicked bark. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (spatial, prio 90)` |
| `kael_slain_01` | **Overseer Kael** | Death Rattle — Slain on the foundry floor (`on_overseer_slain`) | The lower shafts... weren't welded for smelting... Severin lied... | `9w` / `66c` | `4.1 s` | Hollow, fading rasp; shallow breaths between ellipses as genuine dread replaces bravado. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (spatial, prio 96)` |
| `torvald_entry_01` | **Torvald** | Entry Grit — Stepping onto Depth 1 *Outer Charging Kilns* grates | Bram's workbench marks are fresh on these pillars. Hold on, brother—I'm coming down. | `13w` / `84c` | `4.2 s` | Deep, gravel-heavy siege-smith baritone; quiet, immovable resolve spoken half to himself. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 88)` |
| `torvald_overlook_01` | **Torvald** | Northern Overlook — Sighting the chained *Iron Colossus* (`on_overlook_vista_enter`) | Gods... its barred furnace chest is already blazing, and those mooring chains are straining to snap. Hold on, Bram. | `19w` / `115c` | `4.9 s` | Low, awe-struck grimness tightening into iron determination on "Hold on, Bram." | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 88)` |
| `torvald_slam_01` | **Torvald** | *Sweet-Spot* / Heavy Slam effort-line (Earthbreaker Maul charged cleave) | Earthbreaker—bite through! | `2w` / `26c` | `1.9 s` | Chest-driven combat exertion; forceful breath into percussive "bite through!" | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 80)` |
| `torvald_parry_01` | **Torvald** | *Perfect Parry* steel grit (iron-on-iron deflection window) | Not fast enough—steel answers steel! | `5w` / `36c` | `2.3 s` | Short, coiled counter-attack bark; biting veteran confidence timed to steel ring. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 82)` |
| `torvald_clean_kill_01` | **Torvald** | *Clean Accident* dry remark (3+ link chain kill / zero-weapon Overseer kill) | Let the foundry settle the ledger. | `6w` / `34c` | `2.4 s` | Low, deadpan craftsman's grit; dry understatement over settling dust. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (non-spatial, prio 84)` |
| `smith_freed_01` | **Freed Smiths** | Stockade Plea / Freed Relief & Warning — Stockade pin broken (`FoundryLivingSystem`) | The chains snapped! Bless your iron, stranger—Bram rigged the gantry valves for you! | `13w` / `84c` | `4.1 s` | Exhaled relief turning urgent; hoarse, soot-choked gratitude pointing toward Bram's valves. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (spatial, prio 78)` |
| `smith_hush_01` | **Freed Smiths** | Bulkhead Hush / Terror — Approaching downward-welded lower lifts / silent shaft bells | Keep low—the guards think the lower shaft bells went silent from kiln smoke, not what's down there. | `17w` / `99c` | `4.5 s` | Wide-eyed panic clamped into a tight stage-whisper; trembling drop on "not what's down there." | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (spatial, prio 76)` |
| `smith_cheer_01` | **Freed Smiths** | Lift Gratitude — Act III *UNSEALED* / Kael slain (`_shift_thralls_to_cheer`) | Kael is down! Rally to the Main Ore-Hoist—we'll hold the winch until you climb out! | `15w` / `83c` | `4.3 s` | Fierce, tear-streaked relief and solidarity; rallying cry shouted above the furnace draft. | `44.1 kHz OGG Vorbis, -16 LUFS, Voice bus (spatial, prio 84)` |

### Per-Speaker & Grand Totals

| Speaker | Line Count | Words | Characters | Est. Duration (s) |
| :--- | :---: | :---: | :---: | :---: |
| **Archmage Gideon** (`gideon_*`) | `6` | `111` | `684` | `28.4 s` |
| **Overseer Kael** (`kael_*`) | `4` | `45` | `287` | `15.6 s` |
| **Torvald** (`torvald_*`) | `5` | `45` | `295` | `15.7 s` |
| **Freed Smiths** (`smith_*`) | `3` | `45` | `266` | `12.9 s` |
| **TOTAL VERTICAL SLICE** | **`18`** | **`246`** | **`1,532`** | **`72.6 s`** |

---

## 3. Model & Cost Proposal Matrix

All estimates below are locked to the exact **18-line / 1,532-character / 72.6-second** Vertical Slice script.

| Provider / Model | Unit Pricing Basis | 1-Pass Cost (18 lines, 1,532 chars, 72.6 s) | 3-Take Audition Cost (54 generations) | Explicit Max Cost Ceiling | Pros & Cons for *Kinetic Crucible* |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **Google Gemini 3.8 Flash TTS** (`gemini-3.8-flash-tts`) — *Recommended* | `$0.50 / 1M` text input tokens + `$9.00 / 1M` audio output tokens (`25 tok/s`, through Dec 31, 2026; `$1.00 / $18.00` from Jan 1, 2027) | **`~$0.017`** (`~735` input tok, `1,815` audio tok) | **`~$0.050`** | **`$0.25` hard ceiling** (covers up to `14×` retakes) | Supports `speech_metadata` style annotations per line, prebuilt/extended voices, zero monthly subscription lock-in, sub-penny per-line cost. |
| **Google Gemini 2.5 Flash / Pro Preview TTS** (`gemini-2.5-flash-preview-tts` / `pro-preview-tts`) | Flash: `$0.50 / 1M` text, `$10.00 / 1M` audio<br>Pro: `$1.00 / 1M` text, `$20.00 / 1M` audio | **`~$0.019`** (Flash)<br>**`~$0.037`** (Pro) | **`~$0.056`** (Flash)<br>**`~$0.111`** (Pro) | **`$0.25` hard ceiling** (Flash)<br>**`$0.50` hard ceiling** (Pro) | Direct `generate_content` / `interactions` fallback if 2.5 Pro nuance is desired for Gideon/Kael monologues; slightly higher output token rate. |
| **ElevenLabs Flash v2.5** (`eleven_flash_v2_5`) | `$0.04 / 1,000` chars pay-as-you-go API (`0.5×` credit burn on paid plans) | **`~$0.061`** | **`~$0.184`** | **`$0.50` API ceiling** *(note: `$6.00/mo` Starter plan minimum if commercial license is not yet active)* | Very low latency and gritty character voices; requires commercial-tier subscription (`Starter $6/mo` or `Creator $22/mo`) for Steam commercial release. |
| **ElevenLabs Multilingual v2** (`eleven_multilingual_v2`) | `$0.08 / 1,000` chars pay-as-you-go API (`1.0×` credit burn on paid plans) | **`~$0.123`** | **`~$0.368`** | **`$0.50` API ceiling** *(note: `$6.00/mo` Starter / `$22.00/mo` Creator minimum for commercial rights)* | Rich emotional range for Kael Phase 2 & death rattle; ~2× cost of Flash v2.5 and same commercial subscription caveat. |
| **Human Indie Voice Actors** (3–4 non-union indie VAs: Gideon, Kael, Torvald, Smiths) | Indie non-union session minimum (`$100–$200` per actor min, or `~$0.50–$1.50/word` above min) | **`$300 – $800`** (session minimums across 3–4 roles) | Included in 1 hr/role session pickup | **`$800.00` ceiling** (Vertical Slice 4-cast) | Highest organic combat grit & Steam marketing credibility; recommended for **post-Vertical-Slice commercial launch**, not `$0.50` prototype validation. |

### Recommended Approval Command

- **Primary Recommendation:** Approve **Google Gemini 3.8 Flash TTS (`gemini-3.8-flash-tts`)** with an explicit **`$0.25` maximum spend ceiling** (expected actual spend `~$0.050` for 3 directed takes per line, mastered offline to `-16 LUFS` OGG Vorbis with zero API cost for DSP/normalization).
- **One-Word User Decision:** Reply **`APPROVE`** (defaults to Gemini 3.8 Flash TTS, `$0.25` ceiling), **`APPROVE ELEVENLABS`** (`$0.50` API ceiling), or **`HOLD`** (keep `$0.00` spend and text-only whisper/bark pills).

---

## 4. Integration Readiness Note (Zero-Disruption Additive Drop-In)

Once approved and generated, the 18-line Vertical Slice voice pack drops directly into the wired Wave 3 runtime with zero disruption to existing mastered audio:

1. **Audio Asset Drop-In (`audio/voices_vs/*.ogg`):**
   - Master all `18` lines offline (Blender `aud` / FFmpeg + `loudnorm`) to **`44.1 kHz` OGG Vorbis (`-16 LUFS` integrated, `-1.0 dBTP` ceiling)** with the repo's `88`-sample cosine end-taper + `128`-sample zero guard to prevent Vorbis packet-boundary clicks.
   - Save strictly inside `res://audio/voices_vs/<line_id>.ogg` (`18` new files alongside `audio/voices_vs/.gitkeep`).
   - **`0` edits to `audio/sfx/*.wav`, `audio/sfx/*.wav.import` (`compress/mode=0` PCM16), `audio/music/*.ogg` (`25` sample-locked D minor stems), or legacy `audio/voices/*.mp3`.**
2. **Manifest Alignment (`data/voice_manifest.json`):**
   - All `18` `gideon_*`, `kael_*`, `torvald_*`, and `smith_*` entries are already staged additively under `"lines"` with `"path": "res://audio/voices_vs/<line_id>.ogg"`, `"speaker"`, `"duration_sec"`, `"priority"`, `"bus": "Voice"`, and `"spatial"` — preserving all existing legacy `audio/voices/*.mp3` entries untouched.
3. **Engine Playback (`AudioFX.play_voice_line()` & `FoundryWowUI`):**
   - Route `line_id` playback via `AudioFX.play_voice_line()` onto the **`Voice` bus** (`90 Hz` HPF, gentle `EQ6`, `3:1` compressor at `-14 dB`), respecting `dialogue_enabled` / `voice_volume_db` and triggering `notify_voice_pulse()` so `Ambience` (`-3.5 dB`), `Music` (`-2.5 dB`), `World` (`-2.5 dB`), `Foley` (`-2.0 dB`), and `Hero_Combat` (`-1.5 dB`) duck cleanly around spoken lines.
   - Synchronize subtitle delivery with existing `FoundryWowUI.show_tether_whisper()`, `FoundryWowUI.show_overlook_whisper()`, and `FoundryWowUI.show_bark()` triggers in `FoundryLivingSystem.gd` and `FoundryWowSystem.gd`.
4. **Verification Gate (Post-Approval):**
   - Run Godot `--headless --path . --import --quit`, `tools/audit_audio_report.py --summary-only` (`0 FAIL`), and `tests/headless_suite.gd` (`used_raw_file_fallback_count == 0`).
