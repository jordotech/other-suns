#!/bin/sh
# Frame times of the galaxy while it turns, in a Release build on a simulator.
# Usage: [SCALE=compressed] ios/tools/bench.sh <simulator-udid> [runs] [camera distances...]
# Each run launches the app with -bench 8, which turns the galaxy at 0.5 rad/s and prints
# frame intervals and Canvas draw times after a one-second warm-up.
set -eu
udid=$1 runs=${2:-3}
shift $(( $# < 2 ? $# : 2 ))
dists=${*:-70 250}
ios=$(cd "$(dirname "$0")/.." && pwd)
xcodebuild -project "$ios/OtherSuns.xcodeproj" -scheme OtherSuns -configuration Release \
  -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$ios/build" build -quiet
xcrun simctl install "$udid" "$ios/build/Build/Products/Release-iphonesimulator/Other Suns.app"
out=$(mktemp)
for run in $(seq "$runs"); do
  for dist in $dists; do # alternate the distances so drift and warm-up favour neither
    xcrun simctl launch --console-pty --terminate-running-process "$udid" com.jordotech.othersuns -bench 8 -dist "$dist" -scale "${SCALE:-real}" > "$out" 2>&1 &
    sleep 12
    xcrun simctl terminate "$udid" com.jordotech.othersuns
    wait
    echo "run $run, ${SCALE:-real} scale, camera distance $dist"
    grep BENCH "$out" || echo "BENCH no result"
  done
done
