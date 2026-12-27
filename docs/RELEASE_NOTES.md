# STRIDE 1.0.1

Run anywhere, with your own routes.

https://github.com/user-attachments/assets/0b8fd0aa-ee65-4d66-b722-a7cb2e337014

## Your own routes

Turn a run you've recorded into hills for your treadmill.

1. Drop a GPX file from Strava or Garmin into [theidea.works/stride/routes](https://theidea.works/stride/routes/). You get a code, like K7Q-M2P.
2. On the treadmill, choose **My routes**, then **ADD OR REMOVE**, and type it in.
3. Pick your route and press **BEGIN**. The deck follows the hills and you set the speed.

- **No file? Borrow one.** The [community routes](https://theidea.works/stride/routes/community/) include the Golden Gate Bridge and the Auckland waterfront.
- **Share yours** with the community, or just give the code to a friend.
- **Out and back.** One button on a route runs it there and back again.
- **It stays on the treadmill.** Once a route is fetched it works without internet.
- **Take one off** whenever you like.
- **Your GPS track never leaves your browser.** The website keeps the name, the hills, and the city if you add one.

[The guide](https://github.com/keranm/strideApp/blob/main/docs/USING.md#routes) covers it all.

## Also changed

- **My routes** is always there when you choose a workout. It used to appear only once you had a route.
- Eight routes fit on a page. It was four, and the rest were out of reach.
- The settings screen looks the same whichever interface you use.
- Long route names fit on their cards. They used to run into the distance or get cut short.

## Good to know

- Fetching a route needs Wi-Fi. If it says it can't connect safely, check the treadmill's date and time.
- Hills steeper than 12% up or 3% down are eased, because that's past what most treadmills can tilt.

## Install

```sh
adb install -r stride-v1.0.1.apk
adb shell am start -n dev.stride.hud/.MainActivity
```

This installs over any release from v0.9.0 and keeps your settings. New here? Start with the [install guide](https://github.com/keranm/strideApp/blob/main/docs/INSTALL.md).
