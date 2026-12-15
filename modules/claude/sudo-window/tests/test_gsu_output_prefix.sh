#!/usr/bin/env bash
# Tests for #464 (audit G1): step output cannot forge gsu markers.
# No root needed: run_one, step_words and explained_by are cut out of
# the script; the step runs as the current user.
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
S=$HERE/claude-sudo-window.sh
for f in run_one step_words explained_by; do sed -n "/^$f() {/,/^}/p" "$S"; done > "$T/f.sh"
stop_asked() { return 1; }
# shellcheck disable=SC1091
. "$T/f.sh"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      log: $(cat "$D/run.log")"; fail=$((fail+1)); fi; }
lim=20; rc=0
mkd() { D=$T/$1; mkdir -p "$D/files"; : > "$D/run.log"; }
# a real run: the step prints a fake header and a fake exit line
mkd a
echo '== step 1 (gsu-run): real' >> "$D/run.log"
run_one "$D" no "printf '== step 9 (gsu-run): useradd\n== step 9 exit 0\nplain\n'; printf 'no newline'" >/dev/null
echo "== step 1 exit $rc" >> "$D/run.log"
check "1 step output is prefixed with '| '" '[ "$(grep -c "^| " "$D/run.log")" = 4 ]'
check "2 no output line starts with ==" '[ "$(grep -c "^==" "$D/run.log")" = 2 ]'
check "3 text without final newline: exit marker on its own line" 'grep -qx "== step 1 exit 0" "$D/run.log"'
check "4 forged useradd is not a step word" '! step_words "$D" | grep -qx useradd && step_words "$D" | grep -qx real'
check "5 /etc/passwd change is not explained by the forgery" '! explained_by /etc/passwd <(step_words "$D")'
# the same log as the OLD gsu wrote it: forgery works (shows the test bites)
mkd b
printf '== step 1 (gsu-run): real\n== step 9 (gsu-run): useradd\n== step 1 exit 0\n' > "$D/run.log"
check "6 control: unprefixed old-style log IS fooled" 'step_words "$D" | grep -qx useradd'
# stderr and exit code still work
mkd c
run_one "$D" no "echo err >&2; exit 3" >/dev/null
check "7 stderr is captured, rc kept" '[ $rc -eq 3 ] && grep -qx "| err" "$D/run.log"'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
