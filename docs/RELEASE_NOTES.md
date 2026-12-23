# STRIDE v0.9.7

A safety and diagnosis release, from testing on a NordicTrack C 2450 (Gen 7).

**Please read [SAFETY.md](https://github.com/keranm/strideApp/blob/main/SAFETY.md)
first.** This software drives a motorised treadmill, and your physical safety
key is always the real emergency stop.

**Not yet run on a treadmill.** The automated tests pass and the new screen was
checked in a browser. Keep the belt clear and the safety key in reach the first
time you start it.

## What's new

- **No start without a treadmill.** STRIDE used to accept a workout before it
  had connected to the motor board, and the belt could have started later, when
  the board connected. It now refuses, and drops anything pressed before then.
- **It tells you what is wrong.** If STRIDE has no permission to use the
  treadmill, can't find it, or gets no answer, the screen says so. **ASK AGAIN**
  brings Android's permission box back.
- **Fewer permission pop-ups.** STRIDE asks three times, then waits for you to
  press ASK AGAIN. It used to ask about every 20 seconds.
- **More useful logs** when Android's permission box closes by itself.

## Known issue

On a C 2450, Android closes the *Allow STRIDE to access iFIT-LargeX?* box before
it can be tapped, so STRIDE can't connect. This release doesn't fix that. See
[issue #5](https://github.com/keranm/strideApp/issues/5).

## Install

```sh
adb install -r stride-v0.9.7.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

Upgrading from v0.9.0 or later installs over the top and keeps your settings.

If you still have an older `usbprobe` installed, remove it before installing this
one: `adb uninstall dev.stride.usbprobe`.
