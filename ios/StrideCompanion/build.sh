#!/usr/bin/env bash
# Check the route conversion, generate the project, build and test it.
#   ./build.sh          check + generate + build + test on the simulator
#   ./build.sh open     ... then open Xcode
set -euo pipefail
cd "$(dirname "$0")"

# Signing team, from the login keychain into a gitignored xcconfig. The
# generated project can't carry it and project.yml mustn't (one machine's id).
LOCAL="Signing.local.xcconfig"
if [ ! -f "$LOCAL" ]; then
  IDS="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  # A Developer ID certificate's bracketed id is the team; an Apple Development
  # one's is the person, so it is only the fallback.
  TEAM="$(printf '%s' "$IDS" | grep 'Developer ID Application' | sed -n 's/.*(\([A-Z0-9]\{10\}\)).*/\1/p' | head -1)"
  [ -n "$TEAM" ] || TEAM="$(printf '%s' "$IDS" | grep 'Apple Development' | sed -n 's/.*(\([A-Z0-9]\{10\}\)).*/\1/p' | head -1)"
  if [ -n "$TEAM" ]; then
    printf '// Written by build.sh from the login keychain. Not in git.\nDEVELOPMENT_TEAM = %s\n' "$TEAM" > "$LOCAL"
    echo ">>> signing team $TEAM -> $LOCAL"
  else
    echo ">>> no signing identity found; building without a team"
  fi
fi

# The route conversion is pure Foundation, so it's checked here against hills
# with known answers rather than on a phone.
echo ">>> checking the route conversion"
swiftc -O StrideCompanion/Routes/RouteConverter.swift tools/route_check.swift -o "${TMPDIR:-/tmp}/route_check"
if ! "${TMPDIR:-/tmp}/route_check" >/dev/null; then
  "${TMPDIR:-/tmp}/route_check" | grep -E "FAIL|failures" || true
  echo ">>> route conversion FAILED, not building"
  exit 1
fi

echo ">>> generating project"
xcodegen generate >/dev/null

SIM="${SIM:-iPhone 17}"
echo ">>> building and testing on $SIM"
LOG="${TMPDIR:-/tmp}/stride-companion-build.log"
if xcodebuild -project StrideCompanion.xcodeproj -scheme StrideCompanion \
     -destination "platform=iOS Simulator,name=$SIM" -configuration Debug \
     CODE_SIGN_IDENTITY=- test >"$LOG" 2>&1; then
  grep -E "warning:|Test run with|passed after|✔|✘" "$LOG" | grep -v "Metadata" | sort -u | tail -40 || true
  echo ">>> BUILD AND TESTS SUCCEEDED"
else
  grep -E "error:|warning:|✘|failed" "$LOG" | sort -u | head -60 || true
  echo ">>> FAILED (full log: $LOG)"
  exit 1
fi

[ "${1:-}" = "open" ] && open StrideCompanion.xcodeproj
exit 0
