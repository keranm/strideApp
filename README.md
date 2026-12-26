# STRIDE

**A replacement console app for NordicTrack and ProForm treadmills so you can run your own hardware without an iFit subscription.**

**Please note**: This is a hobby project by one person and AI coding tools such as Claude Code, Antigravity etc. Please don't get upset at that. These tools are enabling me to be able to do something I've dreamed of doing for a few years but didn't have the ability. Now I'm able to walk/run on my own physical hardware that I bought without it having someone else's subscription software on it. If you don't like that 90% of this was coded with AI tools - then this isn't the project for you. If you want to fork this, put your fingerprints all over it ... please do, I'd welcome that!

> ### 🚧 A hobby project where the factory reset has saved me more than once
>
> I use STRIDE daily on my own treadmill, and a few people in the community
> have it running on other NordicTrack and ProForm models across Android 7, 9
> and 13. Hardware and firmware still vary a lot between models and years, so
> nothing here is officially supported and you install it at your own risk. If
> something goes wrong, a factory reset puts the original iFit software back
> (and I've relied on that plenty of times while building this).
>
> Have a look through the code, check [treadmills/](treadmills/README.md) and
> the [protocol notes](protocol/FITPRO_PROTOCOL.md), and let us know what board
> your treadmill has.

> ⚠️ **This drives a motorised treadmill.** Please read [SAFETY.md](SAFETY.md)
> before installing anything. Your physical safety key is still the real
> emergency stop and cuts the motor directly. STRIDE can adjust the incline
> automatically during guided workouts, while speed is only ever suggested so
> you stay in control of how fast the belt goes.

> **Gen 7 support:** The jailbreak works on Gen 7 consoles as well, and STRIDE
> supports the newer [FitPro 2](protocol/FITPRO2_PROTOCOL.md) motor board
> protocol. It has been tested on a Gen 7 NordicTrack X22i running August 2026
> iFit builds (empty belt first, then walked on). The Gen 7 differences are
> marked throughout [INSTALL.md](docs/INSTALL.md). Only one Gen 7 machine has
> been reported so far, so take it carefully.

I got tired of dealing with iFit on my NordicTrack. All I wanted was to get on
and walk or run without being nagged to subscribe. It turned out the console is
just an Android tablet connected to a separate motor controller board over USB,
so I replaced the software on the tablet and left the motor board alone.

The treadmill now works locally with no login, no subscription, and no internet
connection required. If you use Home Assistant, all of your workout stats can
show up there automatically over MQTT as well. There is also a
[full write-up on my blog](https://theidea.works/blog/jailbreak-nordictrack-treadmill/)
covering how the jailbreak works if you'd rather read the backstory than a step
by step guide.

The latest release is **[v0.9.5](https://github.com/keranm/strideApp/releases/latest)**.
It includes a built-in on-console workout coach (no cloud or LLM needed),
optional spoken voice through Home Assistant and Piper TTS, two-stage screen
sleep, Bluetooth FTMS for pairing with Zwift, and support for Android 7 to 13
consoles including incline trainers (`0x05`) and Gen 7 / FitPro 2 boards.

![STRIDE on a NordicTrack console](docs/screenshots/oval-original.png)

**[More screenshots →](docs/GALLERY.md)**

---

## What's in this repo

| | |
|---|---|
| **`console/`** | The Android app that runs on the treadmill screen. It talks to the motor board over USB, controls the incline, runs guided workouts, coaches you locally, and includes five different screen layouts to pick from. |
| **`homeassistant/`** | Optional scripts for spoken TTS coaching, reflective notifications, reminders, and a health dashboard. You don't need any of these just to get your treadmill sensors into Home Assistant. |
| **`protocol/`** | Notes on the [FitPro serial protocol](protocol/FITPRO_PROTOCOL.md) and the newer Gen 7 [FitPro 2](protocol/FITPRO2_PROTOCOL.md) protocol. Good starting point if you're figuring out a different model. |
| **`treadmills/`** | Confirmed hardware pages grouped by generation and model, listing boards, ranges, quirks, and what has been tested. |

There used to be an `ios/` folder in this repo for syncing Apple Health into
Home Assistant. That grew into its own project,
**[AH for HA](https://github.com/keranm/ah-for-ha)**, since plenty of people
want Apple Health in Home Assistant without owning a treadmill. STRIDE can still
replay outdoor walks as gradient profiles on the deck if you publish them over
MQTT.

**An iPhone app is on its way.** Stride Companion will be released on the App
Store. The console already has its side of the connection (`PhoneLink.kt`),
which is off until you turn it on in **Settings → Who works out**. It can't start,
stop or change the belt.

---

## Using it with Home Assistant

You don't need a custom integration or HACS component to connect the treadmill.
Just enter your MQTT broker details in **Settings → Home Assistant** on the
console and a **Treadmill** device will appear automatically via MQTT discovery
with speed, incline, distance, elapsed time, heart rate, calories, mode, and
workout state (plus a separate device per person once they log a walk).

From there you can build whatever Home Assistant dashboard you like. The scripts
in `homeassistant/` are optional extras if you want spoken Piper voice coaching,
reminders, or a starter health dashboard.

---

## Will it work on my treadmill?

If you have a NordicTrack or ProForm treadmill with an Android console you can
reach over `adb` and a FitPro 1 or FitPro 2 USB motor board, there's a good
chance it will work.

I built this on my **Gen 6 NordicTrack C 1750** (Android 9, FitPro `0x04`, -3%
to +12% incline, 1.6 to 20 km/h). Community members have since tested it on a
range of models across **Android 7, 9, and 13**:

- **Gen 6 / Android 9 (FitPro 1):** NordicTrack C 1750, T 8.5 S, Elite 1000, Commercial X22i
- **Android 7 consoles (FitPro 1, `minSdk 24`):** NordicTrack Elite 900, X22i (`0x05` incline trainer, -6% to +40%), ProForm City T7, SMART Performance 600i, PFTL79720
- **Gen 7 / Android 13 (FitPro 2):** NordicTrack X22i (`ETNT39225-INT`, -6% to +40%, 1.5 to 20 km/h)

Check **[treadmills/](treadmills/README.md)** for the full list of tested
machines and their quirks. Getting `adb` access is usually the part that varies
most by model and firmware year.

There is also a read-only test app in [`console/usbprobe`](console/usbprobe)
that checks what motor board you have (supporting both FitPro 1 and FitPro 2)
without sending any movement commands. You install it once you have ADB working
and iFit out of the way (step 6 below).

**Please open an issue or PR in `treadmills/` with whatever `usbprobe` reports**,
whether it worked or not. Every hardware report helps the next person figure out
their machine.

---

## Installing

**[docs/INSTALL.md](docs/INSTALL.md)** walks through every step for both Gen 6
(Android 7–9) and Gen 7 (Android 13). Please read the safety note at the top of
this page before you begin.

The short version:

1. **Factory reset the console** and keep it offline for now.
2. **Enter privileged mode.** Tap an empty spot ten times, wait seven seconds,
   tap ten more times, and enter the response code for the challenge shown.
3. **Disable iFit Admin** (`com.ifit.eru`) by force-stopping it and revoking its
   two special permissions, then force-stop and uninstall iFit
   (`com.ifit.standalone`).
4. **Turn on ADB over Wi-Fi.** Tap Build number seven times, enable USB
   debugging, and connect to your Wi-Fi.
5. **Run [`tools/unchain.sh`](tools/unchain.sh)** to disable the remaining iFit
   packages and install a launcher.
6. **Check your motor board** using [`console/usbprobe`](console/usbprobe) (read-only)
   and share what it finds.
7. **Install STRIDE** either by downloading the signed APK from
   [the latest release](https://github.com/keranm/strideApp/releases/latest)
   and running `adb install -r`, or by building it yourself with
   `console/stride/run.sh`. Stick to whichever one you choose, because they use
   different signing keys and switching later requires uninstalling (which wipes
   your saved settings and history).
8. **Optional:** enter your MQTT broker details on the console if you want Home
   Assistant sensors, and follow [docs/INSTALL.md](docs/INSTALL.md#part-2-home-assistant)
   if you want spoken Piper voice coaching.

If you stop after step 7, you have a working standalone treadmill with no
subscription and nothing needed on Home Assistant.

If you'd rather have an AI coding tool drive the ADB steps for you, you can
point it at this repo with your treadmill's IP address and ask it to follow the
install guide. That's how I've done most of my own setups.

---

## Configuration

**On the treadmill:** Everything for day-to-day use is configured right on the
screen under Settings (people, units, warm-up and cool-down, coach preferences,
heart-rate strap, display brightness/sleep, and MQTT broker). You don't need to
edit config files or rebuild the app to change settings.

**On Home Assistant (optional):** All of the scripts in `homeassistant/` read
from one file:

```sh
cp homeassistant/stride.conf.example homeassistant/stride.conf
```

Every setting is explained in the example file. Leave anything blank if you
don't have that sensor (no scale, no blood pressure cuff, etc.) and the scripts
will simply ignore it.

- `coach_tts_engine` is optional. By default `stride_coach_live.py` looks for
  local `tts.piper` (no LLM or API credits needed) and falls back to Google
  Translate if Piper isn't installed.
- `coach_ai_task` is only needed if you also want the optional reflective LLM
  notifications (`stride_coach_llm.py`) or want an LLM to rewrite live coach
  lines (`stride_coach_live.py --llm`).

**Weekly and monthly totals:** Copy
[`homeassistant/packages/stride.yaml`](homeassistant/packages/stride.yaml) into
your Home Assistant config. Because the console resets its session distance on
each workout, Home Assistant handles accumulating daily, weekly, and monthly
totals (and sets up the helper entities for reminders).

---

## How it works under the hood

A few architectural details that help explain why things are built the way they
are:

- **Kotlin handles the hardware, HTML handles the display.** The five screen
  layouts are plain HTML/JS running inside a WebView, which makes them easy to
  tweak in a desktop browser. Every speed or incline button press goes through
  Kotlin first, where it gets clamped to the physical limits the motor board
  reported at startup so a UI bug can never request something unsafe.
- **Built-in on-console coaching, with optional Home Assistant voice.** The
  in-workout coach runs locally on the console with no internet or LLM needed.
  It announces upcoming hills and drops with their durations, notices when you
  hold pace over a steep climb, tracks 1-minute heart-rate recovery and cardiac
  drift, compares splits and pacing against your past runs in `history.json`,
  and saves a per-workout log to `coach_log.json`. If you want spoken audio,
  `stride_coach_live.py` can send those lines straight through local **Piper
  TTS** in Home Assistant (pre-triggered 5.5 seconds early so audio and the
  on-screen ribbon land together).
- **Two-stage screen sleep across all layouts.** After your configured `Sleep
  after` time, the console dims to a clock, then two minutes later hides the
  clock, pauses 5 Hz idle UI repaints, and drops the backlight to the panel's
  lowest safe level (`1/255`) so it stays dark while still waking on a single
  tap.
- **Stale health metrics are ignored.** On the optional Home Assistant side,
  daily sensors that reset at midnight aren't passed to the reflective coach if
  they haven't updated yet today, so it doesn't accidentally quote yesterday's
  totals as today's.
- **Profiles are per person.** Workout history, coaching, and Home Assistant
  publishing are configured per user. Guest sessions get a summary at the end
  and aren't recorded.

---

## Forking and contributing

STRIDE is licensed under [Apache-2.0](LICENSE), so feel free to fork it, change
it, or build on it however you want without asking.

The most helpful thing you can contribute back is a hardware report for your
treadmill (working or not). Community reports have already grown the tested list
from one machine to nine. You can use the
[issue template](https://github.com/keranm/strideApp/issues/new/choose) or add a
page using [`treadmills/TEMPLATE.md`](treadmills/TEMPLATE.md).

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to set up a build environment,
how to preview the HTML layouts in a desktop browser without a treadmill, and
the safety rules to keep in mind if you edit anything that controls the belt.

---

## Thanks

**[nordictrack-ftms-bridge](https://github.com/ciarancoffey/nordictrack-ftms-bridge)**
by @[ciarancoffey](https://github.com/ciarancoffey). A couple of folks on Reddit
asked whether STRIDE could speak FTMS so it could pair with Zwift, and taking a
look at Ciaran's project showed that an iFit Android console really can act as a
Bluetooth LE peripheral. Using that as inspiration, I built a fresh FTMS
implementation here from the Bluetooth SIG spec (his project is AGPL-3.0 and
STRIDE is Apache-2.0, so no code was copied across).

The install guide's [credit section](docs/INSTALL.md#credit) also acknowledges
the community Gen 6 modding guide that steps 1.1 to 1.4 are based on.

Big thanks as well to everyone in the community whose hardware reports, protocol
notes, safety catches, and pull requests helped shape v0.9.0 and beyond,
especially @[foolishsailor](https://github.com/foolishsailor),
@[AdamJWood](https://github.com/AdamJWood),
@[jaydeebee](https://github.com/jaydeebee),
@[alez0101](https://github.com/alez0101),
@[briancnolan](https://github.com/briancnolan),
@[alecplumb](https://github.com/alecplumb),
@[mikelboi87](https://github.com/mikelboi87),
@[SpencerBaker](https://github.com/SpencerBaker),
@[jackxuhong](https://github.com/jackxuhong),
@[ivanbusquets](https://github.com/ivanbusquets), and
@[gregaiello](https://github.com/gregaiello).

---

## Licence

[Apache-2.0](LICENSE). No warranty, and please read [SAFETY.md](SAFETY.md).

STRIDE is an independent project built for compatibility with hardware its
authors own. It is not affiliated with or endorsed by iFIT, ICON Health &
Fitness, NordicTrack, ProForm, Apple, or Home Assistant. Trademarks belong to
their owners and are only used here to describe what this works with, and this
repository does not contain any code from those companies.
