# Contributing

Fork it, change it, build on it. STRIDE is [Apache-2.0](LICENSE), and you keep the copyright on what you write.

## What helps most

1. **A report on your treadmill**, whether STRIDE works on it or not. Run [`usbprobe`](docs/INSTALL.md#16-identify-your-motor-board) and [send me what it says](https://github.com/keranm/strideApp/issues/new/choose). Or add a page to [`treadmills/`](treadmills/README.md) from the [template](treadmills/TEMPLATE.md).
2. **Fixes to the [install guide](docs/INSTALL.md)**, wherever it didn't match your console.
3. **Code.** For anything big, open an issue first so we don't both build it.

## Build it

You need JDK 17 and the Android SDK.

```sh
git clone https://github.com/keranm/strideApp.git
cd strideApp/console/stride
./run.sh build                  # build only
./run.sh                        # build, install, launch and follow the log
./gradlew testDebugUnitTest     # tests, with no treadmill needed
```

`run.sh` finds JDK 17 for you. If you run `./gradlew` yourself, point `JAVA_HOME` at it first.

## Work on the interfaces without a treadmill

The seven interfaces are HTML files in [`console/stride/app/src/main/assets/ui/`](console/stride/app/src/main/assets/ui/). Open one in a desktop browser and it runs with made-up numbers:

```sh
open console/stride/app/src/main/assets/ui/vista.html
```

- Add `?screen=` with `welcome`, `warmup`, `live-casual`, `live-guided`, `paused`, `cooldown` or `summary` to open one screen.
- Add `&hr=1` to a summary to see heart rate zones.
- `original.html` needs `STRIDE.demo()` typed into the browser's console first.

`stride-core.js` holds what the interfaces share, and `stride-settings.js` is the settings screen for all seven. If you change something in one interface, check the other six.

They have to run on Chromium 51, the web engine on Android 7 consoles. Avoid `??`, `?.` and flexbox `gap`.

## If your change can move the belt

Someone is standing on it.

- **The person sets the speed.** STRIDE moves the incline by itself. It changes the belt speed by itself only in intervals, never past the top speed that person set, and to warm up, resume, cool down and stop.
- **Limit every command in Kotlin**, using the range the board reports. The HTML is never the only check.
- **The safety key is the emergency stop.** Don't build anything that relies on software instead.
- **Say what you tested it on** in your pull request: "Elite 900, empty belt" or "compiled only".

## Style

Comments explain why, especially for hardware quirks. Commit messages do the same.

I look after this in my spare time, so replies can be slow. Nudge me if I go quiet.
