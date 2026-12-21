# Stride Companion

The iPhone app for STRIDE. It pairs with the treadmill over Wi‑Fi, takes each
walk when it finishes and saves it to Apple Health as an indoor walk or run.
It also sends your weight and age to the treadmill, and turns outdoor walks
from Health into incline routes.

The wire format is in [CONTRACT.md](CONTRACT.md). The console side isn't built yet.

## Build

    ./build.sh          # route check, xcodegen, build, unit tests on the iPhone 17 simulator
    ./build.sh open     # the same, then open Xcode

`build.sh` writes `Signing.local.xcconfig` (gitignored) with your team from the
login keychain. You need Xcode and `brew install xcodegen`.

## Without a treadmill

- **Demo treadmill**: on the first screen, "Try the demo". It runs inside the
  app with four made-up walks. On a real phone those walks never go into Health.
- **Mock console**: `python3 tools/mock_console.py` serves the contract on the
  Mac and advertises it with Bonjour, so the simulator finds it as a real
  treadmill. The UI test `PairingUITests` pairs with it and syncs its walks into
  the simulator's Health.

Debug launch arguments: `-resetState`, `-demoPaired`, `-tab walks|form|routes|treadmill`.
