# STRIDE

**Replace the iFit software on a NordicTrack treadmill. Keep the belt, lose the subscription.**

**Please note**: This is a hobby project by one person and AI coding tools such as Claude Code, Antigravity etc. Please don't get upset at that. These tools are enabling me to be able to do something I've dreamed of doing for a few years but didn't have the ability. Now I'm able to walk/run on my own physical hardware that I bought without it having someone else's subscription software on it. If you don't like that 90% of this was coded with AI tools - then this isn't the project for you. If you want to fork this, put your fingerprints all over it ... please do, I'd welcome that!

> ### 🚧 Hobby project — factory reset has saved me more than once
>
> STRIDE is in daily use on my own treadmill and has now been run by community
> members on several NordicTrack and ProForm models across Android 7, 9 and 13.
> Even so, hardware varies a lot between years and firmware builds.
>
> Nothing here is supported, so use it at your own risk. If it goes wrong a
> factory reset puts the original software back, and I've done that plenty of
> times while building this.
>
> Read the code, check [treadmills/](treadmills/README.md) and the
> [protocol notes](protocol/FITPRO_PROTOCOL.md), and tell us what board your
> treadmill has.

> ⚠️ **This drives a motorised treadmill.** Read [SAFETY.md](SAFETY.md) before
> you install anything. Your physical safety key is still the stop that matters
> and it cuts the motor directly. STRIDE drives the incline, but speed is only
> ever suggested. You decide when to go faster.

> **Gen 7.** The jailbreak works, and STRIDE drives the Gen 7's motor board,
> which speaks a different protocol, [FitPro 2](protocol/FITPRO2_PROTOCOL.md).
> It runs on a Gen 7 NordicTrack X22i with iFit builds from August 2026. It was
> tested with the belt empty first, and has since been walked on. The steps are
> in [INSTALL.md](docs/INSTALL.md), marked Gen 7. One machine so far.


I got tired of iFit on my NordicTrack. Manual mode, a 400 m loop, and an
interface that kept asking me to subscribe. The console turns out to be an
Android tablet talking to a separate motor board, so I replaced what runs on
the tablet and left the motor board alone.

