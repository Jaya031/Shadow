#!/bin/zsh
# Builds once, then runs the tests on hidden copies of the simulator, so that taps on a visible one cannot change a result.
# Usage: tools/run-tests.sh <result name> [xcodebuild options, for example -only-testing:ShadowUITests]
cd "${0:h}/.." || exit 1
name=$1; shift
device=${SHADOW_DEVICE:-F2E35E63-F7E2-4CA8-AFA5-1B2F094A911F}
common=(-project Shadow.xcodeproj -scheme Shadow -destination "platform=iOS Simulator,id=$device" -derivedDataPath build -enableCodeCoverage YES)
mkdir -p build/results; rm -rf "build/results/$name.xcresult"
xcodebuild $common build-for-testing CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= > "build/results/$name.build.log" 2>&1 \
  || { grep -E "error:" "build/results/$name.build.log"; exit 1; }
xcodebuild $common -parallel-testing-enabled YES -parallel-testing-worker-count ${SHADOW_WORKERS:-3} \
  -resultBundlePath "build/results/$name.xcresult" "$@" test-without-building > "build/results/$name.log" 2>&1
xcrun xcresulttool get test-results summary --path "build/results/$name.xcresult" | python3 -c '
import json, sys
d = json.load(sys.stdin)
print({k: d[k] for k in ("totalTestCount", "passedTests", "failedTests", "skippedTests")}, round(d["finishTime"] - d["startTime"]), "s")
for f in d["testFailures"]: print("FAILED", f["testName"], "|", f["failureText"][:500])
sys.exit(d["failedTests"] > 0)'
