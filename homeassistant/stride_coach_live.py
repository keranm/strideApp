#!/usr/bin/env python3
"""
Install the live, in-workout voice half of the STRIDE coach.

The console runs its own local-first coaching engine at 5 Hz (see `Coach.kt`)
and publishes each moment — including both its concise HUD `line` and a
TTS-friendly `spoken` string — to MQTT:

    console  --MQTT stride/treadmill/event-->  here
    here     --MQTT stride/coach/live------->  console (mp3 URL, tts_only=true)

By default (`python3 stride_coach_live.py`), this installs **direct-TTS mode**
with zero LLM calls and zero API cost: it auto-detects local `tts.piper` (or
uses `coach_tts_engine` from `stride.conf`, falling back to Google Translate),
speaks `spoken`, and sends back the audio URL so the console lands ribbon and
voice together. Pass `--llm` to have `coach_ai_task` rewrite lines instead.

SPEECH NEEDS ONE PIECE OF YAML. Home Assistant has no `tts.get_url` *service* —
only `tts.speak`, which insists on a media_player entity, and the console cannot
be one. So an automation cannot produce the mp3 URL on its own. The alternative
was putting a long-lived HA token in the APK so the console could fetch its own
audio; that token grants full access to every device in the house, on the least
trusted machine on the network, which is a bad trade for a sentence about
running. Six lines of `configuration.yaml` keep the credential where it belongs:

    rest_command:
      stride_tts:
        url: "http://127.0.0.1:8123/api/tts_get_url"
        method: POST
        headers:
          authorization: !secret stride_ha_token
        content_type: "application/json"
        payload: '{"engine_id": {{ engine | to_json }}, "message": {{ message | to_json }}}'

with `stride_ha_token: "Bearer eyJ..."` in `secrets.yaml`. `to_json` on both,
not quotes: coach lines contain apostrophes and an unescaped one breaks the
payload.

Two things that cost an hour the first time. A first-time `rest_command` needs a
full HA **restart**, not a YAML reload — `rest_command.reload` only exists once
the integration has been set up once, so it cannot bootstrap itself. And TTS is
not ready for the first ~30 s after a restart: a call in that window fails with
`Provider ... not found` and a 500 that looks exactly like a config error.

Run:
    python3 homeassistant/stride_coach_live.py          # direct TTS (no LLM)
    python3 homeassistant/stride_coach_live.py --llm    # optional LLM rewrites
"""
import json
import os
import re
import sys
import urllib.request

from stride_config import HA, ai_task, conf, mqtt, optional, token, treadmill

# The persona is imported rather than restated: two coaches drifting into two
# different personalities is exactly the failure this avoids.
from stride_coach_llm import HA, PERSONA, VOICES, token

EVENT_TOPIC = "stride/treadmill/event"
LIVE_TOPIC = "stride/coach/live"

# Prefer Piper (fast, local neural voice) when installed; override via
# `coach_tts_engine` in stride.conf, or fall back to Google Translate.
DEFAULT_TTS_ENGINE = "tts.google_translate_en_com"
TTS_ENGINE = conf("coach_tts_engine", "")

W = conf("weight_entity", "")

