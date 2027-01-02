# Treadmills

What is known about each NordicTrack console generation, and about each
machine STRIDE has actually been run on.

The install guide is the how-to. These pages are the "what will I find"
reference: which board, which protocol, which quirks, and what was tested.

## Generations

| Generation | Android | Motor board | Protocol | STRIDE | Page |
|---|---|---|---|---|---|
| Gen 6 (and older Android 7 consoles) | 7 / 9 | FitPro, USB `0x213C`/`0x0002` | [FitPro 1](../protocol/FITPRO_PROTOCOL.md) | In daily use across multiple models | [gen6.md](gen6.md) |
| Gen 7 | 13 | iFIT-LargeX, USB `0x213C`/`0x0003` | [FitPro 2](../protocol/FITPRO2_PROTOCOL.md) | Walked on | [gen7.md](gen7.md) |

To find yours: **Settings → Equipment info** on the iFit console shows
*Generation*. Or look at **Settings → About tablet** (or **About phone**) **→ Build number**: `EKA2_…`
has been Gen 6, `VKX1_…` Gen 7.

## Machines

| Machine | Generation | Type | Status | Page |
|---|---|---|---|---|
| NordicTrack C 1750 | Gen 6 (Android 9) | Treadmill (`0x04`) | Daily use since 2026 | [nordictrack-c1750-gen6.md](nordictrack-c1750-gen6.md) |
| NordicTrack C 1750 (402977) | Gen 5 (Android 7.0) | Treadmill (`0x04`, −3..15 %) | Run on, with a modified fork of STRIDE (#31) | — |
| NordicTrack T 8.5 S (`NTL11219A`) | Gen 6 (Android 9) | Treadmill (`0x04`) | Daily use (reported in #21) | — |
| NordicTrack T 7.5 S | Gen 6 (Android 9) | Treadmill (`0x04`, 0..12 %) | Walked on (#29) | [nordictrack-t75s-gen6.md](nordictrack-t75s-gen6.md) |
| NordicTrack Elite 1000 | Gen 6 (Android 9) | Treadmill (`0x04`) | Working once `glassos_service` disabled (#10) | — |
| NordicTrack X22i (`NTL29019.0`) | Gen 6 (Android 7.1.2 / 9) | Incline trainer (`0x05`, −6..40 %) | Walked on (#12, #19) | — |
| NordicTrack Elite 900 (`NTL89121`) | Android 7.0 | Treadmill (`0x04`, 0..12 %) | Walked on (#4, #13) | — |
| ProForm City T7 (`PFTL79620.0`) | Android 7.0 | Treadmill (`0x04`, 0..10 %) | Daily use (#6) | — |
| ProForm SMART Performance 600i (`PFTL79518`) | Android 7.0 | Treadmill (`0x04`, 0..10 %) | Working (#15) | — |
| ProForm `PFTL79720` (MP10-ARGON) | Android 7.0 | Treadmill (`0x04`, 0..12 %) | Walked on (#16) | — |
| NordicTrack EXP 7i | Android 7.0 (`argon_20180915`) | Treadmill (0..12 %, 0.5..12 mph) | Several workouts done (#37) | — |
| NordicTrack X22i (`ETNT39225-INT`) | Gen 7 (Android 13) | Incline trainer (FitPro 2) | Walked on, October 2026 | [nordictrack-x22i-gen7.md](nordictrack-x22i-gen7.md) |
| NordicTrack T10 (`ETNT15425`) | Gen 7 (Android 13) | Treadmill (FitPro 2, 0..12 %) | Works, tested with an empty belt (#42) | — |
| NordicTrack T Series 9 (`NTL15725CW`, board `ETNT15425`) | Gen 7 (Android 13) | Treadmill (FitPro 2) | Belt, pause and safety key work with the power cut fix in 1.1.0 (#43) | — |
| NordicTrack C 2450 | Gen 7 (Android 13) | Treadmill (FitPro 2) | Connects; belt not confirmed yet (#5) | — |

## Add yours

Copy [TEMPLATE.md](TEMPLATE.md) to `<brand>-<model>-gen<n>.md`, fill in what
you know, and open a pull request. "I got as far as privileged mode and then
it stopped" is a useful page. A list of machines where it works is only as
good as the list of machines where it doesn't.

**Leave out anything that identifies your console:** serial numbers, the
brainboard serial, the console UUID, MAC and IP addresses. Model, part numbers,
software versions and ranges are what's useful, and they're the same on every
unit of that model.
