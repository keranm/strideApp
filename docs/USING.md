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
| **My routes** | The hills from one of your outdoor workouts. Routes come from Stride Companion, the iPhone app that's on its way. |

Guest workouts get a summary and aren't recorded.

## During a workout

- **Speed and incline** change with the buttons on screen. In a guided workout,
  changing the incline yourself takes it over from the plan.
- **FAN** has three speeds, then AUTO.
- **PAUSE** stops the belt and keeps your workout. **RESUME** takes you back to
  the pace you were at.
- **COOL DOWN** brings you down to warm-up speed, levels the deck and stops the
  belt when the time is up. **RESUME** goes back to your workout. **STOP** stops
  now.

![Cooling down in Daylight](screenshots/cooldown.webp)

## Afterwards

The summary shows your time, distance, calories and climb. If you wore a heart
rate strap you'll also see your average and peak, and your time in each zone.

![A summary with heart rate zones](screenshots/summary.webp)

## Settings

### Who works out

Add everyone who uses the treadmill. Each person has their own history, and
chooses whether they're coached and whether their workouts go to Home Assistant.
Add your age to get heart rate zones.

![Who works out](screenshots/settings-people.webp)

### Heart rate

Press SCAN and pick your chest strap. Any strap that uses the standard Bluetooth
heart rate service works, including Polar, Garmin, Wahoo and Coospo.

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

The coach runs on the console and needs no internet. It tells you what hill is
coming and how long it lasts, marks each kilometre or mile, notices how your
heart rate recovers, and compares you with the last time you did the same
workout. It never changes your speed.

Choose how much it talks (Sparing, Normal or Chatty) and how it sounds
(Supportive, Drill sergeant, Data nerd or Zen). To hear it out loud, set up
[the Home Assistant voice](INSTALL.md#part-2-home-assistant-optional).

![Coach settings](screenshots/settings-coach.webp)

### Interface

Six to choose from. The treadmill behaves the same in all of them.
[See each one](GALLERY.md).

### Display

Kilometres or miles, 12 or 24 hour clock, brightness, and how long before the
screen sleeps. Tap to wake it.

### Home Assistant

Your MQTT broker's details, and a Test button.
[The install guide](INSTALL.md#part-2-home-assistant-optional) covers the rest.

## Zwift and other fitness apps

STRIDE shows up over Bluetooth as a standard fitness treadmill (FTMS). Pair with
it from Zwift, Kinomap or anything else that supports one. The app sees your
speed and incline. It can't change them.

Some consoles can't advertise over Bluetooth, and won't appear.
