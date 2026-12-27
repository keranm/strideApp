# STRIDE 1.0

Seven interfaces, a proper cool-down, and gentler stops.

![STRIDE, in the Original interface](https://raw.githubusercontent.com/keranm/strideApp/main/docs/screenshots/manual-original.webp)

## The red button has changed

It now says **COOL DOWN**. Press it and your pace comes down over 2, 3 or 5 minutes, then the belt stops. Press it again to stop straight away. If you'd rather it said STOP all the time, change it in **Settings → Treadmill**.

## What's new

- **Clay**, a new interface modelled in clay. The hills are built from your workout, and a pair of shoes walks or runs them at your pace. Manual workouts roll a ball round a track.
- **Vista**, another new interface: a painted trail that lights up as you go, with a country running track for manual workouts.
- **The other five, rebuilt.** A holographic cockpit, lava filling a hill, an electric car's dash, torn paper and a floodlit night race. [See them all](https://github.com/keranm/strideApp/blob/main/docs/GALLERY.md).
- **A new loading screen**, in clay.
- **Cool-down.** The deck levels, the coach talks you through it, and RESUME takes you back to your workout.
- **Gentler stops.** PAUSE and STOP can be Quick, Gentle or Very gentle.
- **Heart rate zones on every summary.** Four interfaces were leaving them out.
- **Phone link**, for Stride Companion, an iPhone app that's on its way. Off until you turn it on.
- **New documentation**, with a [guide to using STRIDE](https://github.com/keranm/strideApp/blob/main/docs/USING.md).

## Fixed

- The fan shows three speeds and AUTO. Five interfaces called AUTO "4 of 4".
- "Climbed" counts uphill only. It used to fall on the way down.
- The coach only mentions your heart rate creeping up if your pace hasn't changed.

## Good to know

- **If STRIDE crashes on a Gen 6 or earlier treadmill, the belt can keep running.** Use the safety key. See [SAFETY.md](https://github.com/keranm/strideApp/blob/main/SAFETY.md).
- **Try the cool-down and the gentler stops with nobody on the belt first.** So far the cool-down has run on a treadmill from 3 km/h, and the gentler stops have only been tested off it.
- The fan button doesn't work on Gen 7.

## Install

```sh
adb install -r stride-v1.0.0.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

This installs over any release from v0.9.0 and keeps your settings. New here? Start with the [install guide](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md).

## Thank you

To everyone who tested STRIDE, sent a report or wrote code for it: @foolishsailor, @alez0101, @alecplumb, @mikelboi87, @jaydeebee, @AdamJWood, @briancnolan, @SpencerBaker, @ivanbusquets, @akaroth, @geoeng, @gregaiello, @thufer2002, @jackxuhong, @hotmonster and @Hamishsw. [Who did what](https://github.com/keranm/strideApp#thanks).