The belt and the deck now work with no login, no subscription and no internet.
If you want it, everything the machine knows turns up in Home Assistant as
ordinary entities. I built it with Claude Code alongside me, and there's a
[full write-up of how the jailbreak works](https://theidea.works/blog/jailbreak-nordictrack-treadmill/)
if you'd rather read the story than the steps.

**[v0.9.5](https://github.com/keranm/strideApp/releases/latest)** — in daily use,
with a local-first in-workout coach (no cloud or LLM required), optional
zero-LLM spoken voice via Home Assistant + Piper TTS, two-stage screen sleep,
Bluetooth FTMS for Zwift, and support for Android 7–13 consoles including
incline trainers (`0x05`) and Gen 7 / FitPro 2 boards.

![STRIDE on a NordicTrack console](docs/screenshots/oval-original.png)

**[More screenshots →](docs/GALLERY.md)**

---

## What's in here

| | |
|---|---|
| **`console/`** | The Android app that replaces iFit on the treadmill's own screen. Talks to the motor board over USB, drives the incline, runs guided walks, and gives you five completely different interfaces to pick from. |
| **`homeassistant/`** | Optional scripts for the coach, the reminders and a health dashboard. The treadmill shows up in Home Assistant without any of them. |
| **`protocol/`** | The [FitPro serial protocol](protocol/FITPRO_PROTOCOL.md), decoded and written down, and its Gen 7 successor [FitPro 2](protocol/FITPRO2_PROTOCOL.md). If you're working on a different machine, start here. |
| **`treadmills/`** | Confirmed hardware pages by generation and model — boards, quirks, ranges, and what has been tested. |

There used to be an `ios/` folder. That's now its own thing,
**[AH for HA](https://github.com/keranm/ah-for-ha)**, which pushes Apple Health
into Home Assistant and has no treadmill in it at all. It grew to 39 metrics,
rings, sleep stages and workouts, and most people who want that will never own
a treadmill.

STRIDE kept the half it cares about. An outdoor walk can still become a
gradient profile the deck replays, because that arrives over MQTT and the
console has never cared who published it.

---

## Home Assistant needs nothing installed

Put your broker details into Settings → Home Assistant on the treadmill and a
**Treadmill** device shows up, with speed, incline, distance, elapsed, pulse,
calories, mode and workout, plus a device per person as they walk. The console
publishes its own MQTT discovery, so there's no integration, no YAML and no
custom component.

Build whatever dashboard you like from it. There's no STRIDE dashboard you have
to accept.

The `homeassistant/` scripts are for the extras: the coach, the reminders, and
an opinionated health dashboard if you want a starting point.

---

## Will it work on my treadmill?

A good chance if it's a NordicTrack or ProForm with an Android console you can
reach over `adb` and a FitPro 1 or FitPro 2 USB motor board.

STRIDE was built on my **Gen 6 NordicTrack C 1750** (Android 9, FitPro `0x04`,
−3 to +12 %, 1.6 to 20 km/h), and community members have now run and walked on
it across **Android 7, 9 and 13** — including:

- **Gen 6 / Android 9 (FitPro 1):** NordicTrack C 1750, T 8.5 S, Elite 1000, Commercial X22i
- **Android 7 consoles (FitPro 1, `minSdk 24`):** NordicTrack Elite 900, X22i (`0x05` incline trainer, −6 to +40 %), ProForm City T7, SMART Performance 600i, PFTL79720
- **Gen 7 / Android 13 (FitPro 2):** NordicTrack X22i (`ETNT39225-INT`, −6 to +40 %, 1.5 to 20 km/h)

**[treadmills/](treadmills/README.md)** tracks every confirmed generation and
model: board, protocol, quirks, and exactly what was tested. Add yours. You also
need a console you can reach with `adb`, and that's the part that varies most by
model and year.

[`console/usbprobe`](console/usbprobe) asks your board what it is (both FitPro 1
and FitPro 2) and changes nothing. It's an app you install on the console, so it
needs ADB and the iFit software out of the way first, which makes it step 6
below rather than something you can run today.

**Please open an issue or PR in `treadmills/` with whatever it tells you,**
working or not. Every new machine report makes STRIDE more reliable for the next
person.

---

## Installing

**[docs/INSTALL.md](docs/INSTALL.md)** has the full step by step (covering both
Gen 6 / Android 7–9 and Gen 7 / Android 13), but read the safety banner at the
top of this page first.

In outline:

1. **Factory reset the console.** Stay offline afterwards.
2. **Enable privileged mode.** Tap ten times, wait seven seconds, tap ten more,
   then answer the challenge code the console gives you.
3. **Force stop iFit Admin** (`com.ifit.eru`) and take away its two
   permissions, then force stop and uninstall iFit (`com.ifit.standalone`).
4. **Enable ADB over Wi-Fi.** Tap Build number seven times, turn on USB
   debugging, join your network.
5. **Run [`tools/unchain.sh`](tools/unchain.sh).** Disables the iFit packages
   and installs the launcher.
6. **Identify your board** with [`console/usbprobe`](console/usbprobe), which
   reads and changes nothing. Report what it says.
7. **Install the console app**, then set it up on its own screen. Either grab
   the signed APK from [the latest release](https://github.com/keranm/strideApp/releases/latest)
   and `adb install -r` it, or build your own with `console/stride/run.sh`.
   Pick one and stay on it — they're signed with different keys, so swapping
   later means uninstalling and losing your settings.
8. **Optional:** enter broker details on the console to get the treadmill into
   Home Assistant, then add the coach.

Stop after step 7 and you've got a treadmill with no subscription. Steps 1 to 7
need nothing installed on the Home Assistant side.

If you'd rather not drive it by hand, point Claude Code at this repo, give
it the treadmill's IP address, and ask it to follow the install guide over ADB.
That's how most of my own installs have gone.

---

## Configuration

**The console configures itself.** Broker details, who walks, units, warm-up,
coach, heart rate, display: all of it lives in Settings on the treadmill's own
screen. No config files, no rebuild.

**The Home Assistant side reads one file:**

```sh
cp homeassistant/stride.conf.example homeassistant/stride.conf
```

Every key is documented in the example. Leave anything blank and that subject
is simply absent, so no scale, no blood-pressure cuff, no phone. The coach says
nothing about what it wasn't given rather than guessing at it.

`coach_tts_engine` is optional — `stride_coach_live.py` automatically uses local
`tts.piper` when installed (no LLM or API credits needed) and falls back to
Google Translate. `coach_ai_task` is only needed if you also set up the optional
reflective LLM coach (`stride_coach_llm.py`) or run `stride_coach_live.py --llm`.

**For weekly and monthly totals**, copy
[`homeassistant/packages/stride.yaml`](homeassistant/packages/stride.yaml) into
your Home Assistant config. The console's distance counter resets every walk,
so the accumulating has to happen in HA. That file also creates the helpers the
coach and reminders need.

---

## How it's put together

A few decisions that will save you reading the code to find them.

- **Kotlin owns the treadmill, HTML owns the screen.** The five interfaces are
  HTML in a WebView, so you can design them in a browser. Tap SPEED+ and the
  belt speeds up, but the request goes through Kotlin first, which clamps it to
  whatever the board says it can do. A bad layout can't outrun the machine.
- **Local-first in-workout coach, optional Home Assistant voice.** The console
  runs its own physiology- and history-aware coaching engine at 0 ms with no
  cloud or LLM required — terrain lookaheads with segment durations, hill
  conquests, 1-minute moving HR recovery, cardiac drift, split pacing, and
  comparisons against your previous runs in `history.json`, plus a saved
  per-workout transcript in `coach_log.json`. Home Assistant is strictly
  optional: if you want spoken audio through the console speaker, `stride_coach_live.py`
  defaults to zero-LLM direct TTS using local **Piper** (with spoken-English
  expansion and 5.5 s pre-trigger sync so audio and ribbon land together).
- **Two-stage screen sleep across every UI.** Idle consoles dim to a clock after
  your configured `Sleep after` timeout, then drop to the panel's `1/255`
  backlight floor with pure black pixels and paused idle WebView repaints two
  minutes later while keeping instant single-tap wake.
- **Never hand over a number without its age.** Health metrics that reset at
  midnight are withheld entirely if they haven't changed since midnight, rather
  than being passed on as today's. This one came from a real incident: the
  sensors hold yesterday's closing total and look exactly like today's running
  total, so the coach quoted yesterday's numbers back at me as though they were
  fresh.
- **Coaching and recording are per person, not per console.** Guests get
  neither. They're summarised at the end of a walk and then forgotten.

---

## Fork it

Please do. STRIDE is [Apache-2.0](LICENSE), so you can change it, ship it, sell
it and build something else out of it without asking me. There's no CLA and you
keep the copyright on whatever you write.

The thing I'd most like back is **what board your treadmill has**, working or
not. Community reports have already taken the list from one machine to nine, and
every new model helps. There's an
[issue template](https://github.com/keranm/strideApp/issues/new/choose) and a
[`treadmills/` template](treadmills/TEMPLATE.md) for it.

[CONTRIBUTING.md](CONTRIBUTING.md) covers getting set up, where things live,
how to redesign an interface in a browser without touching a treadmill, and the
rules I'd ask you to keep if you're changing anything that moves the belt.

---

## Thanks

**[nordictrack-ftms-bridge](https://github.com/ciarancoffey/nordictrack-ftms-bridge)**
by @[ciarancoffey](https://github.com/ciarancoffey). A couple of folks on reddit asked whether STRIDE could speak FTMS, which is the
standard Bluetooth service Zwift and friends use to talk to a treadmill, and
I took a look at Ciaran's project. This showed that YES an iFit Android console can be a Bluetooth LE *peripheral*, not just a
central. Using that as inspiration I coded up a working FTMS implementation

That project is AGPL-3.0 and STRIDE is Apache-2.0, so no code moves between
them. FTMS is a published Bluetooth SIG specification, and anything built here
gets built from the spec.

The install guide's [own credit](docs/INSTALL.md#credit) covers the community
Gen 6 modding guide that steps 1.1 to 1.4 follow.

Huge thanks as well to the community contributors whose hardware reports,
protocol digging, safety catches, and PRs shaped v0.9.0 — especially
@[foolishsailor](https://github.com/foolishsailor),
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

[Apache-2.0](LICENSE). No warranty, and see [SAFETY.md](SAFETY.md).

STRIDE is an independent project, built for compatibility with hardware its
authors own. Not affiliated with or endorsed by iFIT, ICON Health & Fitness,
NordicTrack, ProForm, Apple or Home Assistant. Trademarks belong to their
owners and are used here only to say what this works with.

This repository contains no code from any of those companies.
