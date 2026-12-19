#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "$0")/.."

KIT_PACKAGE=apps/svotao-ios/SvotaoKit
JEST_CLIENT=apps/svotao-p2p-share-client/jest.config.ts
JEST_API=apps/svotao-share-api/jest.config.ts
LOG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/test-fast.XXXXXX")
START=$(date +%s)

for tool in swift npx; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "FAST TIER NOT RUN: $tool not found" >&2
    exit 2
  fi
done

run_part() {
  local name=$1 start
  shift
  start=$(date +%s)
  "$@" >"$LOG_DIR/$name.log" 2>&1
  printf '%s %s\n' "$?" "$(( $(date +%s) - start ))" >"$LOG_DIR/$name.result"
}

report_part() {
  local name=$1 status seconds
  read -r status seconds <"$LOG_DIR/$name.result"
  if [ "$status" -eq 0 ]; then
    echo "PASS $name ${seconds}s"
    return 0
  fi
  echo "FAIL $name ${seconds}s"
  cat "$LOG_DIR/$name.log"
  return 1
}

run_part kit swift test --package-path "$KIT_PACKAGE" &
run_part web-client npx jest --config "$JEST_CLIENT" --runInBand &
run_part web-api npx jest --config "$JEST_API" --runInBand &
wait

failed=0
for name in kit web-client web-api; do
  report_part "$name" || failed=1
done

SECONDS_TOTAL=$(( $(date +%s) - START ))
if [ "$failed" -eq 0 ]; then
  echo "FAST TIER PASS ${SECONDS_TOTAL}s"
  exit 0
fi
echo "FAST TIER FAIL"
exit 1
