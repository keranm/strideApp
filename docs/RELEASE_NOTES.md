# STRIDE v0.9.6

An install fixes release, from testing on a NordicTrack C 2450 (Gen 7). The app
itself is the same as v0.9.5.

**Please read [SAFETY.md](https://github.com/keranm/strideApp/blob/main/SAFETY.md)
first.** This software drives a motorised treadmill, and your physical safety
key is always the real emergency stop.

## What's new

- **Prebuilt usbprobe.** `usbprobe-v0.9.6.apk` is attached below, so you can
  identify your motor board without installing a JDK or building anything.
  See step 1.6 of [INSTALL.md](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md).
- **`run.sh` finds JDK 17 on Intel Macs** and says plainly when the Java it
  found is the wrong version, instead of failing with just a version number.
- **`unchain.sh` captures a more useful `device-state.txt`.** It now runs after
  the iFit services are disabled and records which packages are disabled and
  which app holds the motor board.
- **Install guide:** some Gen 7 consoles say *About phone* rather than *About
  tablet*, and `unauthorized` in `adb devices` means accepting the *Allow USB
  debugging?* prompt on the console, which comes back after every factory reset.

## Install

```sh
adb install -r stride-v0.9.6.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

Upgrading from v0.9.0 or later installs over the top and keeps your settings.
