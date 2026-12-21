# STRIDE companion app: treadmill ↔ iPhone ↔ Apple Health

Research notes, 21 December 2026. Builds on `StrideV2.md`. Nothing here is built
yet.

No Home Assistant, no Strava, no cloud. The console and the phone talk to each
other directly, over Bluetooth or wifi, and the phone is the only thing that touches
Apple Health. Strava is parked (see `workout-sync.md`): too much hassle for
what it returns.

## What it does

- **Every walk lands in Apple Health and the Fitness app.** Indoor walk or run,
  belt distance, climb, energy, heart rate, pauses, and plan segments. It counts
  toward the rings.
- **Health flows back to the treadmill.** Weight, age and resting heart rate set
  up your profile and coaching. Your outdoor walks become guided routes.
- **With an Apple Watch,** its heart rate drives the coach live, and no chest
  strap is needed.
- **The console still works alone.** No phone, no app: everything runs as it
  does today. Walks done without the phone sync the next time it's in range.

## Transport: Bluetooth or wifi

Both, and the app uses whichever is there. The same messages go over either.

- **Bluetooth** needs no network at all.
  - **Live:** the FTMS service the console already broadcasts (`Ftms.kt`) gives
    speed, incline, distance, elapsed time, heart rate and energy. It's
    standard, so this needs no STRIDE-specific code.
  - **Everything else** goes over a private STRIDE service next to it, which
    `StrideV2.md` already planned.
