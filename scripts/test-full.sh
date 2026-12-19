#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "$0")/.."

IOS_DIR=apps/svotao-ios
DEVICE_NAME="iPhone Air"
RUNTIME_PREFIX="-- iOS 27"
START=$(date +%s)
LOG=$(mktemp "${TMPDIR:-/tmp}/test-full.XXXXXX")

find_device_id() {
  xcrun simctl list devices available 2>/dev/null | awk -v name="$DEVICE_NAME" -v runtime="$RUNTIME_PREFIX" '
    index($0, runtime) == 1 { in_runtime = 1; next }
    /^-- / { in_runtime = 0 }
    in_runtime && index($0, "    " name " (") == 1 {
      if (match($0, /\([0-9A-Fa-f-]+\)/)) {
        print substr($0, RSTART + 1, RLENGTH - 2)
        exit
      }
    }
  '
}

DEVICE_ID=$(find_device_id)
if [ -z "$DEVICE_ID" ]; then
  echo "FULL TIER NOT RUN: no iOS 27 iPhone Air simulator available" >&2
  exit 2
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "FULL TIER NOT RUN: xcodegen not found" >&2
  exit 2
fi

echo "simulator id=$DEVICE_ID"
echo "log: $LOG"

if ! (cd "$IOS_DIR" && xcodegen generate); then
  echo "FULL TIER FAIL"
  exit 1
fi

cd "$IOS_DIR" || exit 2

if xcodebuild test \
  -project Svotao.xcodeproj \
  -scheme Svotao \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  CODE_SIGN_IDENTITY=- \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=NO \
  GENERATE_INFOPLIST_FILE=YES \
  "$@" 2>&1 | tee "$LOG"; then
  status=0
else
  status=1
fi

LAUNCHES=$(grep -c 'Launch com\.' "$LOG" || true)
SECONDS_TOTAL=$(( $(date +%s) - START ))
echo "log: $LOG"

if [ "$status" -eq 0 ]; then
  echo "FULL TIER PASS ${SECONDS_TOTAL}s launches=${LAUNCHES}"
  exit 0
fi
echo "FULL TIER FAIL"
exit 1
