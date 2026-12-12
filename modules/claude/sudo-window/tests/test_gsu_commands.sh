#!/usr/bin/env bash
# Tests for shell/claude-sudo-window-commands.sh with sudo and less
# stubbed (records what would run). No root needed.
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
SC=$HERE/shell/user-shortcuts.sh; export SC
run() { bash -c 'sudo() { echo "sudo $*"; }; less() { echo "less $*"; }; CSW_BIN=B; CSW_SHORTCUTS=$SC; . "$1"; shift; "$@"' _ "$HERE/shell/claude-sudo-window-commands.sh" "$@" 2>&1; }
out=$(run gsu);            check "1 gsu: 5-minute grant" '[ "$out" = "sudo B grant 5" ]'
out=$(run gsu 10);         check "2 gsu 10: 10-minute grant" '[ "$out" = "sudo B grant 10" ]'
out=$(run gsu expire);     check "3 gsu expire: closes now" '[ "$out" = "sudo B expire manual" ]'
out=$(run gsu close);      check "4 gsu close: same" '[ "$out" = "sudo B expire manual" ]'
out=$(run gsu status);     check "5 gsu status" '[ "$out" = "sudo B status" ]'
out=$(run gsu plan);       check "6 gsu plan: shows the plan" '[[ "$out" == "less "*sudo-plan.md ]]'
out=$(run gsu audit);      check "7 gsu audit" '[[ "$out" == "less "*sudo-audit-latest.md ]]'
out=$(run gsu bogus);      check "8 unknown word: usage, no sudo" '[[ "$out" == *"usage"* && "$out" != *"sudo B"* ]]'
out=$(run gsu-close);      check "9 old name gsu-close still works" '[ "$out" = "sudo B expire manual" ]'
out=$(run cmds);           check "10 cmds lists every shortcut" '[[ "$out" == "cmds "*"gsu "*"claude2 "* ]]'
out=$(run claude2);        check "11 claude2: switch account" '[ "$out" = "sudo -iu claude2" ]'
out=$(run type -t cmds);   check "12 shortcuts loaded via gsu file" '[ "$out" = function ]'
out=$(SC=/nonexistent run gsu); check "13 no shortcuts file: gsu still works" '[ "$out" = "sudo B grant 5" ]'
n=$(grep -c '^[a-z0-9_-]*() ' "$SC"); d=$(grep -c '^#: [a-z]' "$SC")
check "14 every function has a #: line" '[ "$d" -ge "$n" ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
