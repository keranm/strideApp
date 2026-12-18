# STRIDE v0.9.5

This release replaces the old in-workout coach with a built-in on-console
coaching engine (no cloud or LLM required), adds optional zero-LLM spoken voice
using Home Assistant and Piper TTS, and adds two-stage screen sleep across all
five screen layouts.

**Please read [SAFETY.md](https://github.com/keranm/strideApp/blob/main/SAFETY.md)
first.** This software drives a motorised treadmill, and your physical safety
key is always the real emergency stop.

---

## Built-in on-console coach (`Coach.kt`)

Previously, live coaching relied on Home Assistant calling an external LLM and
fell back 8 seconds late to repetitive placeholder text whenever the network or
API wasn't available. It also fired noisy filler messages every few minutes and
sometimes complained about pace dropping during cool-downs.

The new coach runs locally on the console with zero delay and only speaks up
when something useful is happening:

- **Less noise and fewer false triggers:** Removed the repetitive `steady` and
  5-minute `checkin` timers, stopped `pace_drop` and `zone_low` from firing
  during warm-ups, cool-downs, or climbs, and adjusted heart-rate zone ceilings
  for running vs walking so it stops nagging during hills or faster runs.
- **Terrain lookaheads with durations:** Calls out upcoming climbs, descents,
  and cool-down with both the grade and how long it lasts (for example *"5%
  climb in 15 s for 4½ min"*).
- **Physiology and history awareness:**
  - **Hill conquered:** Recognises when you hold your pace over a steep climb
    and tells you once the steepest or last big climb is behind you.
  - **1-minute HR recovery:** Notes strong heart-rate drops during the minute
    after cresting a hill while still moving.
  - **Cardiac drift:** Spots heart rate creeping up 10+ bpm over 12+ minutes at
    the same speed and incline.
  - **Comparisons to past runs:** Uses on-device `history.json` to compare your
    halfway projection and closing summary against your previous run on the same
    plan.
  - **Split tracking:** Reports per-km or per-mile splits, negative splits, and
    steady pacing, respecting your chosen km/mi units.
  - **Closing summaries** now work for both guided workouts and free runs.
- **All 5 Coach settings wired up:** On/off, talk level (*Sparing*, *Normal*,
  *Chatty*), voice style (*Supportive*, *Drill sergeant*, *Data nerd*, *Zen*),
  milestones, and Home Assistant voice all work live from Settings.
- **Saved coach log (`CoachLog.kt`):** Keeps the coaching transcript from your
  last 15 workouts in `files/coach_log.json` on the console so you can inspect
  any run afterwards.

## Optional spoken voice via Home Assistant + Piper TTS

- **Direct-TTS mode (`stride_coach_live.py`):** Now defaults to speaking the
  console's own lines without calling an LLM or spending API credits. It
  automatically uses local `tts.piper` when installed (configurable via
  `coach_tts_engine:` in `stride.conf`, with `--llm` still available if you want
  LLM rewrites).
- **Natural TTS phrasing (`Coach.toSpoken`):** Keeps the on-screen ribbon short
  (`8.4 km/h`, `15 s`, `3½ min`, `-1%`, `7:30/km`) while sending a separate
  `spoken` string spelled out cleanly for Piper (*"8.4 kilometres an hour"*,
  *"15 seconds"*, *"3 and a half minutes"*, *"minus 1 percent"*).
- **Pre-triggered timing and audio sync:** When Home Assistant voice is enabled,
  terrain lookaheads fire 5.5 seconds earlier and the console holds the ribbon
  until `MediaPlayer` starts playback so the text and voice land together right
  on time (falling back cleanly to text if audio stalls, and showing immediately
  at 0 ms when offline).
- **Post-workout summary fix:** Fixed the variable order in
  `homeassistant/stride_coach_postworkout.json` so average and max heart rate
  actually appear in post-workout summaries.

## Two-stage screen sleep and About screen

- **Universal `Sleep after` setting:** All five UIs now read **Settings →
  Display → Sleep after** (`sleep_min`) via `STRIDE.sleepMs()` instead of
  hardcoding 5 minutes.
- **Two-stage sleep:** After `sleep_min`, the screen dims to a clock (`5/255`).
  Two minutes later it hides the clock to pure black, pauses 5 Hz idle UI
  repaints, and drops the backlight to the panel's safe hardware floor (`1/255`)
  while keeping touch-to-wake active.
- **Cleaner About screen:** Displays just `0.9.5` without the `· build N`
  suffix.

## Tests and docs

- Added `CoachTest` covering 45-min `Steady` and 30-min `Rolling hills` run
  simulations, cardiac drift, walking/running HR zones, settings/units, voice
  lead timing, and `toSpoken` TTS expansion.
- Updated `README.md`, `docs/INSTALL.md` (including step-by-step Home Assistant
  Piper + Wyoming setup), and `homeassistant/stride.conf.example`.

---

## Previous release (v0.9.0)

Gen 7 (FitPro 2), Android 7 consoles (`minSdk 24`), Chromium 51 / WebView 74
compatibility, 1024×600 scaling, incline trainers (`0x05`), miles/km across
every screen, FitPro 1 safety and stop reliability fixes, and 45 protocol unit
tests. See the [v0.9.0 release](https://github.com/keranm/strideApp/releases/tag/v0.9.0)
for full details.
