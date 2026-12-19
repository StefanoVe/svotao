#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

KIT_PACKAGE=apps/svotao-ios/SvotaoKit

if ! LLVM_COV=$(xcrun --find llvm-cov 2>/dev/null); then
  echo "KIT COVERAGE NOT RUN: llvm-cov not found (install Xcode command line tools)" >&2
  exit 2
fi

swift test --package-path "$KIT_PACKAGE" --enable-code-coverage >&2

BIN_DIR=$(swift build --package-path "$KIT_PACKAGE" --show-bin-path)
PROFDATA="$BIN_DIR/codecov/default.profdata"
OBJECTS=()
while IFS= read -r binary; do
  OBJECTS+=("$binary")
done < <(find "$BIN_DIR" -path '*.xctest/Contents/MacOS/*' -type f | sort)

OBJECT_ARGS=()
for binary in "${OBJECTS[@]:1}"; do
  OBJECT_ARGS+=(-object "$binary")
done

REPORT=$("$LLVM_COV" report "${OBJECTS[0]}" "${OBJECT_ARGS[@]}" -instr-profile="$PROFDATA" \
  -ignore-filename-regex='(Tests|\.build|checkouts)/' -show-branch-summary)
echo "$REPORT" >&2

TOTAL=$(echo "$REPORT" | awk '/^TOTAL/')
LINE_PCT=$(echo "$TOTAL" | awk '{ print $10 }')
REGION_PCT=$(echo "$TOTAL" | awk '{ print $4 }')
BRANCH_TOTAL=$(echo "$TOTAL" | awk '{ print $11 }')
BRANCH_PCT=$(echo "$TOTAL" | awk '{ print $13 }')

if [ "$BRANCH_TOTAL" = "0" ]; then
  BRANCH_PCT=n/a
fi

echo "KIT COVERAGE line=${LINE_PCT} region=${REGION_PCT} branch=${BRANCH_PCT}"
