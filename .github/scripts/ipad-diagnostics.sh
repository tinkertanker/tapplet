#!/usr/bin/env bash
set -euo pipefail

evidence="$RUNNER_TEMP/tapplet-test-evidence"
mkdir -p "$evidence"

# Diagnostics are best-effort; the preceding xcodebuild failure still fails CI.
# Retain each command's stderr even if another source is unavailable.
capture() {
  local file=$1
  shift
  if "$@" > "$evidence/$file" 2>&1; then
    return 0
  else
    echo "::warning::Could not collect $file (exit $?). See retained evidence."
  fi
}

capture failure-time.txt date -u
capture devices-after.json xcrun simctl list devices -j
capture memory-after.txt vm_stat
state=$(python3 - "$evidence/devices-after.json" "$TAPPLET_TEST_DEVICE" <<'PY'
import json
import sys

with open(sys.argv[1]) as source:
    devices = json.load(source)["devices"]
print(next((d["state"] for group in devices.values() for d in group if d["udid"] == sys.argv[2]), "Unknown"))
PY
) || state=Unknown

if [ "$state" = Booted ]; then
  capture simulator-launch.log xcrun simctl spawn "$TAPPLET_TEST_DEVICE" log show --last 1h --style compact --predicate 'process == "runningboardd" OR process == "SpringBoard" OR process == "backboardd" OR subsystem BEGINSWITH "com.apple.FrontBoard"'
else
  printf 'Simulator state: %s; cannot spawn log show. See host-simulator.log and xcresult.\n' "$state" > "$evidence/simulator-launch.log"
fi

# Host logs remain available after XCTest shuts down its simulator. Do not boot
# it just to collect evidence: that changes the state we are investigating.
capture host-simulator.log log show --last 1h --style compact --predicate 'process CONTAINS "Simulator" OR subsystem BEGINSWITH "com.apple.CoreSimulator"'
