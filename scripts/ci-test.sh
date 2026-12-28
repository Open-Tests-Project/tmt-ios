#!/usr/bin/env bash
# Build the app and run its tests on an iOS simulator.
#
# Usage:
#   scripts/ci-test.sh unit      # unit tests only (tmtTests)
#   scripts/ci-test.sh smoke     # unit tests + Gherkin scenarios tagged @smoke
#   scripts/ci-test.sh full      # unit tests + every Gherkin scenario
#   scripts/ci-test.sh tags x,y  # unit tests + Gherkin scenarios tagged @x or @y (names without @)
#
# The two Swift packages have their own tests: scripts/test.sh.
#
# Environment:
#   SIMULATOR_ID   simulator UDID to use (default: newest available iPhone)
#   IOS_VERSION    take a simulator with this version of iOS, such as 18 or 18.2
#   DEVICE         take the simulator with this name, such as "iPhone Air"
#   RESULTS_DIR    where to write tmt.xcresult (default: build/test-results)
#   PICTURES_DIR   with "tags screens": a folder for each picture and for what
#                  its screen offers to VoiceOver (default: only in the result)
set -euo pipefail

cd "$(dirname "$0")/.."

# The files taken from the shared repository are the ones shared.json records.
python3 scripts/shared_files.py check

mode="${1:-smoke}"
tags=""
only=(-only-testing:tmtTests -only-testing:tmtUITests)
case "$mode" in
  unit)  only=(-only-testing:tmtTests) ;;
  smoke) tags="smoke" ;;
  full)  tags="" ;;
  tags)  tags="${2:?tag names required, e.g. smoke or session}"; tags="${tags//@/}" ;;
  *) echo "unknown mode: $mode" >&2; exit 2 ;;
esac

# Pick an iPhone simulator with the newest iOS runtime unless one is given:
# the highest-numbered ordinary iPhone. Other kinds (the folding iPhone Duo,
# the iPhone Air) are chosen only when there is no numbered one, so that the
# choice does not change with the alphabet; run them with SIMULATOR_ID.
if [[ -z "${SIMULATOR_ID:-}" ]]; then
  SIMULATOR_ID="$(xcrun simctl list devices available -j | python3 -c '
import json, os, re, sys
wanted, name = os.environ.get("IOS_VERSION", ""), os.environ.get("DEVICE", "")
devices = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devices.items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    if wanted and [str(v) for v in version][:len(wanted.split("."))] != wanted.split("."):
        continue
    for d in items:
        if d.get("isAvailable") and (d["name"] == name if name else d["name"].startswith("iPhone")):
            number = re.match(r"iPhone (\d+)", d["name"])
            key = (version, int(number.group(1)) if number else 0, d["name"])
            if best is None or key > best[0]:
                best = (key, d["udid"])
print(best[1] if best else "")
')"
fi
if [[ -z "$SIMULATOR_ID" ]]; then
  echo "no available simulator found${DEVICE:+ named $DEVICE}${IOS_VERSION:+ with iOS $IOS_VERSION}" >&2
  exit 1
fi
echo "Simulator: $(xcrun simctl list devices | grep "$SIMULATOR_ID" | sed 's/^ *//')"

RESULTS_DIR="${RESULTS_DIR:-build/test-results}"
rm -rf "$RESULTS_DIR/tmt.xcresult"
mkdir -p "$RESULTS_DIR"

# xcodebuild passes TEST_RUNNER_-prefixed variables to the test runner, where
# CucumberSwift reads CUCUMBER_TAGS: comma-separated patterns matched against
# each scenario's tags. Leave it unset to run every scenario.
unset TEST_RUNNER_CUCUMBER_TAGS
if [[ -n "$tags" ]]; then
  export TEST_RUNNER_CUCUMBER_TAGS="$tags"
fi
unset TEST_RUNNER_TMT_PICTURES_DIR
if [[ -n "${PICTURES_DIR:-}" ]]; then
  mkdir -p "$PICTURES_DIR"
  export TEST_RUNNER_TMT_PICTURES_DIR="$(cd "$PICTURES_DIR" && pwd)"
fi
echo "Mode: $mode${tags:+ (tags: $tags)}"

status=0
xcodebuild test \
  -project tmt.xcodeproj \
  -scheme tmt \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -resultBundlePath "$RESULTS_DIR/tmt.xcresult" \
  -parallel-testing-enabled NO \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO \
  "${only[@]}" || status=$?

# What was run and what failed, in plain text.
if [[ -d "$RESULTS_DIR/tmt.xcresult" ]]; then
  python3 scripts/test_report.py "$RESULTS_DIR/tmt.xcresult" "$mode${tags:+ ($tags)}" || status=1
fi
exit "$status"