- **Wifi**, when the phone and console are on the same network. The console
  runs a small local web service and announces it with Bonjour (Android's NSD),
  so the phone finds it with no IP address to type. iOS asks once for Local
  Network permission.
- **The console's Bluetooth does one connection at a time** (tested). A chest
  strap and the phone can't both be on Bluetooth. So:
  - **Strap on:** the phone uses wifi.
  - **Watch on:** the phone sends the Watch's heart rate, so the strap isn't
    needed and the phone can use Bluetooth.
  - **No network and a strap:** no phone link during the walk. It syncs
    afterwards, once the strap disconnects.
- **Size isn't a problem either way.** An hour-long walk at 1 Hz is about 3,600
  rows of ~20 bytes, roughly 70 KB.

## Linking a phone to a person

The console has several people on it. Each phone belongs to one of them.

1. On the console: Settings → Users → your name → **Pair phone**.
2. The console shows a code. Confirm it on the phone. That bonds the phone to
   the console and to your profile.
3. From then on, the phone only gets your walks, and only it can write to your
   profile.

Pairing is also the security gate `StrideV2.md` asks for. Anyone in Bluetooth
range can read the live numbers. Only a paired phone can change anything. On
wifi, pairing hands the phone a per-phone token, which it sends with every
request. Unpairing on the console revokes it.

## Data: console → phone

### Per walk: the summary

| Field | Notes |
|---|---|
| Walk ID | A UUID, so a walk is never written to Health twice |
| Person | The profile it belongs to |
| Start, end, active time | Active time excludes pauses |
| Distance | From the belt, which is more accurate than a Watch's guess |
| Climb | Metres, worked out from incline × distance |
| Energy | See below |
| Avg / max heart rate | If a strap or Watch was connected |
| Plan or route name | For example "Hospital hill" |
| Machine | Board model, so Health shows which treadmill it was |

### Per walk: events

Start, pause, resume, stop, plus each plan-segment change. These become workout
events in Health, so the Fitness app shows pauses and splits correctly.

### Per walk: the per-second trace

One row a second: time offset, belt distance, speed, incline, heart rate (if
any). This is what the console doesn't keep today. `History.kt` stores a summary
only, by design.

The console keeps each trace until the phone confirms it is saved in Health,
then deletes it. It caps storage at the last N walks, so a phone that never
comes back can't fill the disk.

## Data: phone → console

| Data | From Health | What the console uses it for |
|---|---|---|
| Weight | Body mass | Energy (below) |
| Age | Date of birth | Heart-rate zones; the console already has an optional `age` |
| Resting and max heart rate | Resting heart rate | Better zones than 220 minus age |
| Routes | Outdoor walks, with their route | Guided routes, per person |
| Live heart rate | Watch, during a walk | The coach, with no chest strap |

**Routes move from AH for HA into this app.** `RouteConverter.swift` is pure
Swift with its own test harness, so it can be copied as is. The phone sends only
`[startM, endM, incline]` triples. Location never leaves the phone, as before.

## What gets written to Health

- **One workout per walk:** walking or running depending on pace, and marked
  indoor.
- **Distance and active energy as samples every few seconds,** taken from the
  trace. These samples are what Health charts and the rings count.
- **Heart rate:** only from the console's strap, and only when no Watch was
  recording. A Watch writes its own.
- **Events:** pauses and segments.
- **Metadata:** indoor, climb (`HKMetadataKeyElevationAscended`), plan name, and
  the treadmill model.
- **Incline:** Health has no incline type. It's carried in the climb and in the
  plan name, and STRIDE keeps the full profile itself.

### Energy

The board reports calories, but it doesn't know who is walking, so it probably
uses a default weight. The phone does know: it has your weight from Health. So
the phone works out active energy from the trace using the standard ACSM
treadmill equations (speed and grade, with the resting part removed), and
writes that. The console can also show the same number once it has your
weight.

## The Watch, and ring credit

Two ways a walk reaches Health, depending on whether a Watch is on:

- **With a Watch:** when the console starts a walk, the phone starts a workout
  on the Watch and mirrors it. The Watch records heart rate, and its rings are
  credited live. The phone streams that heart rate to the console for the
  coach, and adds the belt distance to the workout. You get one workout, not
  two.
- **Without a Watch,** or for walks done while the phone was elsewhere: the phone
  writes the workout afterwards from the trace. The Move ring is credited from
  the active energy.

Not yet verified: whether a workout written afterwards also credits the Exercise
ring on a Watch. Test this early with one real walk.

Two rules from `StrideV2.md` stay:
- **The Watch arms the treadmill, it never starts it.** The belt starts with a
  hand on the console.
- **The phone holds the Bluetooth connection** and talks to the Watch, because
  Bluetooth on the Watch itself would struggle over a 45-minute walk.

## What it takes

**On the console:**

1. A per-second walk trace, with events, kept until synced.
2. One set of messages, over both the private Bluetooth service and a local
   web service with Bonjour: list unsynced walks, fetch one, confirm saved;
   receive profile, routes and live heart rate.
3. Pairing from Settings → Users, linking a phone to a person.
4. Per-person routes. `routes.json` is shared by everyone today.

**On the phone:** a new SwiftUI app. It reuses AH for HA's HealthKit reading and
its route converter, and adds writing workouts, Bluetooth, and the Watch
workout.

**Apple:** the existing paid developer account covers HealthKit, background
Bluetooth, and TestFlight for testers.

## Risks

- **One Bluetooth connection at a time** is settled, not a risk. It's handled by
  falling back to wifi, or by using the Watch instead of the strap (see
  Transport).
- **Older consoles.** Some Android 7 boards can't broadcast Bluetooth at all.
  They get no companion app and keep working as now.
- **Background sync on iOS** reconnects when it suits iOS. Opening the app always
  syncs, so walks are never lost, just sometimes late.

## Suggested order

1. **Trace and events on the console,** stored per walk. Useful by itself.
2. **The local web service and Bonjour on the console.** Wifi is the easier
   transport to build and debug, so start there.
3. **A bare iPhone app:** pair, pull one walk, write it to Health. Check the
   Fitness app and the rings.
4. **Profile and routes,** phone → console.
5. **Live Watch workout and heart rate.**

## Sources

Apple's HealthKit documentation for workout builders, workout mirroring (iOS 17
and later), and the indoor and elevation metadata keys; the Bluetooth SIG
Fitness Machine Service spec; `StrideV2.md`; `Ftms.kt`.
