#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

KIT_TESTS=apps/svotao-ios/SvotaoKit/Tests
APP_TESTS=apps/svotao-ios/SvotaoTests
UI_TESTS=apps/svotao-ios/SvotaoUITests
OPT_IN_UI='^(ScreenshotTour|ReviewTools)UITests\.swift$'
KIT_LIVE='LiveTests\.swift$'
APP_PERF='PerformanceTests\.swift$'

swift_files() {
  find "$1" -name '*.swift' -not -path '*/Fixtures/*' | sort
}

jest_files() {
  find "$1" -name '*.spec.ts' -not -path '*/node_modules/*' | sort
}

keep_matching() {
  local pattern=$1 file
  while IFS= read -r file; do
    if [[ "$(basename "$file")" =~ $pattern ]]; then
      printf '%s\n' "$file"
    fi
  done
}

keep_other() {
  local pattern=$1 file
  while IFS= read -r file; do
    if [[ ! "$(basename "$file")" =~ $pattern ]]; then
      printf '%s\n' "$file"
    fi
  done
}

count_tests() {
  local kind=$1
  shift
  if [ "$#" -eq 0 ]; then
    echo 0
    return
  fi
  case "$kind" in
    swift-testing) grep -hE '@Test([( ]|$)' "$@" | wc -l ;;
    xctest) grep -hE '^[[:space:]]*func test[A-Za-z0-9_]*[[:space:]]*\(' "$@" | wc -l ;;
    jest) grep -hE '^[[:space:]]*(it|test)[[:space:]]*\(' "$@" | wc -l ;;
  esac | tr -d ' '
}

count_lines() {
  if [ "$#" -eq 0 ]; then
    echo 0
    return
  fi
  cat "$@" | wc -l | tr -d ' '
}

launching_helpers() {
  awk '
    function track(line, opened, closed) {
      opened = gsub(/[{]/, "{", line)
      closed = gsub(/[}]/, "}", line)
      return opened - closed
    }
    /^[[:space:]]*(private |fileprivate |static )*func [A-Za-z_][A-Za-z0-9_]*\(/ && depth == 1 {
      match($0, /func [A-Za-z_][A-Za-z0-9_]*\(/)
      name = substr($0, RSTART + 5, RLENGTH - 6)
      inFunc = 1
      funcDepth = depth
      has = 0
    }
    inFunc && /\.launch\(\)/ { has = 1 }
    {
      depth += track($0)
      if (inFunc && depth <= funcDepth) {
        inFunc = 0
        if (has && name !~ /^test/) print name
      }
    }
  ' "$@" | sort -u
}

count_launches() {
  if [ "$#" -eq 0 ]; then
    echo 0
    return
  fi
  local helpers
  helpers=$(launching_helpers "$@" | tr '\n' ' ')
  awk -v helpers="$helpers" '
    function track(line, opened, closed) {
      opened = gsub(/[{]/, "{", line)
      closed = gsub(/[}]/, "}", line)
      return opened - closed
    }
    BEGIN {
      helperCount = split(helpers, helperList, " ")
    }
    /^[[:space:]]*(private |fileprivate |static )*func [A-Za-z_][A-Za-z0-9_]*\(/ && depth == 1 {
      match($0, /func [A-Za-z_][A-Za-z0-9_]*\(/)
      name = substr($0, RSTART + 5, RLENGTH - 6)
      inFunc = 1
      funcDepth = depth
    }
    inFunc && name ~ /^test/ {
      sample = $0
      total += gsub(/\.launch\(\)/, "", sample)
      for (h = 1; h <= helperCount; h++) {
        sample = $0
        total += gsub("(^|[^.A-Za-z0-9_])" helperList[h] "\\(", "", sample)
      }
    }
    {
      depth += track($0)
      if (inFunc && depth <= funcDepth) inFunc = 0
    }
    END {
      print total + 0
    }
  ' "$@"
}

row() {
  local target=$1 tier=$2 kind=$3 counts_launches=$4
  shift 4
  local launches=0
  if [ "$counts_launches" = yes ]; then
    launches=$(count_launches ${1+"$@"})
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$target" "$tier" "$(count_tests "$kind" ${1+"$@"})" "$#" "$(count_lines ${1+"$@"})" "$launches"
}

kit_all=$(swift_files "$KIT_TESTS")
app_all=$(swift_files "$APP_TESTS")
ui_all=$(swift_files "$UI_TESTS")

body=$(
  row SvotaoKit fast swift-testing no $(echo "$kit_all" | keep_other "$KIT_LIVE")
  row SvotaoKit-live opt-in swift-testing no $(echo "$kit_all" | keep_matching "$KIT_LIVE")
  row SvotaoTests full swift-testing no $(echo "$app_all" | keep_other "$APP_PERF")
  row SvotaoTests-perf opt-in swift-testing no $(echo "$app_all" | keep_matching "$APP_PERF")
  row SvotaoUITests full xctest yes $(echo "$ui_all" | keep_other "$OPT_IN_UI")
  row SvotaoUITests-opt-in opt-in xctest no $(echo "$ui_all" | keep_matching "$OPT_IN_UI")
  row web-client fast jest no $(jest_files apps/svotao-p2p-share-client)
  row web-api fast jest no $(jest_files apps/svotao-share-api)
)

printf 'target\ttier\ttests\tfiles\tlines\tlaunches\n'
printf '%s\n' "$body"
printf '%s\n' "$body" | awk -F'\t' '{ t += $3; f += $4; l += $5; n += $6 } END { printf "TOTAL\t-\t%d\t%d\t%d\t%d\n", t, f, l, n }'
