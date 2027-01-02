# STRIDE 1.1.0

Happy New Year! This one is all about intervals.

## Intervals

- **Speed, Hills or Both**, from a gentle start to Norwegian 4x4, or set your own.
- **Open.** You press WORK and RECOVER whenever you like.
- **Heart rate.** Your heart rate sets the speed, the incline or both. You need a strap for this one.

They're in all seven interfaces.

![A heart rate interval in the Original interface, with 1:49 of work left](https://raw.githubusercontent.com/keranm/strideApp/main/docs/screenshots/intervals-work.webp)

| Choose what changes | Let your heart rate set it |
|---|---|
| ![Speed, Hills, Both, Open or Heart rate](https://raw.githubusercontent.com/keranm/strideApp/main/docs/screenshots/intervals-kinds.webp) | ![Heart rate targets, speeds, times and rounds](https://raw.githubusercontent.com/keranm/strideApp/main/docs/screenshots/intervals-heart.webp) |

**The belt changes speed by itself in most of these.** STRIDE asks for your top speed the first time and won't go past it by itself. Please read the [safety notes](https://github.com/keranm/strideApp/blob/main/SAFETY.md) before your first one.

## Also new

- **My favourite.** Save a workout from its summary and start it again with one tap.
- **A spoken coach.** Charlotte or Tom count you in and cheer you on, with no Home Assistant needed. It's on to begin with. Choose a voice or turn it off in Settings, under Coach.
- **New version notices.** STRIDE tells you on the first screen when there's a new release. You can dismiss it, or turn it off in Settings, under About.
- **Stride Form**, my iPhone app, is open for testing. [Find out more](https://github.com/keranm/strideApp/discussions/45).

## Fixed

- If STRIDE crashes mid-workout, it now tells the belt to stop first. On Gen 7 it does the same if it freezes. I've tested the crash stop on my own C 1750, but neither has been tried on a Gen 7 yet. It can't catch everything, so always wear the safety key. Thank you @prizzyizzle for the report.
- Some Gen 7 treadmills wouldn't start the belt after being switched off at the wall. Thank you @iamernie for finding it and fixing it.
- STRIDE could close the USB question itself when the treadmill started up. Thank you @AdamJWood and @mindstormmaster1 for the reports.
- RESUME works after a second press of the red button.
- A button pressed at just the wrong moment is no longer missed.
- Pulling the safety key while paused now means you start again from slow.

## Install

```sh
adb install -r stride-v1.1.0.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

This installs over any release from v0.9.0 and keeps your settings. New here? Start with the [install guide](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md).
