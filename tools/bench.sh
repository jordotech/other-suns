#!/bin/sh
# Frame times of the galaxy while it turns, in a Release build on a simulator.
# Usage: [SCALE=compressed] tools/bench.sh <simulator-udid> [runs] [cases...]
# A case is a camera distance, for the locked view of the Sun at that distance, or "roam", for free
# roam from where it starts. Each run launches the app with -bench 8, which turns the locked view
# round the Sun at 0.5 rad/s, or turns free roam half a radian side to side with 125 drags a second,
# and prints frame intervals and Canvas draw times after a one-second warm-up. The heart shows only
# close to the Sun, as at 1.5e-5 where a flight there ends, so that case also prints its draw times.
set -eu
udid=$1 runs=${2:-3}
shift $(( $# < 2 ? $# : 2 ))
cases=${*:-70 250 1.5e-5 roam}
root=$(cd "$(dirname "$0")/.." && pwd)
xcodebuild -project "$root/OtherSuns.xcodeproj" -scheme OtherSuns -configuration Release \
  -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$root/build" build -quiet
xcrun simctl install "$udid" "$root/build/Build/Products/Release-iphonesimulator/Other Suns.app"
out=$(mktemp)
for run in $(seq "$runs"); do
  for case in $cases; do # alternate the cases so drift and warm-up favour neither
    if [ "$case" = roam ]; then set -- -dist 70; label="free roam"
    else set -- -focus Sun -dist "$case" -scale "${SCALE:-real}"; label="${SCALE:-real} scale, locked on the Sun at $case"; fi
    xcrun simctl launch --console-pty --terminate-running-process "$udid" com.jordotech.othersuns -bench 8 "$@" > "$out" 2>&1 &
    sleep 12
    xcrun simctl terminate "$udid" com.jordotech.othersuns
    wait
    echo "run $run, $label"
    grep BENCH "$out" || echo "BENCH no result"
  done
done