# What each moment is for. The console sends the kind; this turns it into intent.
KINDS = {
    "warmup_done": "The warm-up just ended and the workout proper has begun. "
                   "Hand the session over to him.",
    "milestone": "He has just passed a distance marker. Mark it without ceremony.",
    "cooldown": "He has ended the workout and the belt is easing down. This is "
                "the first of a few lines while it does.",
    "cooldown_mid": "He is halfway through the cool-down and slowing. Share the "
                    "one thing in the detail and the console's line that is worth "
                    "taking away. Nothing to act on.",
    "cooldown_end": "The belt is about to stop. Tell him so, plainly and briefly. "
                    "He is still standing on it, so that matters more than style.",
    "resumed": "He paused and has started moving again. Acknowledge the restart, "
               "not the pause.",
    "pace_drop": "His pace has been below his session average for a while. He may "
                 "be tiring or may have chosen to ease off — you do not know which, "
                 "so do not assume. Never tell him to speed up.",
    "steady": "He has held a steady pace for several minutes. Notice the rhythm.",
    "hr_climb": "His heart rate has risen well clear of his own average for this "
                "session and stayed there. This is effort, not a problem — a "
                "pulse that climbs on a hill is the body doing its job. Say "
                "something useful about breathing and holding rhythm. You are "
                "not a doctor: do not diagnose, do not warn him about his "
                "heart, and do not suggest he stops or slows for medical "
                "reasons. Mention zones only if `hr_zone` is non-zero, and even "
                "then in words — see the note under it below.",
    "hr_settled": "His heart rate has come back down to his session average "
                  "after a spell of working harder, and he has not stopped. "
                  "That is recovery on the move and it is worth noticing once. "
                  "Keep it light — no physiology lecture, no numbers he does "
                  "not need.",
    "zone_low": "His heart rate has been sitting below the easy aerobic range "
                "this workout is aiming for, for a full minute. This is an "
                "invitation, not a correction — he may be deliberately taking "
                "it gently, and that is allowed. Offer the pace the console "
                "suggests, say it is there if he wants it, and let him decline "
                "it without being nagged. Never imply he is doing badly.",
    "zone_high": "His heart rate has been above the range this workout is aiming "
                 "for, for a full minute. Deal with form before pace: a longer "
                 "stride and longer breathing often settle it on their own, and "
                 "that is the first thing to say. Then offer the easier pace as "
                 "a fallback. Stay calm and matter-of-fact — a high heart rate "
                 "on a climb is the body working, not an emergency. You are not "
                 "a doctor: do not diagnose and do not tell him to stop for "
                 "medical reasons.",
    "checkin": "Nothing in particular has happened. He is still going. Say "
               "something small, or something about the session so far.",
    "segment": "The ground is about to change. Say what is coming and what to do "
               "with it — this is heard a few seconds BEFORE it arrives, so speak "
               "in the future, not the past. Never announce a hill he is already "
               "climbing.",
    "summary": "The workout is ending. This one line sits on the summary screen, "
               "beside the distance, time, calories and climb, which are all "
               "already printed there in large numbers. "
               "DO NOT REPEAT ANY OF THEM. "
               "\"Good work, 3 km in 5 minutes\" is worthless — he is looking at "
               "the 3 km. "
               "Say the thing the screen cannot: what the workout was like, what he "
               "did well in it, what held up or did not, what it means next to "
               "the workouts before it. If nothing stands out, one plain sentence "
               "is better than a manufactured observation. "
               "This is both shown and read aloud as he steps off, so keep it "
               "to something you would actually say out loud — two sentences at "
               "most, and it should sound like a person, not a report.",
}

# The rules that only apply mid-workout. The persona covers the rest.
WHO = conf("walker_name", "the runner")
LIVE_RULES = f"""
YOU ARE A COACH, NOT A COMMENTATOR
- He can see the numbers. Reading them back to him is worthless. Do not narrate
  what just happened — he already knows, he is standing on it.
- Coach him: ask for a little more or a little less, tell him what this stretch
  is for, tell him what to do with his body, or say the thing that gets him
  through the next two minutes.
- A suggestion beats an observation. "See if you can hold this to the top" beats
  "you are at four percent".
- Use his name almost never. Once in a session at most, and only if it lands.
  Every line starting with "{WHO}" is what a newsreader sounds like.

YOU ARE SPEAKING OUT LOUD, MID-WORKOUT
- This is read aloud through a speaker while {WHO} is walking or running. It is
  heard once and cannot be re-read.
- ONE sentence. At most 14 words. Shorter is better.
- Say numbers the way a person says them: "one kilometre", "twenty minutes".
  Never "1000 m" or "6.4 km/h".
- At most one number in the sentence. He cannot hold two while moving.
- No greeting, no sign-off, no question he has to answer.
- Never issue commands to change speed or incline. You may offer an optional
  pace suggestion when the prompt calls for one; he always decides.
- Never repeat anything in ALREADY SAID, in wording or in substance.
- Never open two consecutive lines the same way.
"""


def post(path: str, payload: dict, tok: str) -> str:
    req = urllib.request.Request(
        f"{HA}{path}", data=json.dumps(payload).encode(),
        headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"},
        method="POST")
    return urllib.request.urlopen(req).read().decode()


def get(path: str, tok: str):
    req = urllib.request.Request(
        f"{HA}{path}", headers={"Authorization": f"Bearer {tok}"})
    return json.loads(urllib.request.urlopen(req).read().decode())


def voice_block() -> str:
    """The same voice selector the reflective coach uses."""
    rest = "".join(f"{{% elif voice == '{k}' %}}{v}" for k, v in list(VOICES.items())[1:])
    return ("{% set voice = states('input_select.stride_coach_personality') %}"
            f"{{% if voice == 'Supportive Friend' %}}{VOICES['Supportive Friend']}"
            f"{rest}{{% endif %}}")


