# Workout sync: Strava, Apple Health, and routes from real runs

Research notes, 21 December 2026. Nothing here is built yet.

> **Parked, 21 December 2026.** Strava is too much hassle for the return, and
> Home Assistant is out of the Apple Health path. The plan now is a companion
> iPhone app: see [companion-app.md](companion-app.md). The Strava notes stay
> here in case it comes back.

## Short answers

| Question | Answer |
|---|---|
| Per-user Strava upload of treadmill workouts | Yes. STRIDE registers one Strava app; each person just logs in to Strava from their profile. A tiny token service keeps the app secret out of the APK. |
| Pull someone's past outdoor runs from Strava and turn them into a guided route | Yes, and it is the easier half. Distance and altitude streams feed the route converter we already have. |
| Treadmill workouts in Apple Fitness | Yes, but only through an iPhone app that writes a HealthKit workout. Strava will not do it for us. AH for HA is the obvious app. |

All of it is optional. The console has to keep working with none of it set up
(the standalone rule).

## The missing piece on the console

Every option below needs a per-second record of the walk: time, distance,
speed, incline, heart rate. The console doesn't keep one. `History.kt` stores a
summary per walk on purpose, and the only full trace is the one Home Assistant's
recorder happens to keep.

So step one is a session trace, written to a file per walk while it runs and
deleted once it has been uploaded (or after the last N walks). An hour at 1 Hz
is 3,600 rows, which is small. Export it as TCX first: it's plain XML, Kotlin can
write it with no new dependency, and it carries altitude, distance and heart rate
per point. FIT is better supported but needs Garmin's SDK.

## Strava upload, per user

### One STRIDE app, people just log in

What a walker should see: **Settings → Users → their name → Connections →
Strava → Connect.** They log in to Strava, approve, and that's it. No keys, no
developer pages, nothing to pay.

That means STRIDE (The Idea Works) registers one Strava app. The costs land on
the project, not on users:

- **A Strava subscription on the project's account.** Since 1 June 2026 the
  account that owns an API app needs one. The athletes who connect don't. One
  subscription covers every STRIDE user.
- **Capacity.** A new app serves 1 athlete, raisable to 10 without asking.
  Beyond 10, Strava reviews the app, with no deadline and no guarantee. Ten is
  enough for us plus a few testers. Apply for review once real users want it.
- **Rate limits are shared by every STRIDE user:** about 200 requests every
  15 minutes and 2,000 a day. A walk costs roughly five (one upload, a few status
  polls, a token refresh), so that's a few hundred walks a day before it pinches.

### The secret problem, and a token service

Strava's token exchange needs the app's client secret, and I found no sign that
Strava supports PKCE without one. Two ways to handle it:

1. **Bake the secret into release builds** from a CI secret, the way the signing
   key is handled now. It isn't in the source, but anyone can pull it out of the
   APK. If someone abuses it, Strava can revoke the app and every user loses
   Strava at once.
2. **A small token service** (for example a Cloudflare Worker on the free tier)
   that holds the secret and does exactly two things: swap a login code for
   tokens, and refresh tokens. Workouts and routes go straight between the
   console and Strava; the service never sees them.

I'd go with 2. It keeps the secret secret, and it fixes the login screen too:

- **Logging in on a treadmill is bad.** Typing an email and password on the
  console is clumsy, and Google and Apple sign-in refuse to run inside an
  embedded WebView, so anyone who signs in to Strava with those can't log in
  on the console at all.
- **With the service, the console shows a QR code instead.** The person scans
  it, logs in to Strava on their own phone, and the service's callback stores
  the tokens against a one-time code. The console polls until they arrive,
  usually a few seconds. It's the TV-app style of login.

Strava's June 2026 rule against middlemen is aimed at third-party data
platforms that pass activity data along. An app's own backend that only handles
tokens shouldn't count, but it's worth a one-line question to Strava's developer
support before building.

Forks and self-builds without the secret simply don't show Strava. An owner who
wants it badly can point their build at their own Strava app, but that's an
escape hatch, not the plan.

### The flow on the console

1. Settings → Users → name → Connections → Strava → **Connect**: a QR code.
2. The phone logs in to Strava; the console receives the tokens and stores them
   for that person. Scopes: `activity:write` to upload, `activity:read_all` to
   read past runs.
3. When a walk ends: build the TCX, `POST /api/v3/uploads` with
   `sport_type=Run` or `Walk`, then poll the upload until Strava says it's
   processed. If there's no network, queue it and retry later. Guests are never
   uploaded, same as `History`.
4. **Disconnect** deletes the tokens and calls Strava's deauthorize.

### Open risks

- **Elevation might not survive.** Developers uploading treadmill runs report
  Strava showing 0 m of climb when the file has it. Strava takes total ascent
  from the file only for devices with a barometer, and otherwise works it out
  from the altitude stream. Writing a cumulative altitude into every point, not
  just a total, is the thing to test first. This needs one real upload before
  anything else gets built on it.
- **`trainer` is deprecated.** Send `sport_type` instead. Marking a walk as
  indoor hides the map and takes it off segments, which is what we want anyway.
- **Token storage.** The tokens sit in the same app store that the
  `hardening.md` notes already flag as readable on debug builds.

## Strava runs → guided routes

This fits what's already there. AH for HA reads an outdoor walk from HealthKit,
and `RouteConverter.swift` turns it into `[startM, endM, incline]` triples that
reach the console over MQTT and are cached in `routes.json`.

Strava gives us the same raw material:

