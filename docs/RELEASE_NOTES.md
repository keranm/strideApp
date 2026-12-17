# STRIDE v0.9.0

Gen 7 (FitPro 2), Android 7 consoles, incline trainers, miles/km across every
screen, and a round of real-world safety and reliability fixes from the
community.

**Read [SAFETY.md](https://github.com/keranm/strideApp/blob/main/SAFETY.md)
first.** This software drives a motorised treadmill. The safety key remains the
emergency stop; STRIDE is not what stops the belt.

---

## Gen 7 / FitPro 2 support (Android 13)

STRIDE now drives Gen 7 consoles with the `iFIT-LargeX` motor board (USB
`0x213C`/`0x0003`), documented in
[`protocol/FITPRO2_PROTOCOL.md`](https://github.com/keranm/strideApp/blob/main/protocol/FITPRO2_PROTOCOL.md)
and proved on a Gen 7 NordicTrack X22i incline trainer.

- **Strict protocol separation & allow-list:** `FitProConnection` enforces the
  protocol boundary by USB product ID so FitPro 1 frames can never reach a
  FitPro 2 board, and `FitPro2.kt` only allows writes to speed, incline, and
  workout state.
- **Shared safety logic:** `FitPro2Board` adapts FitPro 2 telemetry into the
  existing poll loop so ramps, clamping, `enforceStopped`, and the safety-key
  latch work the same way across both generations.
- **Stall watchdog (FitPro 2):** A dedicated watchdog thread releases the USB
  interface (stopping the belt) if the poll loop stalls for 3 seconds
  mid-workout.
- **Android 12+ fixes:** Mutable USB permission `PendingIntent`, safe
  `SecurityException` handling in `Ftms.start()`, `KioskReceiver` for consoles
  that refuse `pm enable`, and updated `tools/unchain.sh` (Wireless debugging
  pairing, `com.ifit.glassos_service` disabling on both Gen 6 and Gen 7, and
  `SYSTEM_ALERT_WINDOW` for boot autostart).
- **Hardware catalogue:** New [`treadmills/`](https://github.com/keranm/strideApp/blob/main/treadmills/README.md)
  directory tracking confirmed generations and models, plus Gen 7 and Windows
  sections in `docs/INSTALL.md`.

Thanks to [@foolishsailor](https://github.com/foolishsailor) (#3).

## Android 7 consoles, older WebViews & smaller screens

- **`minSdk` lowered from 28 to 24** for both `stride` and `usbprobe`, with an
  API 26 guard on `AudioAttributes.USAGE_ASSISTANT` in `CoachVoice`
  ([@alez0101](https://github.com/alez0101), #7).
- **Chromium 51 / WebView 74 compatibility without a bundled browser engine:**
  Removed all nullish-coalescing (`??`) operators in `original.html` and added
  light-DOM `#stride-settings` CSS scoping when `attachShadow` is absent, so
  Android 7 and older Android 9 consoles run the same small APK
  ([@ivanbusquets](https://github.com/ivanbusquets) #1,
  [@mikelboi87](https://github.com/mikelboi87) #17).
- **1024×600 console panels:** All five interfaces now scale down cleanly to
  fit smaller panels without changing 1280×800 displays
  ([@alez0101](https://github.com/alez0101), #8).

## FitPro 1 safety & broader board support

Community hardware testing surfaced real FitPro 1 firmware differences across
NordicTrack and ProForm boards that the C 1750 masked:

- **Stop reliability fix:** `decelStep()`, `enforceStopped()`, `pause()`, and
  `finishWorkout()` now send `WORKOUT_MODE = PAUSE` alone rather than bundling
  `KPH = 0.0` in the same frame — preventing boards that reject `KPH 0` from
  dropping the entire stop command ([@jackxuhong](https://github.com/jackxuhong)
  #4, [@mikelboi87](https://github.com/mikelboi87) #17).
- **`HOME` during cool-down:** Pressing Home while the belt is still moving now
  sends `PAUSE` and waits for the belt to stop before sending `IDLE`, avoiding
  false runaway incidents ([@foolishsailor](https://github.com/foolishsailor), #3).
- **Incline trainers (device `0x05`):** Board discovery now tries `4`, `5`
  (`INCLINE_TRAINER`), then `2`, treats `securityBlock` as a valid discovery
  response, and retries slow-enumerating boards
  ([@jaydeebee](https://github.com/jaydeebee), #19/#20).
- **Cold-start interlock:** Clears `IDLE_MODE_LOCKOUT` (field 95) to `0` before
  belt-starting writes on FitPro 1 boards that relock after idling out
  ([@alecplumb](https://github.com/alecplumb), #13/#14).
- **Adaptive FitPro 1 mode routing & physical STOP:** Follows genuine
  board-side transitions into `PAUSE` (physical STOP key), adds a fast
  `boardDrivenKph()` runaway check with a 3 s stop grace period, and
  automatically falls back to `Pause → Results → Idle` (keeping lone `GRADE`
  writes intact so incline trainers can still level while paused), `Resume(13)`,
  or atomic `{KPH, GRADE, WARM_UP} → Running` when a board refuses direct
  transitions ([@mikelboi87](https://github.com/mikelboi87) #17,
  [@jaydeebee](https://github.com/jaydeebee) #19,
  [@SpencerBaker](https://github.com/SpencerBaker) #15).

## Miles / Kilometres & UI polish

- **Units setting works everywhere:** Switching **Settings → Display → Units**
  to Miles now updates speed, distance, targets, suggestions, warm-up stepper,
  board limits, and route cards across all five UIs and Settings, with clean
  `0.1 mph` SPEED +/- stepping ([@briancnolan](https://github.com/briancnolan)
  #11, [@alez0101](https://github.com/alez0101) #9,
  [@mikelboi87](https://github.com/mikelboi87) #17).
- **Dynamic board gauge ranges:** Speed and incline gauges/sparklines in
  `original` and `cluster` now scale to the board's reported limits (e.g.
  −6 to +40 % on X22i) instead of hardcoding C 1750 values
  ([@gregaiello](https://github.com/gregaiello) #12,
  [@mikelboi87](https://github.com/mikelboi87) #17).
- **Escaped profile names:** Walker names are HTML-escaped in all five people
  pickers and Settings ([@SpencerBaker](https://github.com/SpencerBaker), #15).

## Reliability, Home Assistant & tests

- **Wake brightness:** Waking from screen sleep restores STRIDE's configured
  brightness instead of system default (which could be 0)
  ([@AdamJWood](https://github.com/AdamJWood), #22/#26).
- **Sleep underneath Settings:** Settings closes automatically before the
  screen sleeps so taps always wake the panel
  ([@AdamJWood](https://github.com/AdamJWood), #23/#27).
- **USB permission retry at boot:** Retries the USB permission dialog if
  `BootReceiver` sweeps it away at boot, with focus-based deduplication
  ([@AdamJWood](https://github.com/AdamJWood), #24/#28).
- **Honest MQTT device model:** Stops hardcoding `"C1750"` in Home Assistant
  MQTT discovery and uses the board's reported model when available
  ([@AdamJWood](https://github.com/AdamJWood), #25).
- **Off-device unit tests:** Added 45 JVM JUnit tests (`FitProTest` and
  `FitPro2Test`) covering FitPro 1 and FitPro 2 framing, decoding, security,
  and write allow-lists ([@alecplumb](https://github.com/alecplumb), #14).

---

## Install

Download `stride-v0.9.0.apk` below:

```sh
adb install -r stride-v0.9.0.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

Upgrading from v0.8.0 keeps your settings, people, routes, and workout history.
Getting `adb` onto the console in the first place is covered in
[docs/INSTALL.md](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md).

Every release here is signed with the same certificate, SHA-256
`274a6f2e308df50e1e4219f5bd1f4aca5fda8ccd5feccc7c52579c0c8dd302e8`. Check with
`apksigner verify --print-certs stride-v0.9.0.apk`.

The build ships with no broker credentials. Everything is configured on the
console, and STRIDE runs standalone with no network at all.

## What is confirmed

See [`treadmills/README.md`](https://github.com/keranm/strideApp/blob/main/treadmills/README.md)
for the full matrix. Confirmed across:

- **Gen 6 / Android 9 (FitPro 1):** NordicTrack C 1750 (this release verified on
  hardware), T 8.5 S, Elite 1000, Commercial X22i
- **Android 7 (FitPro 1):** NordicTrack Elite 900, X22i (`0x05`), ProForm City
  T7, SMART Performance 600i, PFTL79720
- **Gen 7 / Android 13 (FitPro 2):** NordicTrack X22i (`ETNT39225-INT`)

[Say what happened](https://github.com/keranm/strideApp/issues) on your machine
either way.

## Known limits

- Gen 7 fan control is not mapped yet (tile stays local).
- On Gen 7, if the *entire* app process freezes (watchdog thread included), the
  belt runs on until the safety key is pulled.
- `Belt Short Of Pace` compares the setpoint against the drive-roller odometer
  and cannot detect a belt slipping over the roller itself.
- Android 7 WebView 51 compatibility is based on the lightweight JS/CSS fixes
  proved on MP10-ARGON — feedback from Elite 900 / 600i consoles is welcome on
  #13.