def kind_block() -> str:
    """Turn the event's `kind` into the intent for this particular line."""
    items = list(KINDS.items())
    out = "{% set k = trigger.payload_json.kind %}"
    out += f"{{% if k == '{items[0][0]}' %}}{items[0][1]}"
    for key, text in items[1:]:
        out += f"{{% elif k == '{key}' %}}{text}"
    out += "{% else %}" + KINDS["checkin"] + "{% endif %}"
    return out


INSTRUCTIONS = (
    PERSONA
    + "\n" + LIVE_RULES
    + "\nYOUR VOICE TODAY\n" + voice_block()
    + "\n\nWHAT JUST HAPPENED\n"
      "{{ trigger.payload_json.detail }}\n"
      + kind_block()
    + """

THE SESSION SO FAR
- Time so far: {{ (trigger.payload_json.elapsed / 60) | round(0) | int }} minutes
- Distance so far: {{ trigger.payload_json.distance }} m
- Pace right now: {{ trigger.payload_json.speed }} km/h (session average
  {{ trigger.payload_json.avg_speed }})
- Incline: {{ trigger.payload_json.incline }} %
- Calories: {{ trigger.payload_json.calories }}
{% if trigger.payload_json.pulse | int > 0 %}
- Heart rate: {{ trigger.payload_json.pulse }} bpm{% if trigger.payload_json.avg_pulse | int > 0 %}
  (session average {{ trigger.payload_json.avg_pulse }}, highest so far
  {{ trigger.payload_json.max_pulse }}){% endif %}
{% if trigger.payload_json.hr_zone | int > 0 %}
- Effort: {{ ['', 'barely ticking over', 'easy aerobic', 'steady',
              'working hard', 'flat out'][trigger.payload_json.hr_zone | int] }}
  for him. This workout is aiming for easy aerobic through steady.
  Say it in those words. Do NOT say "zone", do not say a percentage, and do
  not quote his maximum: it is estimated from his age with about ten beats of
  slack either way, and reciting it would give a rough number the authority of
  a measured one.
{% endif %}
{% elif trigger.payload_json.avg_pulse | int > 0 %}
- Heart rate: not reading at this moment — the strap has dropped out mid-workout
  and should be back shortly. Earlier in this session it averaged
  {{ trigger.payload_json.avg_pulse }} bpm. Say nothing about it; a gap in the
  signal is not something he did.
{% else %}
- Heart rate: not measured in this session. Say nothing about it.
{% endif %}

HOW THIS COMPARES
- Treadmill distance today, including this session so far:
  {{ states('sensor.treadmill_distance_daily') | float(0) | round(0) | int }} m
- Treadmill distance this week:
  {{ states('sensor.treadmill_distance_weekly') | float(0) | round(0) | int }} m
- Treadmill distance this month:
  {{ states('sensor.treadmill_distance_monthly') | float(0) | round(0) | int }} m
  These are running totals, not single sessions. Do not describe any of them as
  one workout, and do not call anything a record — you have not been shown one.
- He weighs {{ states('""" + W + """') }} kg, working towards 5 kg down.
  Only mention weight if the moment genuinely calls for it, which is rarely.

ALREADY SAID THIS SESSION — do not repeat any of these
{% for line in trigger.payload_json.said %}- "{{ line }}"
{% else %}- (nothing yet; this is the first thing he will hear)
{% endfor %}
"""
)


