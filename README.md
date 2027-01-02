# STRIDE v1.1

**Use your NordicTrack or ProForm treadmill without the bundled iFit subscription.**

STRIDE replaces the software on the treadmill's screen allowing you to get on, press start and work out: no login, no subscription, no internet connection.

https://github.com/user-attachments/assets/0b8fd0aa-ee65-4d66-b722-a7cb2e337014

- **Seven new interfaces**, from an instrument panel to torn paper to a painted trail
  that lights up as you go. [See them all](docs/GALLERY.md).
- **Manual and guided workouts.** Guided workouts adjust the incline for you.
- **Intervals** by speed, hills or both, at the press of a button, or steered by your heart rate.
- **Run your own routes.** Drop a GPX file from Strava or Garmin into [theidea.works/stride/routes](https://theidea.works/stride/routes/), type the code it gives you into the treadmill, and the deck follows the hills.
- **A customisable cool-down** that brings your pace down over 2, 3 or 5 minutes and gracefully stops the belt.
- **A coach on the console** for when you need a little extra encouragement. It calls the next hill, marks your splits, monitors your heart rate and compares you with your last workout.
- **Heart rate** from a Bluetooth chest strap, with your time in each zone.
- **Zwift and other fitness apps** over Bluetooth.
- **Home Assistant**, if you use it - opens up more features like a voice for your coach.
- **Looking for Testers**, Stride Form an iOS companion app that syncs (bi-directionally) with Apple Health and can use your iPhone camera to analyse and track your form, giving real time tips for display on your treadmill screen. (see below)

**[Install it](docs/INSTALL.md)** · **[Use it](docs/USING.md)** ·
**[Download the latest release](https://github.com/keranm/strideApp/releases/latest)**

> ⚠️ **STRIDE drives a motorised treadmill.** Clip on the safety key and read
> [SAFETY.md](SAFETY.md) first.

## Intervals

![A heart rate interval in the Original interface, with 1:49 of work left](docs/screenshots/intervals-work.webp)

| Choose what changes | Pick a program | Or let your heart rate set it |
|---|---|---|
| ![Speed, Hills, Both, Open or Heart rate](docs/screenshots/intervals-kinds.webp) | ![Interval walking, One on one off, Norwegian 4x4 or Custom](docs/screenshots/intervals-programs.webp) | ![Heart rate targets, speeds, times and rounds](docs/screenshots/intervals-heart.webp) |

[How intervals work](docs/USING.md#intervals)

---

## Why I built it

I got tired of iFit on my NordicTrack. All I wanted was to get on and walk or run without being nagged to subscribe. The console turned out to be an Android tablet talking to a separate motor board over USB, so I replaced the software on the tablet and left the motor board alone. There's a
[full write-up on my blog](https://theidea.works/blog/jailbreak-nordictrack-treadmill/).

It's a hobby project, and most of it is written with AI tools such as Claude Code. If that's not for you, that's fine. If you want to fork it and put your own fingerprints all over it, please do.

## Will it work on my treadmill?

If it's a NordicTrack or ProForm with an Android screen, probably. Thanks to our growing community STRIDE has been tested on these:

| Android Version | Hardware |
|---|---|
| **Android 9** (Gen 6) | <ul><li>NordicTrack C 1750</li><li>NordicTrack T 8.5 S</li><li>NordicTrack T 7.5 S</li><li>NordicTrack Elite 1000</li><li>NordicTrack X22i</li></ul> |
| **Android 7** | <ul><li>NordicTrack Elite 900</li><li>NordicTrack X22i</li><li>NordicTrack C 1750 (Gen 5)</li><li>ProForm City T7</li><li>ProForm 600i</li><li>ProForm PFTL79720</li></ul> |
| **Android 13** (Gen 7) | <ul><li>NordicTrack X22i</li><li>NordicTrack T10</li><li>NordicTrack T Series 9</li></ul> |

[treadmills/](treadmills/README.md) has the details for each one. If yours isn't there, [`usbprobe`](docs/INSTALL.md#16-identify-your-motor-board) tells you which motor board you have without moving anything. Please [send me what it says](https://github.com/keranm/strideApp/issues/new/choose), whether STRIDE works or not.

## Installing

Allow about an hour. [docs/INSTALL.md](docs/INSTALL.md) covers every step:

1. Factory reset the console and keep it off Wi-Fi.
2. Get into privileged mode and stop iFit from starting.
3. Turn on ADB over Wi-Fi.
4. Run [`tools/unchain.sh`](tools/unchain.sh) from your computer.
5. Install the STRIDE APK.

You can also point an AI coding tool at this repo, give it your treadmill's IP address and ask it to follow the guide. That's how I've done most of my own setups.

A factory reset puts iFit back.

## Home Assistant

Enter your MQTT broker in **Settings → Home Assistant** and a Treadmill device appears, with speed, incline, distance, time, heart rate and calories. Each person gets a device of their own after their first workout. There's nothing to install from HACS.

The scripts in [`homeassistant/`](homeassistant) are extras: a spoken coach, reminders, a health dashboard, and weekly and monthly totals. [Part 2 of the install guide](docs/INSTALL.md#part-2-home-assistant-optional) sets them up.

## iPhone

![Stride Form on three iPhones: your form, how you land and your routes](docs/screenshots/stride-form.webp)

Stride Form is the iPhone app for STRIDE, and it's open for testing. It watches your running form through the camera and sends tips to the coach on your treadmill. It also shares your Apple Health details with the coach, saves your workouts and turns your outdoor runs and walks into routes.

To try it, turn on Phone link in Settings, under Who works out, then join on TestFlight (https://testflight.apple.com/join/NYpts8Wn).

## Support STRIDE

STRIDE is free. If you'd like to support this project you can [Sponsor it via GitHub](https://github.com/sponsors/keranm) or shout me [a coffee](https://paypal.me/keranmckenzie/5USD), [a beer](https://paypal.me/keranmckenzie/10USD) or [some AI Tokens](https://paypal.me/keranmckenzie/20USD) via PayPal. Any support is greatly appreciated.

## What's in this repo

| | |
|---|---|
| [`console/stride`](console/stride) | The app that runs on the treadmill. Kotlin talks to the motor board; the interfaces are HTML. |
| [`console/usbprobe`](console/usbprobe) | A read-only app that identifies your motor board. |
| [`homeassistant/`](homeassistant) | Optional Home Assistant scripts. |
| [`protocol/`](protocol) | How the [FitPro 1](protocol/FITPRO_PROTOCOL.md) and [FitPro 2](protocol/FITPRO2_PROTOCOL.md) motor boards talk. |
| [`treadmills/`](treadmills/README.md) | Every machine it's been tried on. |

[CONTRIBUTING.md](CONTRIBUTING.md) covers building it, and working on the interfaces in a desktop browser with no treadmill attached.

---

## Thanks

STRIDE started on one treadmill. These people got it running on the rest.

**Code and fixes**

- @[foolishsailor](https://github.com/foolishsailor): Gen 7 support. The FitPro 2 protocol, the stall watchdog and the first treadmill pages.
- @[alez0101](https://github.com/alez0101): Android 7 support, smaller screens, and the ProForm City T7.
- @[alecplumb](https://github.com/alecplumb): the fix for belts that wouldn't start after sitting idle, the first tests, and the Elite 900.
- @[mikelboi87](https://github.com/mikelboi87): the fix for boards that ignored a stop, the console's own Stop button, and the ProForm PFTL79720.
- @[jaydeebee](https://github.com/jaydeebee): incline trainers, and what a paused board will accept.
- @[AdamJWood](https://github.com/AdamJWood): screen sleep, waking up, the USB permission question, and the T 8.5 S.
- @[briancnolan](https://github.com/briancnolan): miles on every screen, and the Elite 1000.
- @[SpencerBaker](https://github.com/SpencerBaker): safety catches, safer handling of names, and the ProForm 600i.
- @[ivanbusquets](https://github.com/ivanbusquets): older web engines, and the 2021 C 1750.
- @[akaroth](https://github.com/akaroth): the T 7.5 S and its page, and asking for a gentler stop.
- @[iamernie](https://github.com/iamernie): the fix for Gen 7 belts that wouldn't start after a power cut, and the T10.

**Testing, reports and answers**

- @[geoeng](https://github.com/geoeng): the Gen 5 C 1750, the console button codes, and finding out what the belt does when the app goes away.
- @[gregaiello](https://github.com/gregaiello): the Gen 6 X22i, and gauges that fit its range.
- @[thufer2002](https://github.com/thufer2002): patient testing on a Gen 7 C 2450.
- @[jackxuhong](https://github.com/jackxuhong): the first Elite 900 report.
- @[Stack9000](https://github.com/Stack9000): the T Series 9, and testing the Gen 7 power cut fix on it.
- @[hotmonster](https://github.com/hotmonster): help tracking down USB write failures.
- @[Hamishsw](https://github.com/Hamishsw): looking into the X24.

**Other projects**

- [nordictrack-ftms-bridge](https://github.com/ciarancoffey/nordictrack-ftms-bridge) by @[ciarancoffey](https://github.com/ciarancoffey) showed that an iFit console can be a Bluetooth fitness machine. I wrote STRIDE's version from the Bluetooth spec.
- I looked at how the forks by @[Scott-Ain](https://github.com/Scott-Ain/strideApp) and @[1h8fulkat](https://github.com/1h8fulkat/strideApp) handle a cool-down before building mine.
- The first steps of the install guide come from a community NordicTrack Gen 6 modding guide. If you know who wrote it, [tell me](https://github.com/keranm/strideApp/issues) and I'll add them here.

---

## Licence

[Apache-2.0](LICENSE), with no warranty. Published by [The Idea Works](https://theidea.works).

STRIDE isn't affiliated with or endorsed by iFIT, NordicTrack, ProForm, Apple or Home Assistant, and contains none of their code. Trademarks belong to their owners.
