#!/bin/sh
# ok/no always return 0, so `A && ok || no` is a safe if/else.
# shellcheck disable=SC2015
# Tests for check-sudo-plan-fresh.sh (#1323). Fake logs, no root.
set -u
G=$(cd "$(dirname "$0")/.." && pwd)
S=$G/check-sudo-plan-fresh.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "  ok    $1"; }
no() { fail=$((fail+1)); echo "  FAIL  $1"; }
ST=$T/st; L=$T/log; mkdir -p "$ST/sudo-plans" "$L"
run() { STATE_DIR=$ST ROOT_LOG=$L ACCOUNT=me sh "$S" >"$T/out" 2>&1; }
# A window as gsu leaves it: plan.md = the joined text it hashed.
win() { mkdir -p "$L/$1"; printf '%s' "$2" > "$L/$1/plan.md"
  [ -z "${3:-}" ] || echo "$3" > "$L/$1/account"; }
A='$ gsu-run echo a
'
STACK="$(printf '\n=== stacked plan: q.md ===\n')
$A"

# The join must match gsu's, or the check goes blind.
# shellcheck disable=SC2016  # literal code text
grep -qF 'printf "\n=== stacked plan: %s ===\n" "${f##*/}"; cat "$f"' "$G/claude-sudo-window.sh" \
  && ok "gsu still joins plans the way the check does" || no "gsu join changed: update the check"

run && ok "nothing staged -> ok" || no "nothing staged"
printf '%s' "$A" > "$ST/sudo-plans/q.md"
run && ok "no windows -> ok" || no "no windows"
win 20261218-100000 "$STACK" me
run; [ $? = 1 ] && ok "same text as a past window -> refused" || no "same text not refused"
grep -q 'window 20261218-100000' "$T/out" && ok "prints the window id" || no "no window id: $(cat "$T/out")"
printf '$ gsu-run echo b\n' > "$ST/sudo-plans/q.md"
run && ok "one changed line -> ok" || no "changed line refused"
printf '%s' "$A" > "$ST/sudo-plans/q.md"
mv "$L/20261218-100000" "$L/w-other"; echo other > "$L/w-other/account"
run && ok "same text, other account -> ok" || no "other account refused"
rm "$L/w-other/account"
run; [ $? = 1 ] && ok "window with no account file -> refused" || no "no-account window not refused"
rm -rf "${L:?}"/*; printf '%s' "$A" > "$ST/sudo-plan.md"; rm "$ST/sudo-plans/q.md"
win w2 "$A" me
run; [ $? = 1 ] && ok "sudo-plan.md alone, same text -> refused" || no "sudo-plan.md not refused"

echo "check-sudo-plan-fresh: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
