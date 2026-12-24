#!/bin/zsh
# Builds once, then runs the tests on a temporary simulator without a window. It is deleted at the end, so the simulator you use keeps its clips and settings.
# It is the same model as your simulator called "Shadow iPhone ...", or as the first iPhone in the list if there is none.
# The tests run one after another, so that the Mac stays free for other work. Use SHADOW_WORKERS=3 before the command for a faster run.
# Usage: tools/run-tests.sh <result name> [xcodebuild options, for example -only-testing:ShadowUITests]
cd "${0:h}/.." || exit 1
name=$1; shift
xcrun simctl delete "Shadow tests" 2>/dev/null   # left over if the last run was stopped
device=$(xcrun simctl list devices available -j | python3 -c '
import json, subprocess, sys
phones = [(system, d) for system, group in json.load(sys.stdin)["devices"].items() for d in group if "iPhone" in d["name"]]
system, phone = next((p for p in phones if "Shadow iPhone" in p[1]["name"]), phones[0])
print(subprocess.run(["xcrun", "simctl", "create", "Shadow tests", phone["deviceTypeIdentifier"], system], capture_output=True, text=True).stdout.strip())')
trap 'xcrun simctl shutdown $device 2>/dev/null; xcrun simctl delete $device' EXIT
trap 'exit 130' INT TERM
xcrun simctl boot $device
renice -n 19 -p $(pgrep -f "launchd_sim .*$device") > /dev/null   # everything that starts in it gets the lowest priority too
xcrun simctl bootstatus $device > /dev/null
xcrun simctl spawn $device launchctl bootout user/foreground/com.apple.mediaanalysisd 2>/dev/null   # a new simulator studies its sample photos and keeps the processor busy
common=(-project Shadow.xcodeproj -scheme Shadow -destination "platform=iOS Simulator,id=$device" -derivedDataPath build -enableCodeCoverage YES)
mkdir -p build/results; rm -rf "build/results/$name.xcresult"
nice -n 19 xcodebuild $common -jobs 3 build-for-testing CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= > "build/results/$name.build.log" 2>&1 \
  || { grep -E "error:" "build/results/$name.build.log"; exit 1; }
nice -n 19 xcodebuild $common -parallel-testing-enabled YES -parallel-testing-worker-count ${SHADOW_WORKERS:-1} \
  -resultBundlePath "build/results/$name.xcresult" "$@" test-without-building > "build/results/$name.log" 2>&1
xcrun xcresulttool get test-results summary --path "build/results/$name.xcresult" | python3 -c '
import json, sys
d = json.load(sys.stdin)
print({k: d[k] for k in ("totalTestCount", "passedTests", "failedTests", "skippedTests")}, round(d["finishTime"] - d["startTime"]), "s")
for f in d["testFailures"]: print("FAILED", f["testName"], "|", f["failureText"][:500])
sys.exit(d["failedTests"] > 0)'
