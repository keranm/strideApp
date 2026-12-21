# Form coaching from a camera

Research notes, 21 December 2026. Nothing here is built yet. Builds on
`companion-app.md`.

The idea: a phone or Mac beside the treadmill watches the run. The coach
corrects form as you go ("head up", "land under your hips"), sums up at the
end, and tracks whether your form improves week to week.

## 1. Is it possible?

Yes, but not by streaming video to a language model. Split the job three ways:

| Job | What does it | Where it runs | Cost |
|---|---|---|---|
| **Eyes:** where are the joints, every frame | A pose model (MediaPipe Pose, or Apple's Vision) | On the phone or Mac | Free |
| **Judgement:** is the foot landing too far forward? | Geometry on those joints, then rules | Phone works out the numbers; `Coach.kt` decides | Free |
| **Words:** the cue, the summary, the weekly trend | Canned lines live; optionally a language model for the weekly write-up | Console, plus optional LLM | Cents, or free |

That's how your Antigravity report was made. MediaPipe tracked 9,901 frames,
and the numbers (cadence 143 spm, shin +8.9°, head +52°) came from geometry on
the joint positions. The language model only wrote the report around them. A
model looking at video can't measure a shin angle to a degree. A pose model
plus trigonometry can.

### How it would work

1. **Camera:** the companion app (`companion-app.md`) on an iPhone or Mac,
   side-on to the treadmill, at hip height, with your whole body in frame.
2. **Pose, on the device:** MediaPipe Pose at 30–60 frames a second. Use
   MediaPipe rather than Apple's Vision: Vision's 2D skeleton has no heel or toe
   points, so it can't tell a heel strike from a forefoot one.
3. **Metrics over a rolling window** of about ten strides (4–5 seconds):
   cadence, shin angle and foot position at landing, knee bend, trunk lean, head
   angle, bounce, elbow angle. The same set as the Antigravity report.
4. **Sent to the console** over wifi or Bluetooth: a few numbers every few
   seconds. Video never leaves the camera device.
5. **`Coach.kt` decides whether to say anything.** It uses thresholds with
   hysteresis and cooldowns, like its existing rules. One cue at a time, as the
   report advises.
6. **The cue is spoken,** and shown on screen. A held correction gets
   acknowledged ("that's it, 152").

### Things the treadmill makes easier

- **Real measurements instead of guesses.** The report assumed you're 175 cm to
  turn pixels into centimetres. STRIDE knows the belt speed, and the camera
  counts cadence, so stride length = speed ÷ cadence. That's a real distance to
  scale everything else by.
- **Incline is known,** so each reading is tagged with the grade it was taken
  at. Your 9.5% form is compared with your 9.5% form, not with 2%.
- **The phone's own motion sensor** tells it which way is down, so a slightly
  tilted camera doesn't skew trunk lean.
- **Plans can coach form deliberately.** "Two minutes at 155 spm" becomes a plan
  step, the same way incline already is.

### One design rule from your own report

Your head is down because you're looking at the console. So form cues have to
be **audio first**. On screen they should be big, brief and high up, never
something you have to read. A coach that says "head up" and then puts text at
belt level would cause the problem it's correcting.

### What could go wrong

- **Setup.** Side rails and the console upright hide the legs at some angles.
  The app needs a setup screen that shows the skeleton and says "move the
  camera back".
- **The far side of the body is hidden.** A side view sees one leg clearly.
  Alternating left and right strides is fine for cadence, but less sure for the
  far leg's landing.
- **Light and clothes.** Dark leggings against a dark wall track badly. The app
  should report when tracking confidence drops, and stay quiet rather than
  coach on bad data.
- **Heat and battery** over 30–60 minutes of camera use. Keep the device on a
  charger and analyse at 30 fps, not 60.

## 2. What would it cost?

For a 30-minute run (1,800 seconds), at Google's published rate of 258 tokens a
second for video sampled at one frame a second, and $1–2 per million input
tokens. Prices change, so treat these as orders of magnitude.

| Approach | Per run | Per month, run daily | Does it work? |
|---|---|---|---|
| **Stream to a cloud model, 1 frame a second** | ~$0.50–1 input, more for live sessions | ~$15–30+ | No. A stride takes about 0.4 s and a foot strike about 0.2, so one frame a second can't see landing at all |
| **Stream to a cloud model, 30 frames a second** | ~$14–28 input | ~$400–800 | Barely, and still guessing angles |
| **Pose on the device, rules on the console** | $0 | $0 | Yes. This is the recommendation |
| **…plus an LLM for a weekly write-up** from the numbers | — | Under $0.10 | Yes |
| **…or Apple's on-device model** for the write-up (iOS 26) | $0 | $0 | Probably good enough for a summary paragraph |

The cost is in the device's battery and heat, not in tokens.

## 3. The simplified version: samples once a week

Worth building first. Snapshots save the effort of making live cueing feel
right, not money.

- **During the run:** the app records 5 clips of about 10 seconds, chosen to
  match the plan: early at the base grade, on the steepest climb, just after
  it, and the last few minutes. Those are exactly the moments your report found
  interesting.
- **Afterwards:** pose and metrics run on the clips on the device, which takes
  seconds. The coach gives a short summary on the console and saves the
  numbers to your history.
- **Weekly:** a comparison with last week, at the same grades. "Cadence up from
  141 to 149 at 2%. Still dropping to 135 after climbs."
- **Optional:** a few still frames with the skeleton drawn on, so you can see
  it.

It also gives us a dataset of your real numbers to set the live thresholds
from, before any live cue is ever spoken.

If it went to a cloud model instead: 5 × 10 s at 30 fps is about 390k tokens,
or roughly $0.40–0.80 a run. Affordable once a week, but less accurate than on
the device. No reason to.

## 4. Other options

- **Apple Watch running metrics, no camera.** The Watch records stride length,
  vertical oscillation (bounce), ground contact time and running power, and the
  companion app can read them live during a workout. Cadence and bounce, your
  two biggest numbers, would come with no camera at all. Not yet checked: how
  many of these the Watch records on a treadmill rather than outdoors.
- **A cadence metronome in the coach.** Your report's top fix is cadence, and
  the fix is a beat to step to. The coach can play a click or a soft beat at the
  target (150, then 155), fading in when you drop below it. That needs no
  camera, and it could ship first.
- **Upload a clip for a form check,** the way you did with Antigravity: film
  with the phone, and the companion app analyses it on the device. That's the
  snapshot version without the scheduling, and a good first test of the
  pipeline.
- **Your two videos as test data.** `IMG_0428.MOV` and `IMG_0429.MOV` with the
  Antigravity numbers are a ready-made check. Our pipeline should get about
  143 spm, +9° shin and +52° head on the same footage.

## Does it need a language model?

No. Live cues are rules choosing from canned lines, which is what `Coach.kt`
already does. Summaries and week-on-week comparisons are templates over
numbers ("Cadence up from 141 to 149 at 2%"). A model would only add a chattier
weekly write-up and the ability to answer questions about it.

### Using a Claude Pro account instead of paying for an API

STRIDE can't sign in with a Pro account and call Claude itself. Since early
2026 Anthropic's terms forbid third-party apps from using Free, Pro or Max
logins. Paid use from an app means an API key.

What is allowed is the other way round: you talk to Claude in Claude's own
apps, and STRIDE hands Claude the data.

- **Share the weekly report.** The companion app's report gets a Share button.
  Send it to the Claude app on the iPhone and ask about it. Simplest, and works
  anywhere.
- **Drop reports in a Drive or iCloud folder.** Claude's Google Drive connector
  reads them, the same way it read the Antigravity report in the Run folder.
- **A local MCP server for Claude Desktop on the Mac.** Small tools like "form
  summary for this week" that read from the console over wifi. Then "how's my
  form?" in Claude Desktop just works, on the Pro plan. Desktop only; remote
  connectors would need a server on the public internet, which this project
  avoids.

None of these reach the coach during a run, but nothing during a run needs
them.

## Suggested order

1. **Cadence metronome in the coach.** No camera, and it targets the biggest
   problem now.
2. **The on-device pipeline, checked against your two videos** until the
   numbers match the Antigravity report.
3. **Snapshot mode** in the companion app: 5 clips a run, summary afterwards,
   weekly comparison.
4. **Watch running metrics,** live, if the treadmill question checks out.
5. **Live cues,** with thresholds set from your snapshot history.

## Sources

- [Vertex AI pricing (video tokens per second, model prices)](https://cloud.google.com/vertex-ai/generative-ai/pricing)
- [Gemini API pricing](https://ai.google.dev/gemini-api/docs/pricing)
- [Gemini forum: cost of long-running live video sessions](https://discuss.ai.google.dev/t/gemini-live-2-5-token-counting-what-is-the-expected-cost-of-long-running-video-session/99245)
- [Apple: 3D body pose request](https://developer.apple.com/documentation/vision/vndetecthumanbodypose3drequest)
- [WWDC23: 3D body pose and person segmentation](https://developer.apple.com/videos/play/wwdc2023/111241/)
- [Apple forums: body pose request speed on iPhone 11](https://developer.apple.com/forums/thread/679909)
- [Anthropic bans subscription logins in third-party apps (The Register, Feb 2026)](https://www.theregister.com/2026/02/20/anthropic_clarifies_ban_third_party_claude_access)
- [Claude: custom connectors using remote MCP](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp)
- Your `running_form_coaching_report.md` (Drive, Run → Running Form Analysis)
