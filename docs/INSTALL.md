# Installing STRIDE

This takes your treadmill from iFit to STRIDE. Allow about an hour.

Read [SAFETY.md](../SAFETY.md) first. A factory reset puts iFit back at any point.

Most steps are the same on every console. Where Gen 7 (Android 13) differs, it's marked **Gen 7**. If your console doesn't match what's written here, [tell me](https://github.com/keranm/strideApp/issues/new/choose) and I'll fix the guide.

## What you need

| | |
|---|---|
| A treadmill | A NordicTrack or ProForm with an Android screen. See [Step 0](#step-0-check-your-treadmill). |
| A computer | macOS, Linux or Windows, with `adb`. On Windows, see [Windows notes](#windows-notes). |
| A paperclip | For the reset button. |
| Home Assistant | Optional, with an MQTT broker. The scripts need Python 3.9 or newer. |

Part 1 gives you a working treadmill. Part 2 adds Home Assistant.

---

## Step 0. Check your treadmill

On the console, open **Settings → About tablet** (**About phone** on some Gen 7 consoles) and note two things:

- **Android version:** 7, 9 or 13.
- **Build number:** `EKA2_…` and `MKA…` are Gen 6 or earlier. `VKX1_…` is Gen 7.

[treadmills/](../treadmills/README.md) lists every machine STRIDE has been tried on. If yours isn't there, carry on: [step 1.6](#16-identify-your-motor-board) checks the motor board.

---

## Part 1. Setting up the console

### 1.1 Factory reset

You enter privileged mode (step 1.2) from the initial iFit welcome screen before signing in. Doing a factory reset gets you cleanly to that screen with no iFit account signed in, and it's also your safety net if anything goes sideways later. If your console is already sitting on the signed-out welcome screen, you can try step 1.2 first and come back here if needed. Either way, keep the console off Wi-Fi for now.

**Gen 7:** iFit won't let you sign out while offline (it just shows a "no internet connection" screen). Rather than going back online to sign out, just factory reset it.

1. Find the pinhole reset button. You'll need a paperclip or SIM ejector tool.
   - **Gen 6:** usually a single small hole on the side panel or top edge of the console.
   - **Gen 7 / 2026:** reported on the left side of the tablet enclosure.
2. Hold the pinhole button in while flipping the treadmill's main power switch on.
3. Keep holding until you see *System recovery* in blue text, then let go.
4. Let the reset finish (it takes about five to ten minutes).
5. **Do not connect to Wi-Fi yet.** Stay offline until iFit is disabled in step 1.3.

### 1.2 Enable privileged mode

On the iFit welcome screen:

1. Tap an empty area of the screen ten times.
2. Wait seven seconds (nothing will pop up during the pause).
3. Tap the same spot ten more times.
4. A challenge code will appear. You can get the matching response code either by calling NordicTrack support or using a third-party calculator like
   <https://getresponsecode.com> (not affiliated with this project).
5. Enter the response code.
6. The console should open the Android apps screen. Tap **Settings**.

**Gen 7:** Privileged mode opens iFit's maintenance menu instead (*clear update files*, *clear admin cache*, *sleep*, *screen saver*, *check for updates*, and *CS help*). **Do not tap "check for updates".** You can open Android Settings from there, or swipe down from the top edge of the screen and tap the gear icon.

### 1.3 Stop iFit from locking you back out

Do this before joining Wi-Fi or rebooting, otherwise iFit will undo everything the next time the console starts up.

Open **Settings → Apps** and handle two apps:

**iFit Admin** (`com.ifit.eru`):

1. Tap **Force stop**.
2. Go to **Settings → Apps → Special access → Display over other apps** and set iFit Admin to **Not allowed**.
3. Go to **Settings → Apps → Special access → Modify system settings** and turn iFit Admin off.

![iFit Admin app info](screenshots/install-ifit-admin.png)

![Display over other apps](screenshots/install-display-over-other-apps.png)

Because iFit Admin is a system app, you can't uninstall it from the UI; force-stopping it and revoking those two permissions is enough for now.

**iFit** (`com.ifit.standalone`):

1. Tap **Force stop**.
2. Tap **Uninstall**.

![iFit app info](screenshots/install-ifit-app.png)

**Gen 7 notes:**

- **Force stop** on iFit Admin won't stay greyed out because it restarts itself right away. That's normal; `unchain.sh` disables it properly in step 1.5.
- After a factory reset there is no `com.ifit.standalone` app yet (Gen 7 downloads it during online setup, which you skipped by staying offline), so you can skip uninstalling it.
- Gen 7 splits iFit across several hidden system packages (`com.ifit.gandalf`, `arda`, `rivendell`, `mithlond`, `eriador`, `glassos_service`). Leave those for `unchain.sh` in step 1.5.

### 1.4 Enable ADB over Wi-Fi

1. Go to **Settings → About tablet** (or **About phone**).
2. Tap **Build number** seven times until it confirms Developer Mode is enabled.

   ![Build number](screenshots/install-build-number.png)

3. Go to **Settings → Developer options**.

   ![Developer options](screenshots/install-developer-options.png)

4. Turn on **USB debugging**.

   ![USB debugging](screenshots/install-usb-debugging.png)

5. Swipe down the notification bar, long-press **Wi-Fi**, and join your home network.
6. Go to **Settings → About tablet** (or **About phone**) and note the console's **IP address**.

   ![IP address](screenshots/install-ip-address.png)

From your computer:

```sh
adb connect <console-ip>:5555
adb devices
```

✅ You should see the console listed as `device` (not `unauthorized` or `offline`).

If it says `unauthorized`, look at the console screen. Android asks **Allow USB debugging?** the first time a computer connects. Tick **Always allow from this computer** and tap **Allow**, then run `adb devices` again. A factory reset forgets this, so expect the prompt again after every reset. If you missed it, `adb disconnect` then `adb connect <console-ip>:5555` brings it back.

**Gen 7 (Android 13 Wireless debugging):** If port 5555 is refused and Developer options has **Wireless debugging**, you'll need to pair first. Make sure you have Android platform-tools 30 or newer (`adb version`), because older `adb` builds don't support wireless pairing.

1. Turn on **Wireless debugging**, tap into it, and tap **Pair device with pairing code**.
2. Note the IP address, *pairing* port, and six-digit code from the popup. (The main Wireless debugging screen shows a separate *connect* port, and the pairing port/code change each time you open the dialog.)
3. On your computer:

   ```sh
   adb pair <console-ip>:<pairing-port> <code>
   adb connect <console-ip>:<connect-port>
   adb devices
   ```

You only have to pair once per computer, though the connect port changes after a reboot so check it again if you reconnect later. If the port numbers are hard to read, `adb mdns services` shows both `_adb-tls-pairing` and `_adb-tls-connect` on your network so you only need the six-digit code from the screen.

**If iFit takes over again as soon as you join Wi-Fi:** let your computer get in first. You'll need the console's IP address from an earlier try, or from your router. Before you join Wi-Fi in step 5, start this on your computer from the strideApp folder:

```sh
IP=<console-ip>
until adb connect $IP:5555 | grep "connected to"; do sleep 1; done
STRIDE_DEVICE=$IP:5555 ./tools/unchain.sh
```

Then join Wi-Fi. It keeps retrying until it connects, then runs step 1.5 for you, which disables iFit Admin first. Watch the console for **Allow USB debugging?** and accept it quickly. This is for consoles that use port 5555, not Wireless debugging.

Leave USB debugging turned on after this.

### 1.5 Check and run `unchain.sh`

Have a read through [`tools/unchain.sh`](../tools/unchain.sh) before running it. It performs five steps in order:

1. Disables `com.ifit.eru` and revokes `SYSTEM_ALERT_WINDOW` and `WRITE_SETTINGS`.
2. Disables the remaining iFit packages (including `com.ifit.glassos_service` on Gen 6 and Gen 7).
3. Enables developer settings and keeps the screen awake.
4. Installs a basic Android launcher.
5. Installs STRIDE (if you've built it locally) and sets it as the home app.

Pass `STRIDE_KIOSK=0` if you'd rather skip setting STRIDE as the default home launcher (the script prints the command to undo that).

```sh
./tools/unchain.sh
```

**Gen 7:** Pass your connect address (and optionally your pairing details so the script pairs for you):

```sh
STRIDE_PAIR=<console-ip>:<pairing-port> STRIDE_PAIR_CODE=<code> \
STRIDE_DEVICE=<console-ip>:<connect-port> STRIDE_KIOSK=0 ./tools/unchain.sh
```

On Gen 7, disabling `com.ifit.launcher` prints a `SecurityException` because privileged mode already disabled it. That's harmless; the important line to look for is `Package com.ifit.eru new state: disabled-user`.

> Because the console's USB port is connected internally to the motor board, Wi-Fi ADB is normally your only way to connect from a computer. Some consoles disable Wi-Fi ADB after a full power cycle, so test that before relying on it. STRIDE itself doesn't need ADB once installed.

### 1.6 Identify your motor board

`console/usbprobe` is a small read-only diagnostic app that checks what motor board is attached. It only sends identity and read requests, so it cannot move the belt or incline. It detects both Gen 6 (FitPro 1, USB product `0x0002`) and Gen 7 (FitPro 2, `0x0003`) boards automatically.

The easy way is the prebuilt probe. Download `usbprobe-*.apk` from [the latest release](https://github.com/keranm/strideApp/releases/latest) and run:

```sh
adb install -r usbprobe-*.apk
adb shell am start -n dev.stride.usbprobe/.MainActivity
```

Or build it yourself (needs JDK 17 and the Android SDK):

```sh
cd console/usbprobe
./run.sh
```

Check what appears on the console screen.

✅ **Gen 6:** You should see the board type, device ID, and limits (for example FitPro, device `0x04`, incline -3% to +12%, speed 1.6 to 20 km/h).

If it reports that the USB device is already claimed, `com.ifit.eru` has restarted; re-run `tools/unchain.sh`.

**Gen 7:** iFit's motor service (`com.ifit.glassos_service`) grabs the USB board and restarts itself after a normal force-stop. `unchain.sh` disables it automatically, but if `usbprobe` says the device is claimed, disable it manually:

```sh
adb shell pm disable-user --user 0 com.ifit.glassos_service
```

Leave it disabled while using STRIDE (you can always re-enable it later with `pm enable` if you switch back to iFit).

✅ **Gen 7:** `usbprobe` shows product info, the number of advertised features, and live `SYSTEM_MODE`, `WORKOUT_STATE`, speed, and incline readings. Pulling the safety key should switch `SYSTEM_MODE` from 1 (`IDLE`) to 2 (`DMK`). Serial numbers are only printed to logcat, so a photo of the screen is safe to share.

Once you've recorded the output, uninstall the probe:

```sh
adb uninstall dev.stride.usbprobe
```

Both `usbprobe` and STRIDE register for the same USB motor board, so leaving `usbprobe` installed makes Android ask which app to open every time.

Please [open an issue](https://github.com/keranm/strideApp/issues) with whatever `usbprobe` reported (working or not) so we can keep expanding the [`treadmills/`](../treadmills/README.md) list.

### 1.7 Install STRIDE

You can either install the pre-built release APK or compile it yourself. Both give you the exact same app, though they use different signing keys (see the note below before choosing).

#### Option A: Install the released APK

No build tools needed, just `adb` from step 1.4.

Download `stride-*.apk` from [the latest release](https://github.com/keranm/strideApp/releases/latest) and run:

```sh
adb install -r stride-*.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

If you want to verify the APK signature, check the signing certificate fingerprint (which stays the same across releases): `CN=STRIDE, O=The Idea Works, C=AU`, SHA-256 `274a6f2e308df50e1e4219f5bd1f4aca5fda8ccd5feccc7c52579c0c8dd302e8`:

```sh
apksigner verify --print-certs stride-*.apk
```

Release APKs are built in GitHub Actions with no baked-in MQTT credentials. You enter your own broker details on the console in step 2.1 if you use Home Assistant.

#### Option B: Build it yourself

Requires JDK 17 and the Android SDK.

```sh
cd console/stride
./run.sh
```

`run.sh` compiles, installs, launches STRIDE, and tails the log (looking for the Android SDK in `ANDROID_HOME` or `~/Library/Android/sdk`).

Without a signing keystore configured in `local.properties`, `run.sh` builds a debug APK. Debug builds have `debuggable=true` (which exposes app preferences over ADB and opens WebView DevTools), which is great for testing and less ideal for a long-term install. To build a signed release APK yourself, configure a keystore using the four properties documented at the top of `console/stride/app/build.gradle.kts` and run `./run.sh release`.

#### Picking Option A vs Option B

Android tracks apps by their signing key, so you cannot install a locally built APK over the GitHub release APK (or vice versa) without running `adb uninstall dev.stride.hud` first, which wipes your console settings and local workout history. Pick whichever method you prefer and stick with it.

✅ Once installed, the console should open to the STRIDE welcome screen and logcat should show `limits: <min>..<max> km/h, <min>..<max> %`.

**Gen 7 tips:**

- When Android asks **"Allow STRIDE to access iFIT-LargeX?"**, tick *Always open STRIDE...* and tap **OK**. If the popup disappears before you tap it, press **ASK AGAIN** on STRIDE's screen.
- Logcat should also print `fp2: model '...'` and `fp2: subscribed`.
- The belt's slowest speed is around 1.5 km/h. Taking the speed down to 0 pauses the belt without ending the workout, and tapping up resumes from 1.5 km/h.
- The fan button doesn't work on Gen 7.
- If you ran `unchain.sh` with `STRIDE_KIOSK=0`, it grants *Display over other apps* so Android 13 lets STRIDE auto-launch on boot while keeping the normal Android launcher available. Pin STRIDE to the dock for quick access, and give the console a minute after changing settings before switching off at the wall.

### 1.8 First run

1. Clip on the safety key and stand beside the treadmill, not on it.
2. In **Settings → Who works out**, add yourself. Your age turns on heart rate zones.
3. In **Settings → Display**, choose kilometres or miles.
4. Start a manual workout. The belt moves straight away.
5. Change the speed and incline, then try PAUSE, RESUME, COOL DOWN and STOP.
6. Start again and pull the safety key.

✅ The belt does what the screen says, distance counts up, and the key stops it.

**[Using STRIDE](USING.md)** covers everything else. If you don't use Home Assistant, you're finished.

---

### 1.9 Workout dates on an offline console

Some consoles lose the date at power-off ([#21](https://github.com/keranm/strideApp/issues/21)).
If a named walk ends before the clock is set, STRIDE can recover its start
time in local history when Android receives the correct date during that
same boot. Set the date and time in Android Settings before switching off.
A power cut before correction leaves the date unknown. Existing phone exports
and previously sent messages are not rewritten.

If the console has LAN access but no internet, Android 9 users have reported
success with a local NTP server. Check the current values first and keep them
for rollback. Replace the example hostname with your own reachable time server.

```sh
adb shell settings get global ntp_server
adb shell settings get global auto_time
adb shell settings put global ntp_server time.example.org
adb shell settings put global auto_time 1
```

After a normal restart, check the date and time zone. Firmware support varies.
Restore each original value with `settings put`. For a value originally shown
as `null`, use `adb shell settings delete global ntp_server` or
`adb shell settings delete global auto_time` as appropriate.

## Part 2. Home Assistant (optional)

### 2.1 Connect the treadmill over MQTT

You'll need the standard [Home Assistant MQTT integration](https://www.home-assistant.io/integrations/mqtt/) and an MQTT broker. No custom component or HACS package is required.

1. On the treadmill, go to **Settings → Home Assistant**.
2. Enter your broker host, port, username, and password.
3. Tap **Test**.

✅ A **Treadmill** device should appear under **Settings → Devices & Services → MQTT** with speed, incline, distance, elapsed time, pulse, calories, mode, and workout entities. A separate device will also appear for each person the first time they finish a workout.

### 2.2 Optional: daily, weekly, and monthly totals

Because the treadmill resets its session distance counter on every workout, Home Assistant handles accumulating daily, weekly, and monthly totals.

1. Copy [`homeassistant/packages/stride.yaml`](../homeassistant/packages/stride.yaml) into your Home Assistant config folder as `packages/stride.yaml`.
2. Make sure `configuration.yaml` loads packages:

   ```yaml
   homeassistant:
     packages: !include_dir_named packages
   ```

3. Restart Home Assistant.

✅ `sensor.treadmill_distance_weekly` should exist and show a value (not `unavailable`).

If it stays `unavailable`, your treadmill device in Home Assistant probably has a different prefix than `treadmill`. Update `treadmill_prefix` in `stride.conf` and the `source:` entity IDs in `packages/stride.yaml` to match.

### 2.3 Optional: spoken coach voice with Home Assistant and Piper (no LLM needed)

The in-workout coach runs completely locally on the treadmill screen with no cloud service or API key required. If you also want those coaching cues **spoken aloud** through the console speaker, Home Assistant can synthesise speech locally using **Piper** (free, local neural TTS) and send the MP3 URL back to the treadmill over your LAN.

#### 1. Install Piper in Home Assistant OS

1. Go to **Settings → Add-ons → Add-on Store**, search for **Piper** (the official Home Assistant add-on), and click **Install**.
2. Open Piper's **Configuration** tab and pick a **`-medium`** quality voice (for example `en_GB-cori-medium`, `en_US-lessac-medium`, or `en_GB-alan-medium`).
   - *Tip on speed:* On a typical Home Assistant box, `-high` voices can take around 10 seconds per sentence, whereas `-medium` voices take about **2 seconds**. That lines up neatly with STRIDE's 5.5-second lookahead lead so spoken audio and the on-screen ribbon arrive together.
3. Turn on **Start on boot** and click **Start**.
4. Go to **Settings → Devices & Services**. **Piper** should show up under **Discovered**; click **Configure → Submit**.
   - If it doesn't show up automatically, click **+ Add Integration → Wyoming Protocol** and enter Host `core-piper` and Port `10200`.

✅ `tts.piper` should now appear under **Developer Tools → States**.

#### 2. Add the `stride_tts` REST command

Home Assistant doesn't expose a `tts.get_url` service call directly, so adding one small `rest_command` in `configuration.yaml` lets the automation generate a local MP3 URL without ever storing a long-lived Home Assistant token on the treadmill:

```yaml
rest_command:
  stride_tts:
    url: "http://127.0.0.1:8123/api/tts_get_url"
    method: POST
    headers:
      authorization: !secret stride_ha_token
    content_type: "application/json"
    payload: '{"engine_id": {{ engine | to_json }}, "message": {{ message | to_json }}}'
```

Add your long-lived Home Assistant access token to `secrets.yaml`:

```yaml
stride_ha_token: "Bearer eyJ..."
```

Then restart Home Assistant (adding a brand-new `rest_command` needs a full restart rather than a YAML reload).

#### 3. Install the live voice automation

```sh
cd homeassistant
cp stride.conf.example stride.conf   # skip if you already created it
# fill in ha_url, ha_api_token, mqtt_broker, mqtt_user, mqtt_pass
python3 stride_coach_live.py
```

By default, `stride_coach_live.py` installs **direct-TTS mode** (no LLM calls and no API credits needed):

- Automatically uses `tts.piper` if installed (you can override this with `coach_tts_engine:` in `stride.conf`, or let it fall back to `tts.google_translate_en_com`).
- Speaks the console's expanded `spoken` field so abbreviations like `8.4 km/h`, `15 s`, and `3½ min` are read naturally (*"8.4 kilometres an hour"*, *"15 seconds"*, *"3 and a half minutes"*).
- Sends back `tts_only: true` with the MP3 URL on `stride/coach/live`, and the console reveals the ribbon at the exact moment audio playback starts.

On the treadmill, check that **Settings → Coach → Home Assistant voice** is turned on and your profile in **Settings → Who works out** has coaching enabled.

*(If you still want an LLM in Home Assistant to rewrite live coaching lines instead of speaking the console's own lines, set `coach_ai_task` in `stride.conf` and run `python3 stride_coach_live.py --llm`.)*

### 2.4 Optional: reflective LLM coach, reminders, and people sync

If you also want morning check-ins, weekly reviews, post-workout phone notifications, or weigh-in / blood-pressure reminders written by an AI task in Home Assistant:

1. Open `homeassistant/stride.conf` and fill in the optional entities you want (leave any unused ones blank).
2. Set `coach_ai_task` to your Home Assistant AI entity (look under **Developer Tools → States** for `ai_task.`).
3. Run whichever scripts you want:

   ```sh
   python3 stride_coach_llm.py      # reflective coach and its trigger automations
   python3 stride_reminders.py      # weigh-in and blood-pressure reminders
   python3 stride_persons.py        # publishes your HA people to the console
   ```

✅ `script.stride_coach` should appear in Home Assistant. Running it with `kind: morning` and a `task` should populate `sensor.stride_coach`.

After running `stride_persons.py`, your Home Assistant users will also appear under *From Home Assistant* in **Settings → Who works out** on the console.

---

## Windows notes

The treadmill side doesn't care what OS your computer runs:

1. Download [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools) for Windows, unzip it, and add that folder to your `PATH` (check with `adb version` in a new terminal).
2. Install [Git for Windows](https://git-scm.com/download/win) and run the `.sh` scripts from **Git Bash** (plain `adb` commands work in PowerShell too).
3. To install STRIDE without building anything, use the released APK in [step 1.7 Option A](#option-a-install-the-released-apk).
4. For step 1.6, use the prebuilt `usbprobe-*.apk` from the same page.
5. To build either app yourself you'll need JDK 17 and Android Studio, which puts the SDK under `%LOCALAPPDATA%\Android\Sdk`. Set `export JAVA_HOME="/c/Program Files/<your JDK 17 folder>"` before `./run.sh`.

If Windows Firewall pops up the first time you run `adb`, allow it on private networks.

---

## If something goes wrong

1. Pull the safety key.
2. Switch the treadmill off at the wall.
3. If you want to return the console to stock, run a factory reset from recovery.

---

## Credit

Steps 1.1 to 1.4 are based on a community *NordicTrack Gen 6 modding guide*. If you know who wrote it, [tell me](https://github.com/keranm/strideApp/issues) and I'll credit them.

---

## Feedback on this guide

If any step didn't match your console or a ✅ check failed, please [open an issue](https://github.com/keranm/strideApp/issues) with your model and where you got stuck (for example *"Stuck at 1.1 on a 2019 Commercial 1750"*).