def automation(with_voice: bool, tts_engine: str) -> dict:
    """
    The TTS step is included only when `rest_command.stride_tts` actually
    exists.

    It cannot be guarded at runtime instead: `continue_on_error` does not
    suppress a missing service, so an automation referencing one that is not
    configured aborts at that step and never publishes the line at all — the
    coach loses its voice *and* its words. Deciding at install time means a
    missing rest_command costs exactly the audio, which is the whole point of
    the fallback.
    """
    speak = [{
        "action": "rest_command.stride_tts",
        "data": {"engine": tts_engine, "message": "{{ reply.data.line }}"},
        "response_variable": "audio",
    }] if with_voice else []

    return {
        "alias": "STRIDE — coach live (in-workout)",
        "description": "Turns a treadmill moment into one spoken sentence and "
                       "sends it back to the console.",
        # Queued rather than single: two moments can legitimately land close
        # together, and dropping one silently is worse than answering late.
        "mode": "queued",
        "max": 3,
        "triggers": [{"trigger": "mqtt", "topic": EVENT_TOPIC}],
        "actions": [
            {
                "action": "ai_task.generate_data",
                "data": {
                    "task_name": "stride live coach",
                    "entity_id": ai_task(),
                    "instructions": INSTRUCTIONS,
                    "structure": {
                        "line": {
                            "description": "The single sentence, spoken aloud. "
                                           "At most 14 words.",
                            "required": True,
                            "selector": {"text": None},
                        },
                    },
                },
                "response_variable": "reply",
            },
            *speak,
            {
                "action": "mqtt.publish",
                "data": {
                    "topic": LIVE_TOPIC,
                    # Never retained: a line from last week reappearing at the
                    # start of the next walk would be worse than silence.
                    "retain": False,
                    "payload": "{{ {'line': reply.data.line, "
                               "'kind': trigger.payload_json.kind, "
                               "'url': (audio.content.url "
                               "if audio is defined and audio.content is defined "
                               "else '')} | to_json }}",
                },
            },
        ],
    }


def tts_only_automation(tts_engine: str) -> dict:
    """
    Voice-only live coach: speaks the console's own local-first coaching line
    via Home Assistant TTS, with zero LLM calls and zero API cost.

    The console displays its line immediately at 0 ms and publishes it in
    `trigger.payload_json.line`. This automation synthesises audio for that
    line and sends back `tts_only: true` so the console plays it without
    re-flashing the ribbon.
    """
    return {
        "alias": "STRIDE — coach live (voice TTS)",
        "description": "Synthesises speech for the console's own live coaching "
                       "lines without calling an LLM.",
        "mode": "queued",
        "max": 3,
        "triggers": [{"trigger": "mqtt", "topic": EVENT_TOPIC}],
        "conditions": [{
            "condition": "template",
            "value_template": "{{ (trigger.payload_json.spoken | default(trigger.payload_json.line) | default('') | trim | length) > 0 }}",
        }],
        "actions": [
            {
                "action": "rest_command.stride_tts",
                "data": {
                    "engine": tts_engine,
                    "message": "{{ trigger.payload_json.spoken | default(trigger.payload_json.line) }}",
                },
                "response_variable": "audio",
            },
            {
                "action": "mqtt.publish",
                "data": {
                    "topic": LIVE_TOPIC,
                    "retain": False,
                    "payload": "{{ {'line': trigger.payload_json.line, "
                               "'kind': trigger.payload_json.kind, "
                               "'tts_only': true, "
                               "'url': (audio.content.url "
                               "if audio is defined and audio.content is defined "
                               "else '')} | to_json }}",
                },
            },
        ],
    }


def resolve_tts_engine(tok: str) -> str:
    if TTS_ENGINE:
        return TTS_ENGINE
    states = get("/api/states", tok)
    if any(s.get("entity_id") == "tts.piper" for s in states):
        return "tts.piper"
    return DEFAULT_TTS_ENGINE


def main():
    use_llm = "--llm" in sys.argv
    tok = token()
    services = get("/api/services", tok)
    with_voice = any(d["domain"] == "rest_command" and "stride_tts" in d["services"]
                     for d in services)
    tts_engine = resolve_tts_engine(tok) if with_voice else ""

    if use_llm:
        cfg_payload = automation(with_voice, tts_engine)
    else:
        if not with_voice:
            print("  rest_command.stride_tts is not configured in Home Assistant — "
                  "nothing to install in direct-TTS mode (pass --llm to install LLM mode).")
            return
        cfg_payload = tts_only_automation(tts_engine)

    print(post("/api/config/automation/config/stride_coach_live", cfg_payload, tok))
    post("/api/services/automation/reload", {}, tok)
    mode_label = "LLM + voice" if (use_llm and with_voice) else (
        "LLM (text only)" if use_llm else "direct TTS (no LLM)"
    )
    print(f"  automation installed and reloaded ({mode_label})")

    if with_voice:
        print(f"  rest_command.stride_tts found — the coach speaks, via {tts_engine}")
    else:
        print("\n  rest_command.stride_tts is NOT configured, so the TTS step was")
        print("  left out. The coach appears on the HUD and stays silent. Add the")
        print("  YAML from the top of this file to configuration.yaml, restart HA,")
        print("  and run this again to give it a voice.")


if __name__ == "__main__":
    main()
