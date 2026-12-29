# STRIDE 1.0.2

A more dependable STOP. Please update.

## Stopping

- **STOP goes ahead of everything.** If you pressed it while another command was on its way to the treadmill, it could be lost for about 3 seconds. FAN or INCLINE pressed straight after could replace it too. Now STOP goes first and the other buttons wait their turn.
- **STOP gets repeated** if the treadmill misses it.

Thank you @jakouback for finding this and for the careful testing.

## Also fixed

- If Android allows the USB connection but STRIDE can't open the motor board, you now get a button to try again.
- Workouts done before the treadmill's clock was set now get their proper date once it is.

Both of these came from @mindstormmaster1, thank you.

## Works on

The NordicTrack EXP 7i joins the [treadmill list](https://github.com/keranm/strideApp/blob/main/treadmills/README.md), thanks to @nicedream06.

## Install

```sh
adb install -r stride-v1.0.2.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

This installs over any release from v0.9.0 and keeps your settings. New here? Start with the [install guide](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md).
