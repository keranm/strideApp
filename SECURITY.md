# Security

STRIDE moves a treadmill belt, so a security problem can also be a safety
problem. [SAFETY.md](SAFETY.md) covers the rest.

## Report a problem

Open a
[security advisory](https://github.com/keranm/strideApp/security/advisories/new),
not a public issue. Say what you were running, what you did and what happened. If
the belt moved, put that first.

I look after this on my own. I'll reply, and tell you whether I can fix it and
when.

## Supported version

The [latest release](https://github.com/keranm/strideApp/releases/latest).

## What to know

- **Keep it on a network you trust.** Don't expose the console or your MQTT
  broker to the internet. MQTT is unencrypted unless you turn on **Use TLS**, and
  the coach's audio arrives over plain HTTP.
- **ADB can start the belt.** Any computer you allow on the console has full
  control of it. Only allow your own, and look after its ADB key.
- **The console stores your MQTT password unencrypted**, in the app's private
  storage. Release builds keep other apps out of it. Debug builds don't, so use a
  release build on the treadmill you use every day.
- **The phone link is off by default.** When it's on, a phone on your network can
  ask to pair, and someone at the treadmill has to accept. A paired phone can
  read its own person's workouts, set their age and weight, send routes and give
  the coach a line to say. It can't move the belt or the deck. It uses plain HTTP.
- **Bluetooth fitness apps can only read.** STRIDE doesn't accept speed or
  incline commands over Bluetooth.

If you find a way for software to keep the belt running after the safety key is
pulled, report it straight away.

## Not covered

- Anything that needs someone standing at the console.
- The treadmill's own firmware and iFit's software.
- Home Assistant, your MQTT broker, and anything else you connect.
