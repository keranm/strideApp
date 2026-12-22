# The console ↔ phone contract, version 1

What STRIDE on the treadmill and Stride Companion on the phone say to each
other over wifi. The Bluetooth channel, later, carries the same JSON bodies.

The phone side is `StrideCompanion/Contract`; the console side is
`PhoneLink.kt` and `WalkTrace.kt`. `tools/mock_console.py` speaks this
contract too, for testing the app on a Mac.

## Finding the console

The console announces itself with Bonjour (Android's NSD):

- **Service type:** `_stride._tcp`
- **Name:** the machine, e.g. `NordicTrack C 1750`
- **TXT record:** `api=1`, `id=<console id>`, `model=<machine>`

The phone browses for `_stride._tcp`. iOS asks once for Local Network
permission. Nobody types an IP address.

## General rules

- HTTP/1.1 and JSON (UTF-8). The service runs only on the local network.
- Times are epoch **milliseconds**, the same as `History.kt`. Offsets and
  durations are **seconds**.
- Units are in the field names: `distanceM`, `speedKph`, `gradePct`, `hrBpm`.
- Errors return `{"error": "<code>", "message": "<sentence>"}` with a 4xx or 5xx
  status.
- Unknown fields are ignored on both sides, so either side can add fields
  without breaking the other.

## Pairing

A phone belongs to one person on the console, chosen at the treadmill.

1. The phone asks to pair:

   `POST /v1/pair` with `{"phoneId": "<uuid>", "phoneName": "Keran's iPhone"}`

   The reply is `200`: `{"pairingId": "…", "code": "481037", "expiresInS": 120}`.
   While a walk is under way the reply is `409 {"error": "busy", "message": "…"}`,
   so a dialog never covers the belt controls. With nobody set up on the
   console it is `409 {"error": "no_people", "message": "…"}`. The phone shows
   `message` as it is.
2. The console wakes its screen and shows the phone's name, the same code, a
   button for each person and **Cancel**.
3. The person checks the codes match, taps **Codes match** on the phone, and
   taps their own name on the console. The phone polls once a second:

   `POST /v1/pair/<pairingId>/confirm`

   The replies are:
   - `{"status": "waiting"}`
   - `{"status": "paired", "token": "<opaque>", "personId": "keran", "personName": "Keran"}`
   - `403 {"error": "refused"}` (Cancel)
   - `410 {"error": "expired"}`

The real gate is a tap on the console: someone has to be standing at the
treadmill. The code proves to the person that the phone is talking to this
console and not another one on the network. The console stores only a hash of
the token. Removing a person on the console unpairs their phones.

The phone keeps the token in its Keychain and sends it on every other request,
as `Authorization: Bearer <token>`. Unpairing on the console revokes it, after
which every request returns `401`. The phone then shows "Unpaired on the
treadmill".

## Info (no token needed)

`GET /v1/info` returns
`{"api": 1, "consoleId": "…", "model": "NordicTrack C 1750", "app": "0.9.6", "pairing": false}`

`pairing` is true while a Pair phone screen is open.

## Walks: console → phone

### `GET /v1/walks`

The paired person's walks that the phone has not yet confirmed as saved,
oldest first:

```json
{"walks": [{
  "id": "6f1c…",            // UUID minted by the console when the walk starts
  "personId": "p1",
  "startedAtMs": 1766300520000,
  "endedAtMs": 1766303160000,
  "activeS": 2490,           // excludes pauses
  "distanceM": 5210,         // from the belt
  "climbM": 186,
  "boardKcal": 401,          // what the board reported; the phone recomputes
  "avgHr": 128, "maxHr": 151, // 0 when there was no heart rate
  "plan": "Hospital hill",    // "" for a free walk
  "machine": "NordicTrack C 1750"
}]}
```

### `GET /v1/walks/<id>`

One walk in full:

```json
{
  "summary": { …as above… },
  "events": [
    {"tS": 0,    "type": "segment", "label": "Warm up"},
    {"tS": 600,  "type": "pause"},
    {"tS": 640,  "type": "resume"},
    {"tS": 900,  "type": "segment", "label": "Climb 1"}
  ],
  "trace": {
    "columns": ["tS", "distanceM", "speedKph", "gradePct", "hrBpm"],
    "rows": [[0, 0, 3.2, 2, 0], [1, 0.9, 3.4, 2, 0], …]
  }
}
```

- **Trace rows** are one a second **while the belt runs**. A pause leaves a gap
  in `tS`, not a run of zero rows. `distanceM` is cumulative belt distance.
  `hrBpm` is 0 when no heart rate source was connected.
- **Columns are named.** The phone finds each column by name, so the console
  can add columns later.
- **Event types:** `pause`, `resume`, `segment`. A segment runs until the next
  segment or the end of the walk.
- An hour at 1 Hz is about 3,600 rows, roughly 70 KB.

### `POST /v1/walks/<id>/saved`

Sent with `{"healthId": "<uuid or null>"}`, and returns `204`.

The phone has saved the walk, in Health or in its own history if Health is
off. The console may now delete the trace. Its own summary in `history.json`
stays. The console keeps unsaved traces for the last 30 walks, so a phone that
never comes back can't fill the disk.

### `GET /v1/history`

Summaries of the person's walks from before traces existed, as `[summary]`, the
same shape as `GET /v1/walks`. Walks that also have a trace are left out.

### `GET /v1/live`

What the belt is doing now, so a form look can be tagged with its speed and incline:

```json
{ "session": "running", "moving": true, "speedKph": 8.0, "gradePct": 2.0,
  "elapsedS": 912, "who": "Keran", "plan": "" }
```

`session` is `warmup`, `running`, `paused`, `cooldown`, `summary` or `welcome`. A cool-down
done by hand, by turning the speed down, stays `running`.

Read only: the phone never starts, stops or changes the belt.

### `POST /v1/cue`

A form cue from the phone's coach, during a walk: `{ "line": "...", "detail": "..." }`.
The console passes it through its own coach's gaps (at most one form cue every three
minutes, and never within 90 seconds of any other line), then shows it in the coach
ribbon and has Home Assistant say it when that voice is on. Reply:

```json
{ "accepted": true, "voiced": false }
{ "accepted": false, "voiced": false, "reason": "busy" }
```

`busy`: the coach spoke recently; offer it again later. Any other reason (`coach_off`,
`not_walking`): the console won't say it, so the phone does. When accepted but not
voiced, the phone speaks it too.

## Phone → console

### `PUT /v1/profile`

Sent with `{"weightKg": 82.0, "age": 52, "restingHr": 58, "maxHr": null}`, and
returns `204`.

A `null` means Health doesn't know. The console keeps its own value for that
field. Weight lets the console show the same energy figure the phone writes
to Health.

### `PUT /v1/routes`

Sent with:

```json
{"routes": [{"id": "…", "name": "Coastal track", "distance_m": 6300,
             "climb_m": 148, "segments": [[0, 120, 2], [120, 340, 4], …]}]}
```

It returns `204`. The body replaces this person's routes. The format is the
existing `routes.json` format, so `Routes.kt` reads it as it is. Only the
incline steps travel; no location leaves the phone.

### `DELETE /v1/pair`

Returns `204`. The phone unpairs itself, and the console forgets its token.

## Later, not in version 1

- `POST /v1/live/hr` with `{"bpm": 131}`: Watch heart rate for the coach,
  during a walk.
- The same bodies over a private Bluetooth GATT service, beside FTMS.
