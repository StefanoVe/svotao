#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "$0")/.."

KIT_PACKAGE=apps/svotao-ios/SvotaoKit
FAULTS_DIR=scripts/faults
TABLE="$FAULTS_DIR/faults.tsv"
LOG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/fault-check.XXXXXX")
APPLIED_PATCH=""

revert_applied() {
  if [ -n "$APPLIED_PATCH" ]; then
    git apply -R "$APPLIED_PATCH" && APPLIED_PATCH=""
  fi
}

trap 'revert_applied' EXIT
trap 'revert_applied; exit 130' INT TERM

patch_files() {
  sed -n 's#^+++ b/##p' "$1"
}

patch_for() {
  local matches=("$FAULTS_DIR/$1"-*.patch)
  if [ "${#matches[@]}" -ne 1 ] || [ ! -f "${matches[0]}" ]; then
    echo "REFUSED: no single patch $FAULTS_DIR/$1-*.patch" >&2
    return 1
  fi
  printf '%s\n' "${matches[0]}"
}

selected_ids() {
  if [ "$#" -gt 0 ]; then
    printf '%s\n' "$@"
  else
    awk -F'\t' 'NR > 1 { print $1 }' "$TABLE"
  fi
}

filter_for() {
  awk -F'\t' -v id="$1" '$1 == id { print $4 }' "$TABLE"
}

area_for() {
  awk -F'\t' -v id="$1" '$1 == id { print $2 }' "$TABLE"
}

refuse_if_dirty() {
  local patch=$1 file
  for file in $(patch_files "$patch"); do
    if ! git diff --quiet HEAD -- "$file"; then
      echo "REFUSED: $file has uncommitted changes; the fault check needs a clean tree" >&2
      return 1
    fi
  done
}

preflight() {
  local id patch
  for id in "$@"; do
    patch=$(patch_for "$id") || return 3
    refuse_if_dirty "$patch" || return 3
    if ! git apply --check "$patch" 2>/dev/null; then
      echo "$id $(area_for "$id") STALE"
      echo "STALE: $patch no longer applies" >&2
      return 3
    fi
  done
}

run_filtered_tests() {
  local filter=$1 log=$2
  env -u OFF_LIVE_TESTS -u YAZIO_LIVE_TESTS -u BRIDGE_LIVE_TESTS \
    swift test --package-path "$KIT_PACKAGE" --filter "$filter" >"$log" 2>&1
}

ran_tests() {
  grep -qE 'Test run with [1-9][0-9]* tests?|Executed [1-9][0-9]* tests?' "$1" && ! grep -qE 'with 0 tests' "$1"
}

check_fault() {
  local id=$1 patch filter log status
  patch=$(patch_for "$id")
  filter=$(filter_for "$id")
  log="$LOG_DIR/$id.log"

  git apply "$patch" || return 3
  APPLIED_PATCH=$patch
  run_filtered_tests "$filter" "$log"
  local test_status=$?
  revert_applied

  if ! ran_tests "$log"; then
    echo "$id $(area_for "$id") STALE"
    echo "STALE: $id did not compile or matched no tests, see $log" >&2
    return 3
  fi
  if [ "$test_status" -ne 0 ]; then
    echo "$id $(area_for "$id") CAUGHT"
    return 0
  fi
  echo "$id $(area_for "$id") MISSED"
  return 1
}

main() {
  local ids=() id caught=0 total=0 result
  while IFS= read -r id; do
    ids+=("$id")
  done < <(selected_ids "$@")

  preflight "${ids[@]}" || exit 3

  for id in "${ids[@]}"; do
    total=$((total + 1))
    check_fault "$id"
    local status=$?
    if [ "$status" -eq 3 ]; then
      exit 3
    fi
    if [ "$status" -eq 0 ]; then
      caught=$((caught + 1))
    fi
  done

  if ! git diff --quiet HEAD -- "$KIT_PACKAGE/Sources"; then
    echo "REFUSED: $KIT_PACKAGE/Sources is not clean after the run" >&2
    exit 3
  fi

  if [ "$caught" -eq "$total" ]; then
    echo "FAULT CHECK PASS $caught/$total"
    exit 0
  fi
  echo "FAULT CHECK FAIL $caught/$total"
  exit 1
}

main "$@"
