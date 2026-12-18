# STRIDE v0.9.5

A completely rebuilt **local-first in-workout coach** (no cloud or LLM required),
optional zero-LLM spoken voice via **Home Assistant + Piper TTS** with
ribbon/audio sync, and **two-stage screen sleep** across all five interfaces.

**Read [SAFETY.md](https://github.com/keranm/strideApp/blob/main/SAFETY.md)
first.** This software drives a motorised treadmill. The safety key remains the
emergency stop; STRIDE is not what stops the belt.

---

## Local-first in-workout coach (`Coach.kt`)

Previously the console depended on Home Assistant + an external LLM for real
coaching lines, falling back 8 seconds late to repetitive canned templates when
offline or out of API credits — and firing noisy `steady` / `checkin` timers and
`pace_drop` cues during cool-downs.

Coach v2 runs **100% locally on the console at 0 ms latency** and only speaks
when something genuinely useful happens:

- **Eliminated filler & false triggers:** Removed the looping `steady` and empty
  5-minute `checkin` timers, suppressed `pace_drop` and `zone_low` during
  warm-up/cool-down and steep climbs, and adapted HR zone thresholds to
  **running vs walking** (no more nagging on a run or hill).
- **Terrain lookaheads with duration:** Announces upcoming hills, drops, and
  cool-down with exact grade and duration (e.g. *"5% climb in 15 s for 4½ min"*).
- **Physiology & history awareness:**
  - **Hill conquered:** Recognises holding pace across a steep climb and lets
    you know when the steepest or last big climb is behind you.
  - **1-minute moving HR recovery:** Reports significant post-climb heart-rate
    drops while still moving.
  - **Cardiac drift:** Detects HR creeping up ≥ 10 bpm over 12+ minutes at
    constant speed and grade.
  - **Ghost / history comparisons:** Reads on-device `history.json` to compare
    halfway projections and closing summaries against your previous run on the
    same plan.
  - **Split-aware milestones:** Tracks per-km / per-mile splits, negative
    splits, and metronome pacing, fully unit-aware (`km` / `mi`).
  - **Closing summaries** for both guided plans and free runs.
- **All 5 Coach settings wired up:** *On/Off*, *How much it talks* (*Sparing* /
  *Normal* / *Chatty*), *Voice* (*Supportive*, *Drill sergeant*, *Data nerd*,
  *Zen*), *Announce milestones*, and *Home Assistant voice* now work live on the
  console.
- **Per-workout transcript log (`CoachLog.kt`):** Saves the last 15 workouts'
  coaching events (timestamps, speed, incline, HR, audio status, and line) to
  `files/coach_log.json` on the console.

## Optional zero-LLM voice via Home Assistant + Piper TTS

- **Direct-TTS mode (`stride_coach_live.py`):** Now defaults to speaking the
  console's own coaching lines with **zero LLM calls and zero API cost**,
  automatically preferring local **`tts.piper`** when installed (with
  `coach_tts_engine:` override in `stride.conf` and optional `--llm` mode).
- **Natural spoken expansion (`Coach.toSpoken`):** The HUD ribbon keeps compact
  notation (`8.4 km/h`, `15 s`, `3½ min`, `-1%`, `7:30/km`) while MQTT sends a
  separate `spoken` string spelled out cleanly for Piper (*"8.4 kilometres an
  hour"*, *"15 seconds"*, *"3 and a half minutes"*, *"minus 1 percent"*).
- **Staggered timing & ribbon/audio sync:** When HA voice is active, terrain
  lookaheads pre-trigger **5.5 s earlier** and the HUD holds the ribbon until
  `MediaPlayer.onPrepared` starts playback so spoken audio and on-screen text
  land together right at the stated countdown (with a 5.5 s safety timeout and
  instant 0 ms local display when offline).
- **Post-workout rules fix:** Fixed variable ordering in
  `homeassistant/stride_coach_postworkout.json` so average and max HR are no
  longer omitted from post-workout summaries.

## Two-stage screen sleep & About screen

- **Universal `Sleep after` setting:** Wired `Settings → Display → Sleep after`
  (`sleep_min`) into all five UIs via `STRIDE.sleepMs()` instead of hardcoding
  5 minutes.
- **Two-stage sleep:**
  - **Stage 1 (after `sleep_min`):** Dim clock overlay (`5/255`).
  - **Stage 2 (2 minutes later):** Hides the clock text to pure black, pauses
    5 Hz idle WebView repaints, and drops the backlight to the panel's safe
    hardware floor (`1/255`) while keeping `FLAG_KEEP_SCREEN_ON` so the
    touchscreen always wakes on a single tap.
- **Cleaner version display:** About screen now shows just the version number
  (`0.9.5`) without the `· build N` suffix.

## Tests & documentation

- Added `CoachTest` (full 45-min `Steady` and 30-min `Rolling hills` run
  simulations, cardiac drift, walking/running HR zones, settings/units, voice
  lead timing, and `toSpoken` TTS expansion cases).
- Updated `README.md`, `docs/INSTALL.md` (with full Home Assistant + Piper +
  Wyoming setup steps), and `homeassistant/stride.conf.example`.

---

## Previous release (v0.9.0)

Gen 7 (FitPro 2), Android 7 consoles (`minSdk 24`), Chromium 51 / WebView 74
compatibility, 1024×600 scaling, incline trainers (`0x05`), miles/km across
every screen, FitPro 1 safety & stop reliability fixes, and 45 protocol unit
tests. See the [v0.9.0 release](https://github.com/keranm/strideApp/releases/tag/v0.9.0)
for full details.
