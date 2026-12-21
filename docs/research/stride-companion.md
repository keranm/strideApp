# Stride Companion

The iOS companion app for STRIDE, as of 21 December 2026. It pulls together today's
research: [companion-app.md](companion-app.md) (transport and Health) and
[form-coaching.md](form-coaching.md) (camera and coaching). Strava is parked in
[workout-sync.md](workout-sync.md). Nothing here is built yet.

## In one line

An iPhone app that pairs with your STRIDE treadmill, puts every walk and run
into Apple Health, brings your health data and outdoor routes back to the
treadmill, and watches your running form through the camera so the coach can
help you fix it.

## What it is not

- **Not required.** The console works exactly as it does today without it.
- **Not a cloud service.** No STRIDE server, no accounts, no subscription. The
  phone and the treadmill talk to each other directly.
- **Not Home Assistant.** HA is out of this path entirely. MQTT stays on the
  console for people who want it.
- **Not Strava.** Parked: too much setup and cost for what it returns.
- **Not a language model.** Coaching is rules and pre-written lines. A model is
  optional, and only through Claude's own apps.
- **Not a remote control.** The Watch and phone can prepare a workout. The belt
  only starts with a hand on the console.

## What it does

### 1. Pairs with the treadmill, per person

Settings → Users → your name → **Pair phone** on the console. Confirm a code on
the phone, once. From then on:

- The phone belongs to your profile and only ever gets your walks.
- Only a paired phone can change anything. Anyone nearby can read the live
  numbers, nothing more.
- Unpairing on the console cuts it off.

### 2. Every walk into Apple Health and Fitness

After each walk, or live if the phone is there:

- **One workout:** indoor walk or run, with start, end and active time.
- **Distance from the belt,** more accurate than a Watch guessing from arm swing.
- **Active energy** worked out from your real weight, so it counts toward the
  Move ring.
- **Exercise ring credit.** A walk should count toward the Exercise ring as
  well, including one saved after the fact. That's a goal, and step 4 tests
  it.
- **Heart rate** from the strap or the Watch.
- **Pauses and plan segments,** so the Fitness app shows the walk properly.
- **Climb,** and the plan or route name.

Walks done without the phone wait on the console and sync the next time it's in
range. A walk is never written twice.

### 3. Health back to the treadmill

- **Weight, age, resting and max heart rate,** for better zones and energy
  figures.
- **Your outdoor walks become guided routes.** The phone turns a walk's
  elevation into incline steps (the existing `RouteConverter.swift`) and sends
  only those. Your location never leaves the phone.

### 4. Apple Watch

When you start a walk on the console, the phone starts a workout on your Watch.
The Watch fills its rings live, and its heart rate goes to the coach, so you
don't need a chest strap. You get one workout, not two.

### 5. Form coaching from the camera

The phone stands side-on to the treadmill. A pose model on the phone (MediaPipe)
tracks ears, shoulders, elbows, hips, knees, ankles, heels and toes, and works
out:

- cadence
- where the foot lands relative to the hip, and the shin angle
- knee bend at landing
- trunk lean and head angle
- bounce
- arm swing

Video never leaves the phone; only these numbers go to the console. Each reading
is tagged with the belt's speed and incline, so 9.5% form is compared with 9.5%
form. Belt speed ÷ cadence gives your real stride length, which sets the scale
for every other measurement.

It comes in two modes, built in this order:

- **Snapshot mode, first.** Five 10-second clips per run, at moments the plan
  picks: the base grade, the steepest climb, just after it, and near the end.
  The phone analyses them in seconds. Afterwards, the coach summarises on the
  console and compares with last week.
- **Live mode, later.** The coach speaks cues during the run: "land under your
  hips", "head up, eyes on the wall". One cue at a time, with cooldowns.
  Thresholds are set from your snapshot history.

Cues are **audio first**. Your head drops because you look down at the console,
so a coach that puts form text down there would make it worse.

### 6. Reports you can take to Claude

The weekly form report has a **Share** button. Send it to the Claude app (on
your Pro plan, at no extra cost) and ask about it, or save reports to a Drive or
iCloud folder that Claude can read. STRIDE itself never signs in to Claude.

## How it connects

- **Bluetooth, or wifi, whichever is there.** The same messages go over both.
  - **Bluetooth:** the standard fitness-machine signal the console already
    sends (`Ftms.kt`), plus a private STRIDE channel.
  - **Wifi:** a small local service on the console, found automatically
    (Bonjour).
- **The console's Bluetooth takes one device at a time.** With a chest strap on,
  the phone uses wifi. With a Watch, you don't need the strap.
- **Small data.** A one-hour walk's per-second record is about 70 KB.

## What has to be built

### On the console

1. **A per-second walk record:** distance, speed, incline, heart rate, plus
   pause and segment events. Kept until the phone confirms it is saved.
2. **The local wifi service and Bonjour,** then the private Bluetooth channel.
   One message set for both.
3. **Pairing** under Settings → Users.
4. **Per-person routes.** `routes.json` is shared by everyone today.
5. **Coach rules for form,** fed by the phone's numbers.
6. **A cadence metronome:** a beat at your target, fading in when you drop
   below it. No camera needed, and your form report's top fix. It can ship
   before the app.

### On the iPhone

A new SwiftUI app. It **replaces AH for HA**, which will be retired: everything
it did that STRIDE needs moves here, going iOS → STRIDE, never to HA. It takes
AH for HA's HealthKit reading and route converter, and adds:

- pairing
- syncing walks and writing them to Health
- profile and routes to the console
- the Watch workout
- the camera, pose tracking and form metrics
- the weekly report and Share

The existing Apple developer account covers HealthKit, background Bluetooth,
and TestFlight for testers.

### Test data we already have

Your two treadmill videos in Drive, with the Antigravity report's numbers
(143 spm, +9° shin, +52° head). The phone's pose pipeline should reproduce them
before it coaches anyone.

## Build order

1. **Metronome on the console.** Ships on its own.
2. **Per-second walk record on the console.**
3. **Wifi service and pairing.**
4. **The app, first version:** pair, sync a walk, write it to Health. Check the
   Fitness app, and that the Move and Exercise rings both fill.
5. **Profile and routes,** phone to console.
6. **Form pipeline,** checked against your two videos.
7. **Snapshot mode and the weekly report.**
8. **Watch workout and Watch heart rate.**
9. **Bluetooth channel,** for when there's no wifi.
10. **Live form cues.**

A Mac version (a laptop as the camera) can follow. The Swift code carries over.

## Decided

- **Name:** Stride Companion.
- **Rings:** walks should credit both the Move and Exercise rings, including
  walks saved after the fact. To be tested in build step 4.
- **AH for HA is retired.** Stride Companion replaces it. Data goes iOS →
  STRIDE, not to Home Assistant.

## To test as we go

Nothing left blocks a decision. These get answered by building:

- **Watch running metrics on a treadmill.** Once the basics connect, check
  which of stride length, bounce, ground contact time and power the Watch
  records indoors. Whatever it gives us, the form coaching can use.
- **Wifi-only consoles.** The assumption is that wifi alone is fine for consoles
  that can't broadcast over Bluetooth. That needs community testing on other
  boards.
