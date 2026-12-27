# ProForm Carbon T10 (Gen 5)

## The machine

| Property | Value |
|---|---|
| Model | PFTL99920.0 |
| Type | Treadmill |
| Generation | Gen 5 |
| Embedded type | CLASSIC |
| System version | MKA1_20230310 |
| Android | 7.0, API 24, arm64-v8a, MalataMediatekArgon1 |
| GlassOS | 2026.06.26 |
| Board firmware | 83.350 (console display) |
| Speed range | 0.5–10 mph |
| Incline range | 0–12% |

## The board

ICON Fitness / ICON Generic HID, USB `213c:0002`, interface 0. Both interrupt
endpoints (IN 0x81, OUT 0x02) use 64-byte packets. The v1.0.1 probe received
valid FitPro 1 replies with status 2 to all four identity queries. STRIDE
displayed the ranges above in Settings → Treadmill.

## How far we got

- [x] Privileged mode with a challenge, classic ADB, no factory reset
- [x] FitPro 1 probe and stationary telemetry
- [x] Empty-belt start at 1.2 mph, physical Stop and safety magnet
- [x] Cold boot into STRIDE as Android Home, belt stationary
- [ ] Speed changes and incline travel
- [ ] Walked on it

## Quirks

On this GlassOS build, stopping the stock platform service released the
USB interface. The Rivendell overlay could cover Android's USB dialog.
Eru, GlassOS service and Rivendell were disabled for the Home test.
The stock controller and STRIDE should never control the board together.

After a cold boot, the kernel bound `usbhid`. A local experiment with a
non-forcing USB claim failed. The upstream kernel-driver detach behavior
worked once the stock controller was disabled.

Android persisted the STRIDE device preference after “Use by default” but
still requested USB permission on reboot. The USB board reports no serial
number. Check for live telemetry before treating the welcome screen as ready.
See [issue #32](https://github.com/keranm/strideApp/issues/32).

## Tested by

Owner report, 27/12/2026. Local fork of STRIDE 1.0.1 (`0d5b1ac`) with
a Home intent filter, imperial defaults, a maintenance shortcut and a
device-specific USB claim guard. The installation was manual.

## Optional Carbon T10 build

From `console/stride`, run `./gradlew -PcarbonT10=true assembleRelease` with
your normal release signing setup. Omit the property for the standard build.
The two builds share a package name. Keep the same signing key for updates.

This profile targets the hardware above. It defaults to miles on first use,
restricts USB discovery to FitPro 1 and uses MainActivity as Android Home.
It omits the boot receiver and HomeAlias, so the standard kiosk alias commands
do not apply. Record your current Home component and package states first.
With the belt stopped, key out, the stock controller disabled and the board
verified, select STRIDE in Android's Home settings or use:

```sh
adb shell cmd package set-home-activity --user 0 dev.stride.hud/.MainActivity
```

To reach Android while idle, open STRIDE Settings → About → Android Settings.
To roll back, turn off the optional service, restore the previous Home component,
stop STRIDE, then restore the original package states. Verify the original
dashboard and key detection before use.

### USB permission after power-up

The owner can enable **STRIDE Carbon T10 USB startup** in Android Accessibility
after verifying manual USB permission and operation. Android grants this
service access to window contents and actions. It listens for SystemUI window
changes and checks for STRIDE's pending request on the matched Android 7
console and board. It can confirm the exact English USB prompt during the
first two minutes of boot, within 20 seconds of the request. Turn it off in
Accessibility to return to manual approval.

The idea came from the [Gen 5 C 1750 project](https://github.com/SteveC90/stride-nordictrack-1750).
The owner verified a hands-free cold boot on the local prototype with the
safety key removed. The board connected and the belt stayed still. The
Gradle-selectable profile was build-tested separately.
