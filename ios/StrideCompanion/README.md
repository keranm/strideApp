# Stride Companion

The iPhone app for STRIDE. It pairs with the treadmill over Wi‑Fi, takes each
walk when it finishes and saves it to Apple Health as an indoor walk or run.
It also sends your weight and age to the treadmill, and turns outdoor walks
from Health into incline routes.

The wire format is in [CONTRACT.md](CONTRACT.md). The console side isn't built yet.

## Build

    ./build.sh          # route check, xcodegen, build, unit tests on the iPhone 17 simulator
    ./build.sh open     # the same, then open Xcode

You need Xcode and `brew install xcodegen`. The simulator needs no Apple account.

To run it on your own iPhone you need your own Apple developer account. Nobody's
is in this repo. `build.sh` finds your signing certificate and writes
`Signing.local.xcconfig` (gitignored) with your team and an app id made from it.
Without a certificate, sign in under Xcode → Settings → Accounts, create one, and
run it again, or write the file yourself:

    DEVELOPMENT_TEAM = YOURTEAMID
    STRIDE_BUNDLE_ID = com.yourname.stridecompanion

## Without a treadmill

- **Demo treadmill**: on the first screen, "Try the demo". It runs inside the
  app with four made-up walks. On a real phone those walks never go into Health.
- **Mock console**: `python3 tools/mock_console.py` serves the contract on the
  Mac and advertises it with Bonjour, so the simulator finds it as a real
  treadmill. The UI test `PairingUITests` pairs with it and syncs its walks into
  the simulator's Health.

Debug launch arguments: `-resetState`, `-demoPaired`, `-tab walks|form|routes|treadmill`.
