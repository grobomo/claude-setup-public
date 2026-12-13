#!/bin/bash
# Tests tools/report-worker-signals (#107).
# shellcheck disable=SC2015,SC2129  # ok/no never fail
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
T=${TOOL:-$here/tools/report-worker-signals}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
has() { [[ $2 == *"$3"* ]] && ok "$1" ||
  no "$1: [$2] lacks [$3]"; }
export EXAM=$tmp
out=$("$T"); has S1 "$out" "no exam results"
mkdir -p "$tmp/results"
now=$(date +%Y%m%d-%H%M%S)
old=$(date -d '-30 days' +%Y%m%d-%H%M%S)
R=$tmp/results/results.tsv
printf '%s\ta\tclaude2\tpass=yes\t600s\tx\n' \
  "$now" >> "$R"
printf '%s\tb\tclaude2\tpass=no\t120s\tx\n' \
  "$now" >> "$R"
printf '%s\tc\tclaude2\tpass=no\t60s\tx\n' \
  "$old" >> "$R"
printf '%s\td\tfake-good\tpass=yes\t1s\tx\n' \
  "$now" >> "$R"
out=$("$T")
has S2 "$out" "claude2, last 7 days: exam 1/2"
has S3 "$out" "6 min avg"
[[ $out != *fake* ]] && ok S4 || no "S4: fake row shown"
has S5 "$("$T" 40)" "exam 1/3"
"$T" x >/dev/null 2>&1; [ $? = 2 ] && ok S6 ||
  no "S6: bad DAYS not refused"
echo "passed $pass, failed $fail"; [ $fail = 0 ]
