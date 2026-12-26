# Gen 6 consoles

The generation STRIDE was built on, starting with the
[NordicTrack C 1750](nordictrack-c1750-gen6.md). Android 7 consoles use the same
motor board, so they're covered here too.

## At a glance

| | |
|---|---|
| Android | 7.0 / 7.1.2 / 9 |
| System version prefix | `EKA2_`, `MKA1_`, `MKA2_`, `MGA1_`, `argon_` |
| Motor board | FitPro, USB `0x213C`/`0x0002`, HID class (`0x04` treadmill or `0x05` incline trainer) |
| Protocol | [FitPro 1](../protocol/FITPRO_PROTOCOL.md): request/response, checksummed, polled |
| Board security | Yes. `VerifySecurity`, re-asked by the board on its own schedule |
| ADB | Classic ADB over Wi‑Fi on port 5555 |
| What holds the board | `com.ifit.eru` (iFit Admin), and `com.ifit.glassos_service` on some builds |

## The route in

The install guide's Part 1 as written: pinhole reset, privileged mode (10
taps, 7 s, 10 taps, challenge code), force-stop iFit Admin and take away its
two permissions, uninstall iFit, USB debugging, then `tools/unchain.sh`.

## Quirks worth knowing

- `ActualKph` reads 0.00 at every speed. Belt speed is estimated from the
  odometer.
- The belt ignores a speed write while the console is IDLE; incline moves in
  any state.
- The board has its own sleep (`WorkoutMode` 12) and is woken by writing IDLE.
- A whole frame is rejected if any one field in it is refused, so mode
  changes travel alone.
- Some FitPro 1 boards raise `IDLE_MODE_LOCKOUT` (field 95) after idling out
  and refuse software starts until it is cleared to `0`, require `Pause → Results → Idle`
  when ending a workout, or require an atomic `{KPH, GRADE, WARM_UP}` start
  frame. STRIDE handles all three automatically.
- The belt can keep running if the app goes away. On a Gen 5 C 1750 it held its
  speed until the console's Stop button was pressed (#31).
- After 10 minutes paused, that board moved itself to Results and refused both
  Running and Pause for about 2 minutes. Seen once (#31).
- Incline trainers (e.g. Gen 6 X22i) answer on FitPro device `0x05`
  (`INCLINE_TRAINER`) rather than `0x04`; STRIDE probes `4`, `5`, then `2`.

Most of these are documented where they matter, in
[`FitPro.kt`](../console/stride/app/src/main/java/dev/stride/hud/FitPro.kt) and
the protocol notes.

## Moving to Gen 7

Gen 7 has a different Android, a different motor
board and a different protocol. See [gen7.md](gen7.md). Whether an iFit
update can move a Gen 6 console onto any of that is unknown. If you are on
Gen 6 and STRIDE works, declining iFit updates costs nothing.
