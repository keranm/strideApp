# STRIDE 1.0.3

A small fix for smaller screens.

## Fixed

- On a 1024x600 screen STRIDE could open zoomed in and partly off the edge, until you switched interface and back. It now measures the screen again once it's open. Thank you @jakouback for the report.

If yours still opens zoomed, please tell us in [#39](https://github.com/keranm/strideApp/issues/39).

## Install guide

If iFit keeps taking over as soon as you join Wi-Fi, the [install guide](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md) has a new way to get in first.

## Install

```sh
adb install -r stride-v1.0.3.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

This installs over any release from v0.9.0 and keeps your settings. New here? Start with the [install guide](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md).
