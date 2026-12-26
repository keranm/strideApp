# Safety

Please read this before installing anything.

STRIDE replaces the software on a treadmill console and directly controls the
machine, including setting belt speed and moving the incline deck while you are
standing on it.

---

## Risks to keep in mind

- **The belt and deck can move automatically.** Guided workouts change the
  incline on their own, and starting a workout ramps the belt up to your
  configured warm-up speed.
- **The incline moves under load.** Going from flat to a steep grade shifts real
  weight underneath you while you're moving.
- **All normal treadmill hazards still apply.** STRIDE only replaces the tablet
  app; the motor, belt, and deck behave the same as before.

---

## Safeguards built into STRIDE

- **The physical safety key is always the emergency stop.** Pulling it cuts the
  motor directly in hardware regardless of what STRIDE is doing. STRIDE detects
  the key pull and updates the screen, but the hardware is what stops the belt.
- **Incline is automatic during guided workouts; speed is only ever suggested.**
  A guided plan adjusts the deck grade for you, while speed changes are shown as
  suggestions that you choose to accept or ignore.
- **Gen 7 stall watchdog:** On Gen 7 (FitPro 2) boards, if the main poll loop
  stalls for 3 seconds mid-workout, a separate watchdog thread releases the USB
  interface so the motor board stops the belt and pauses the workout. If the app
  crashes completely, the board also stops the belt on its own. If the entire
  Android tablet ever froze solid, the physical safety key is still your backup.
- **Automatic finishes ramp down smoothly** at 2 km/h per second instead of
  stopping dead at the end of a plan.
- **The red button cools down first, unless you change it.** In every workout,
  warm-up included, it says **COOL DOWN**: your pace comes down over 2, 3 or 5
  minutes, then the belt stops. Once you're cooling down it says **STOP**, so
  pressing it twice stops the belt. **PAUSE** stops it in one press, but isn't
  on screen during a warm-up, where that button is SKIP. In Settings →
  Treadmill you can make the red button STOP all the time.
- **PAUSE and STOP are quick by default.** Above 6 km/h the belt sheds speed for
  about a second first, because stopping dead from a run can throw you forward.
  You can choose a gentler stop, which eases from any speed and takes up to
  about 8 seconds. Press STOP again, or **STOP NOW**, to stop it outright.
- **Hardware limits are enforced in Kotlin.** Speed and incline ranges are read
  from the motor board at startup and every command is clamped to those limits.
  Nothing in Settings or the HTML UI can ask the board to exceed them.
- **Incline changes gradually** (1% every 3 seconds by default, configurable as
  Gentle, Normal, or Quick in Settings) so big grade jumps don't hit you all at
  once mid-stride.

---

## What STRIDE is not

STRIDE is not a medical device and isn't certified for clinical use.

The in-workout coach uses built-in rules on the console (and optionally an LLM
in Home Assistant if you enable the reflective coach). It's there for general
pacing feedback, never medical advice, and it can still get things wrong.

Bluetooth chest straps and handlebar grips are consumer heart-rate sensors. If
something feels off or a reading looks worrying, listen to your body and talk to
a doctor.

---

## Impact on your treadmill

- **Assume your warranty is void.**
- **You give up iFit** (the app, account, and subscription workouts).
- **You could leave the console unable to boot into iFit cleanly** if steps are
  skipped. Read through [docs/INSTALL.md](docs/INSTALL.md) before starting.

In practice, it's reversible: you're replacing the Android app on the console,
not reflashing the motor controller, and a factory reset restores the original
manufacturer software (verified many times on the C 1750). Still, nothing here
is officially supported and a reset working on one model isn't a guarantee for
every machine. Don't install this on a treadmill you don't own.

---

## If something goes wrong

1. **Pull the safety key.**
2. Step off the belt.
3. Switch the treadmill off at the wall.

Both the safety key and the power switch work independently of STRIDE. To go
back to stock software, run a factory reset from console recovery and set up
iFit again.

---

## Reporting a safety issue

Please open a
[security advisory](https://github.com/keranm/strideApp/security/advisories/new)
instead of a public issue so we can investigate it properly first. Anything that
moves the belt or deck in a way the user didn't expect is treated as a safety
issue.
