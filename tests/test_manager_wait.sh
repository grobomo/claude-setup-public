#!/usr/bin/env bash
# shellcheck disable=SC2015
. "$(dirname "$0")/lib/hermetic-header.sh"
# Manager-wait meter (#4067, RCA 0037): modules/pain/detect-manager-wait
# with fake events and idle files. Run: bash tests/test_manager_wait.sh
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
D="$R/modules/pain/detect-manager-wait"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
NOW=100000
export MANAGER_WAIT_NOW=$NOW PHASE5_EVENTS="$T/ev" PAIN_IDLE_FILE="$T/idle"
unset MANAGER_WAIT_MIN MANAGER_WAIT_LONG_MIN PAIN_RAISE
ev() { printf '{"at":%d,"data":{"item":"%s"},"type":"%s"}\n' "$1" "$2" "$3"; }
echo '{"idle":[{"slot":"w1","idleSince":"2026-01-01T00:00:00Z"}]}' > "$T/idle"
run() { out=$("$D" "$@"); rc=$?; }

ev $((NOW-31*60)) pr1 manager_wait > "$T/ev"
run
n=$(printf '%s\n' "$out" | grep -c '"subject": "manager-wait"')
[ "$rc" = 2 ] && [ "$n" = 1 ] && [ "$(printf '%s\n' "$out" | wc -l)" = 1 ] \
  && ok "31 min wait + idle: one signal" || no "31 min: rc=$rc $out"

ev $((NOW-60)) pr1 manager_done >> "$T/ev"
run
[ "$rc" = 0 ] && [ -z "$out" ] && ok "manager_done closes it" || no "done: rc=$rc $out"

ev $((NOW-29*60)) pr2 manager_wait > "$T/ev"
run
[ "$rc" = 0 ] && ok "29 min: no signal" || no "29 min: rc=$rc $out"

ev $((NOW-31*60)) pr1 manager_wait > "$T/ev"
echo '{"idle":[]}' > "$T/idle"
run
[ "$rc" = 0 ] && ok "no idle worker: no signal" || no "no idle: rc=$rc $out"

ev $((NOW-121*60)) f7 manager_wait > "$T/ev"
run
[ "$rc" = 2 ] && printf '%s\n' "$out" | grep -q '"subject": "manager-wait:f7"' \
  && [ "$(printf '%s\n' "$out" | wc -l)" = 1 ] \
  && ok "2 h wait: its own signal" || no "2 h: rc=$rc $out"

run --oldest
[ "$out" = "f7 121" ] && ok "--oldest" || no "--oldest: $out"

echo 'not json' > "$T/ev"
run
[ "$rc" = 1 ] && ok "bad input exit 1" || no "bad: rc=$rc"

# raise path: a fake pain-raise records its args
printf '#!/bin/sh\necho "$@" >> %s/raised\n' "$T" > "$T/pr"; chmod +x "$T/pr"
ev $((NOW-121*60)) f7 manager_wait > "$T/ev"
PAIN_RAISE=1 PAIN_CMD="$T/pr" "$D" >/dev/null
grep -q -- "--kind idle_with_work --source rca.0037" "$T/raised" \
  && ok "PAIN_RAISE=1 raises" || no "raise: $(cat "$T/raised" 2>&1)"

# facts line
grep -q 'Oldest manager wait' "$R/modules/claude/continuous-work/show-session-facts.sh" \
  && ok "facts line present" || no "facts line"
exit $fail