- `GET /athlete/activities` lists their runs and walks.
- `GET /activities/{id}/streams?keys=distance,altitude&key_by_type=true` returns
  the profile.

We don't need `latlng` at all, which keeps the rule from `iOS.md`: location
never reaches the console. `grade_smooth` is also available, but our converter
does its own smoothing, so start from altitude and distance.

The converter is pure Foundation, has a test harness (`tools/route_check.swift`),
and is ten numeric steps. Port it to Kotlin and check both against the same
synthetic hills. The console can then fetch a route itself, with no phone and no
HA, which suits the standalone rule better than the current path.

Two rules from Strava's API agreement apply here:

- **A user's Strava data can only be shown to that user.** Today `routes.json`
  is shared by everyone on the console. A Strava route has to belong to the
  person who imported it and be offered only to them.
- **No AI.** Strava's terms ban using API data in AI models. Strava-derived
  routes and runs must never reach `stride_coach_llm.py` or any LLM coach.
  `Coach.kt` is rule-based and on the console, so it's fine.

## Apple Fitness

Apple Fitness has no API of its own. The Fitness app and the rings read Apple
Health, so the job is getting a workout into Health. Only an iPhone (or Watch)
app can write one.

**Through Strava: no.** Strava's "Send to Health" only sends activities recorded
in Strava itself. Uploaded activities don't go on to Health.

**AH for HA writing workouts: the realistic path.** It already has the
HealthKit entitlement, already talks to Home Assistant, and HA already receives
every walk over MQTT. The work:

- Request write permission for workouts, distance, active energy and heart rate.
- Fetch finished walks from HA.
- Save each one with `HKWorkoutBuilder` as an indoor walk or run
  (`HKMetadataKeyIndoorWorkout`). Include belt distance, active energy, heart
  rate samples, and climb as `HKMetadataKeyElevationAscended`.

The active energy is what moves the rings. This reverses the "never writes to
Health" decision in `iOS.md`, so that decision needs revisiting on purpose. One
catch: if a Watch was also recording the walk, Health gets two workouts. Health
keeps the energy totals right by source priority, but the workout list shows
both.

It depends on HA, so it's a development path, not the standalone answer. For
development, an app signed with a free Apple personal team expires after 7
days. A paid developer account avoids that.

**Longer term:** `StrideV2.md` already describes the phone app connecting to
the console's FTMS service and running a live `HKWorkoutSession` with the
Watch. That removes HA from the path. GymKit stays out because it's closed.

**Not worth chasing:** FIT-to-Health importer apps. The ones I found are for
cycling, and I couldn't confirm any handles treadmill runs.

## Suggested order

1. **Session trace and TCX export on the console.** Everything else needs it.
2. **A one-off Strava upload test by hand,** to settle the elevation question.
3. **Register the STRIDE Strava app and the token service,** with QR login under
   Settings → Users → Connections.
4. **Strava route import.** Read-only, lowest risk, and reuses the converter.
5. **Strava upload,** per person, with a retry queue.
6. **AH for HA writing workouts to Health.**

## Questions for you

- Does The Idea Works' Strava account already have a subscription? That's the
  one cost, and it's ours, not the users'.
- Token service or secret-in-the-APK? I'd pick the service, for the QR login as
  much as the secret.
- Should Strava-imported routes live next to the HealthKit ones, tagged by
  owner, or replace that path for people who use Strava?
- Is the AH for HA write-back the one you want for Apple Fitness, accepting
  that it needs HA for now?

## Sources

- [Strava: Getting started (rate limits, capacity)](https://developers.strava.com/docs/getting-started/)
- [Strava API FAQ](https://communityhub.strava.com/developers-knowledge-base-14/strava-api-faq-12906)
- [Strava API changes in 2026 (Terra)](https://tryterra.co/blog/strava-api-changes-2026)
- [Strava API pricing in 2026 (appsforstrava)](https://appsforstrava.com/blog/strava-developer-program-changes-2026)
- [TechRepublic: Strava tightens API access (June 2026)](https://www.techrepublic.com/article/news-strava-api-scraping-crackdown/)
- [Strava: API agreement update, how data appears on third-party apps](https://support.strava.com/hc/en-us/articles/31798729397773-API-Agreement-Update-How-Data-Appears-on-3rd-Party-Apps)
- [DC Rainmaker: Strava's changes to kill off apps (Nov 2024)](https://dcrainmaker.com/2024/11/stravas-changes-to-kill-off-apps.html)
- [Strava: Authentication](https://developers.strava.com/docs/authentication/)
- [Strava: Uploading](https://developers.strava.com/docs/uploads/)
- [Strava API reference](https://developers.strava.com/docs/reference/)
- [Strava: Streams](https://strava.github.io/api/v3/streams)
- [Strava community: elevation missing after indoor FIT upload](https://communityhub.strava.com/developers-api-7/elevation-gain-missing-after-uploading-fit-file-to-strava-indoor-running-14137)
- [Strava support: Elevation](https://support.strava.com/hc/tl/articles/216919447-Elevation)
- [Strava support: Virtual and trainer activities](https://support.strava.com/hc/en-us/articles/216919587-Virtual-Trainer-Activities-on-Strava)
- [Strava support: Apple Health and Strava](https://support.strava.com/en-us/articles/15402024-apple-health-and-strava)
- [Expo: Apple developer program, free vs paid](https://expo.dev/blog/apple-developer-program-explained-free-vs-paid.md)
- [Ride Import (FIT to Health, cycling)](https://apps.apple.com/app/id6553947036)
