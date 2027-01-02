# Safety

STRIDE sets the belt speed and moves the deck while you're standing on it. Read this once before you install it.

## Every workout

- **Clip on the safety key.** Pulling it cuts the motor, whatever STRIDE is doing.
- **Expect the belt to move when you start.** Choosing a workout starts it.
- **Expect the deck to move** in guided workouts, routes and hill intervals.
- **Expect the belt to change speed by itself** in intervals. There's a countdown before each work round. Heart rate intervals also make small changes during a round, without one.
- **Test with nobody on the belt** after you first install STRIDE: start, change speed, pause, resume, stop, and pull the safety key.

## If something goes wrong

1. Pull the safety key.
2. Step off.
3. Switch the treadmill off at the wall.

The key and the wall switch both work without STRIDE.

## Stopping

| | |
|---|---|
| **Safety key** | Cuts the motor. |
| **PAUSE** | Stops the belt and keeps your workout. During a warm-up this button is SKIP. |
| **COOL DOWN** | Slows you down over 2, 3 or 5 minutes, then stops the belt. |
| **STOP** | Stops the belt. The red button becomes STOP once you're cooling down, so pressing it twice always stops you. |

In **Settings → Treadmill** you can make the red button STOP all the time, and choose how PAUSE and STOP bring the belt to rest:

- **Quick** eases the belt for about a second above 6 km/h, then stops it.
- **Gentle** and **Very gentle** ease it from any speed, over up to about 8 seconds. Press **STOP NOW** to stop straight away.

## If STRIDE crashes

**The belt can keep running, on any treadmill.** Pull the safety key straight away if the screen freezes or closes. Don't wait for STRIDE to come back.

From 1.1.0, STRIDE tells the belt to stop as it crashes. That worked on a Gen 6 C 1750 and hasn't been tested on a Gen 7 yet. It can't help if Android closes STRIDE, so you still need the key. Without it, this is what we've seen:

- **Gen 7 (FitPro 2):** some stop by themselves and some don't. An X22i stopped at once. A C 2450 kept going for about 8 seconds, until STRIDE reopened and stopped it.
- **Gen 6 and earlier (FitPro 1):** a Gen 5 C 1750 held its speed until the console's Stop button was pressed.

## What STRIDE does to keep you safe

- **You set the speed.** Guided workouts suggest a pace; they never change it. Outside intervals, the belt changes speed by itself only to warm up, resume, cool down and stop.
- **Intervals stay under your top speed.** You choose it the first time, and STRIDE won't go past it by itself. The SPEED buttons still can.
- **Heart rate intervals need a pulse.** They won't start without one, and ease off if the signal drops out or your heart rate gets too high.
- **It stays inside your treadmill's limits.** It reads the speed and incline range from the motor board and keeps every command inside it. If the board doesn't report a range, STRIDE uses the C 1750's: 1.6 to 19 km/h, −3 to 12%. **Settings → Treadmill** shows the range in use.
- **It won't start a treadmill it can't reach.** A press made before the board connects is dropped.
- **The deck moves gradually**, by 1% every 3 seconds unless you change it.

## Your treadmill

Assume installing STRIDE voids your warranty, and only install it on a treadmill you own. It replaces an app and leaves the motor board's own software alone. A factory reset brings iFit back.

## Health

STRIDE isn't a medical device. The coach and heart rate zones are general guidance. If something feels wrong, stop and talk to a doctor.

## Report a safety problem

If the belt or deck moves when you didn't ask it to, please open a [security advisory](https://github.com/keranm/strideApp/security/advisories/new) rather than a public issue.
