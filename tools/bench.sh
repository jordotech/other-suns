#!/bin/sh
# Frame times of the galaxy while it turns, in a Release build on a simulator.
# Usage: [SCALE=compressed] tools/bench.sh <simulator-udid> [runs] [cases...]
# A case is a camera distance, for the locked view of the Sun at that distance, "roam", for free
# roam from where it starts, or "lever:P", for free roam with the speed lever at P (-1 full
# backwards, 0 the center zero, 1 full forwards at 40 light years a second), so the eye travels
# the way it faces, or backs up, as it looks, or "planet:NAME", for one of the Sun's planets close up, which
# only its own spin moves. The default lever:1 case is full forwards. Each run launches the app with -bench 8,
# which turns the locked view round the Sun at 0.5 rad/s, or turns free roam half a radian side to
# side with 125 drags a second, and prints frame intervals and Canvas draw times after a one-second
# warm-up. The heart shows only close to the Sun, as at 1.5e-5 where a flight there ends, so that
# case also prints its draw times. A lever case also prints how fast the eye went against the lever.
set -eu
udid=$1 runs=${2:-3}
shift $(( $# < 2 ? $# : 2 ))
cases=${*:-70 250 1.5e-5 roam lever:1}
root=$(cd "$(dirname "$0")/.." && pwd)
xcodebuild -project "$root/OtherSuns.xcodeproj" -scheme OtherSuns -configuration Release \
  -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$root/build" build -quiet
xcrun simctl install "$udid" "$root/build/Build/Products/Release-iphonesimulator/Other Suns.app"
out=$(mktemp)
for run in $(seq "$runs"); do
  for case in $cases; do # alternate the cases so drift and warm-up favour neither
    case $case in
      roam) set -- -dist 70; label="free roam" ;;
      lever:*) set -- -dist 70 -lever "${case#lever:}"; label="free roam, lever at ${case#lever:}" ;;
      planet:*) set -- -star Sun -planet "${case#planet:}" -close; label="${case#planet:} close up" ;;
      *) set -- -focus Sun -dist "$case" -scale "${SCALE:-real}"; label="${SCALE:-real} scale, locked on the Sun at $case" ;;
    esac
    xcrun simctl launch --console-pty --terminate-running-process "$udid" com.jordotech.othersuns -bench 8 "$@" > "$out" 2>&1 &
    sleep 12
    xcrun simctl terminate "$udid" com.jordotech.othersuns
    wait
    echo "run $run, $label"
    grep BENCH "$out" || echo "BENCH no result"
  done
done
