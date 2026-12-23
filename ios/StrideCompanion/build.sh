#!/usr/bin/env bash
# Check the route conversion, generate the project, build and test it.
#   ./build.sh          check + generate + build + test on the simulator
#   ./build.sh open     ... then open Xcode
set -euo pipefail
cd "$(dirname "$0")"

# Signing team and app id, from the login keychain into a gitignored xcconfig.
# The generated project can't carry them and project.yml mustn't: they are one
# person's. Edit the file to use an app id of your own choosing.
LOCAL="Signing.local.xcconfig"
if [ ! -f "$LOCAL" ]; then
  # The team is the certificate's OU. The id in brackets in its name is only the
  # team on a Developer ID certificate; on an Apple Development one it's the person.
  TEAM=""
  for KIND in "Developer ID Application" "Apple Development"; do
    [ -n "$TEAM" ] || TEAM="$(security find-certificate -c "$KIND" -p 2>/dev/null \
      | openssl x509 -noout -subject -nameopt multiline 2>/dev/null \
      | sed -n 's/.*organizationalUnitName *= *\([A-Z0-9]\{10\}\)$/\1/p' | head -1 || true)"
  done
  if [ -n "$TEAM" ]; then
    printf '// Written by build.sh from the login keychain. Not in git.\nDEVELOPMENT_TEAM = %s\nSTRIDE_BUNDLE_ID = com.example.stridecompanion.%s\n' \
      "$TEAM" "$(printf '%s' "$TEAM" | tr 'A-Z' 'a-z')" > "$LOCAL"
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
