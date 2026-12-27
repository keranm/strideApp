# Using STRIDE

Everything here is on the treadmill's own screen.

## Start a workout

1. Clip on the safety key.
2. Tap your name, or Guest.
3. Choose a workout. **The belt starts moving straight away.**

| | |
|---|---|
| **Manual** | You set the speed and incline. It opens with a warm-up; press SKIP to go straight in. The screen counts 400 m laps. |
| **Guided** | STRIDE moves the incline and suggests a pace. Choose Steady, Rolling hills, Pyramid or The long climb, for 5 to 45 minutes, or OPEN to keep going until you stop. |
| **My routes** | Real hills, from a run you've recorded or one somebody shared. [How to add one](#routes). |

Guest workouts get a summary and aren't recorded.

## Routes

Run the hills from somewhere real. You need the treadmill on Wi-Fi to fetch a route. After that it stays on the treadmill and works without internet.

**Make one**

1. Export a GPX file of a run from Strava, Garmin or anything else that records one.
2. Drop it in at [theidea.works/stride/routes](https://theidea.works/stride/routes/) and give it a name.
3. You get a code, like K7Q-M2P. Give it to anyone you like.

Or pick one from the [community routes](https://theidea.works/stride/routes/community/).

**Add it to your treadmill**

1. Tap your name, then **My routes**, then **ADD OR REMOVE**. It opens the code screen by itself if you have no routes yet.
2. Press the box beside **Enter a code**, type the code and press **DONE**.

**Run it**

1. Tap your name, then **My routes**.
2. Pick a route. The button in its corner takes you out and back, so you finish where you started.
3. Press **BEGIN**. **The belt starts moving straight away.**

![Choosing a route in Clay](screenshots/routes-clay.webp)

The deck follows the route and you set the speed. Hills steeper than 12% up or 3% down are eased, because that's past what most treadmills can tilt.

To take a route off, go to **ADD OR REMOVE** and press **REMOVE** twice. The code still works if you want it back.

Your GPS track never leaves your browser. The website keeps the route's name, its hills, and the city if you add one. A route you don't share is deleted from the website after 30 days, and stays on any treadmill that already has it.

## During a workout

- **Speed and incline** change with the buttons on screen. In a guided workout, changing the incline yourself takes it over from the plan.
- **FAN** has three speeds, then AUTO.
- **PAUSE** stops the belt and keeps your workout. **RESUME** takes you back to the pace you were at.
- **COOL DOWN** brings you down to warm-up speed, levels the deck and stops the belt when the time is up. **RESUME** goes back to your workout. **STOP** stops now.

![Cooling down in Daylight](screenshots/cooldown.webp)

## Afterwards

The summary shows your time, distance, calories and climb. If you wore a heart rate strap you'll also see your average and peak, and your time in each zone.

![A summary with heart rate zones](screenshots/summary.webp)

## Settings

### Who works out

Add everyone who uses the treadmill. Each person has their own history, and chooses whether they're coached and whether their workouts go to Home Assistant. Add your age to get heart rate zones.

![Who works out](screenshots/settings-people.webp)

### Heart rate

Press SCAN and pick your chest strap. Any strap that uses the standard Bluetooth heart rate service works, including Polar, Garmin, Wahoo and Coospo.

### Treadmill

| | |
|---|---|
| **Warm-up** | 0 to 10 minutes. 0 skips it. |
| **Warm-up speed** | Also the speed a cool-down brings you to. |
| **Red button** | Cool down, or Stop. |
| **Cool-down** | 2, 3 or 5 minutes. |
| **How it stops** | Quick, Gentle or Very gentle. See [SAFETY.md](../SAFETY.md#stopping). |
| **Incline changes** | How quickly the deck moves in a guided workout. |
| **Open circuit lap** | How long before the hills repeat in an OPEN workout. |

![Treadmill settings](screenshots/settings-treadmill.webp)

### Coach

The coach runs on the console and needs no internet. It tells you what hill is coming and how long it lasts, marks each kilometre or mile, notices how your heart rate recovers, and compares you with the last time you did the same workout. It never changes your speed.

Choose how much it talks (Sparing, Normal or Chatty) and how it sounds (Supportive, Drill sergeant, Data nerd or Zen). To hear it out loud, set up [the Home Assistant voice](INSTALL.md#part-2-home-assistant-optional).

![Coach settings](screenshots/settings-coach.webp)

### My routes

Add a route by its code, or take one off. [More about routes](#routes).

### Interface

Seven to choose from. The treadmill behaves the same in all of them. [See each one](GALLERY.md).

### Display

Kilometres or miles, 12 or 24 hour clock, brightness, and how long before the screen sleeps. Tap to wake it.

### Home Assistant

Your MQTT broker's details, and a Test button. [The install guide](INSTALL.md#part-2-home-assistant-optional) covers the rest.

## Zwift and other fitness apps

STRIDE shows up over Bluetooth as a standard fitness treadmill (FTMS). Pair with it from Zwift, Kinomap or anything else that supports one. The app sees your speed and incline. It can't change them.

Some consoles can't advertise over Bluetooth, and won't appear.
