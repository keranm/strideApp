# Contributing

Feel free to fork STRIDE, modify it, or build on it however you want. It's
licensed under [Apache-2.0](LICENSE) with no CLA, so you keep copyright on
whatever you write.

I built this for my own treadmill, so if you want to take it in a different
direction or add support for your hardware, go for it.

## Most helpful ways to contribute

**Share what motor board your treadmill has** (whether STRIDE worked on it or
not). The easiest way is adding a page in [`treadmills/`](treadmills/README.md)
using [`treadmills/TEMPLATE.md`](treadmills/TEMPLATE.md).

So far the confirmed list covers nine NordicTrack and ProForm models across
Android 7, 9, and 13 (FitPro 1 and FitPro 2). Hardware and firmware quirks vary
a lot between models, and every new report helps.

[`console/usbprobe`](console/usbprobe) is read-only and cannot move the belt or
deck. Run it and [open an issue](https://github.com/keranm/strideApp/issues)
with what it prints, even if it fails.

The second biggest help is **fixing gaps in [docs/INSTALL.md](docs/INSTALL.md)**.
If a step didn't match your console or you got stuck somewhere, open an issue or
send a PR to update the guide.

## Getting set up

You'll need JDK 17, the Android SDK, and a console you can reach over ADB:

```sh
git clone https://github.com/keranm/strideApp.git
cd strideApp/console/stride
./run.sh          # builds, installs, launches, and tails logcat
```

You can also run the off-device unit tests (FitPro 1, FitPro 2, and Coach)
without a treadmill attached:

```sh
cd strideApp/console/stride
./gradlew testDebugUnitTest
```

`run.sh` sets `JAVA_HOME` automatically. Running `./gradlew` directly without
JDK 17 can fail with confusing Gradle errors on newer JDKs.

The five screen layouts are plain HTML/JS in
[`console/stride/app/src/main/assets/ui/`](console/stride/app/src/main/assets/ui/)
and can be opened directly in a desktop browser with stubbed telemetry data, so
you can tweak layouts without touching a treadmill:

```sh
open console/stride/app/src/main/assets/ui/cluster.html
```

Append `?screen=welcome`, `?screen=summary`, `?screen=paused`, etc. to jump to a
specific screen, or press the number keys to cycle through states.

## Where things live

| | |
|---|---|
| `console/stride/` | The Android console app. Kotlin talks to the board and runs the session/coach; HTML/JS renders the UI. |
| `console/usbprobe/` | Read-only board identifier for Gen 6 (FitPro 1) and Gen 7 (FitPro 2). Sends only read/identity requests. |
| `protocol/` | Notes on the [FitPro](protocol/FITPRO_PROTOCOL.md) (Gen 6) and [FitPro 2](protocol/FITPRO2_PROTOCOL.md) (Gen 7) protocols. |
| `homeassistant/` | Optional Piper TTS voice coaching, reflective LLM coach, reminders, and dashboard scripts. |
| `tools/unchain.sh` | Disables the iFit packages in the right order and sets up a launcher. |

## If you change anything that moves the belt

Please be extra careful here, since someone is standing on a motorised belt:

- **The physical safety key stays the stop of record.** Never rely on software
  as the only safety stop.
- **Incline can be driven automatically; speed is only suggested.** The person
  on the belt decides when to speed up (auto warm-up is optional and capped at
  3 km/h).
- **Clamp every command in Kotlin** against the limits reported by the board at
  startup, never only in HTML/JS.
- **State what you actually tested on** in your PR (for example *"built and
  tested empty-belt on Elite 900"* or *"compiled only, not yet walked on"*).

Read [SAFETY.md](SAFETY.md) before changing belt or incline control code.

## Code style

Nothing rigid. Two habits that keep this codebase manageable:

- **Explain why in comments, not just what.** Hardware quirks like *"ActualKph
  reads 0.00 at every speed"* or *"this console boots with RTC at 2010"* aren't
  obvious from the code alone.
- **Put context in commit messages** so it's clear later why a change was made.

## Expectations

This is a hobby project maintained around a single treadmill, so replies may be
slow. If I go quiet on a PR or issue, feel free to nudge me, or fork it and
keep going under Apache-2.0.
