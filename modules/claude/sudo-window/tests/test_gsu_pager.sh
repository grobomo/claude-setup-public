#!/usr/bin/env bash
# #558: gsu grant shows the plan in less on a terminal, cat
# otherwise. Tests the pager block of claude-sudo-window.sh
# (cut out by its begin/end markers), no root: real less on
# a pty (drive-pty.py), and a stub less for the env checks.
# Usage: bash tests/test_gsu_pager.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-$HERE/claude-sudo-window.sh}
DRV="timeout 30 python3 $HERE/tests/drive-pty.py"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# the block + the helpers it uses, then a 100-line "plan"
{ echo 'say() { for t in "$@"; do echo "$t"; done; }'
  sed -n '/^# --- pager (v15, #558) begin/,/^# --- pager end/p' "$SRC"
  echo 'txt() { for i in $(seq 1 100); do echo "line-$i"; done; }'
  echo 'page txt; read -r -t 2 x || x=; echo "after-less"'
} > "$T/h.sh"
mkdir "$T/bin"; LESSBIN=$(command -v less)
n=$(grep -c . "$T/h.sh")
check "0 pager block found in the script" '[ "$n" -gt 10 ] && grep -q "^page()" "$T/h.sh"'

out=$(bash "$T/h.sh" < /dev/null 2>&1)
check "1 not a terminal: plain text, all lines, no tip" '[[ "$out" == *line-1$'"'"'\n'"'"'line-2* && "$out" == *line-100* && "$out" != *"Tip:"* ]]'

out=$(TERM=xterm $DRV "q=done" q -- bash "$T/h.sh" 2>&1); rc=$?
check "2 terminal: less shows the top with the tip prompt" '[ $rc -eq 0 ] && [[ "$out" == *"Tip: the plan opens in less."* && "$out" == *line-1* && "$out" == *"G=end space=page q=done then type yes"* ]]'
check "2b less waits at the top (line 100 not shown yet)" '[[ "$out" != *line-100* ]]'
check "2c after q, the script goes on (yes question follows)" '[[ "$out" == *"after-less"* ]]'

out=$(TERM=xterm $DRV "q=done" G "q=done" q -- bash "$T/h.sh" 2>&1); rc=$?
check "3 G jumps to the end" '[ $rc -eq 0 ] && [[ "$out" == *line-100* && "$out" == *after-less* ]]'

out=$(TERM=dumb $DRV -- bash "$T/h.sh" 2>&1)
check "4 TERM=dumb: plain text, no less" '[[ "$out" == *line-100* && "$out" != *"Tip:"* ]]'
out=$(TERM=../x $DRV -- bash "$T/h.sh" 2>&1)
check "4b TERM with a path: plain text, no less" '[[ "$out" == *line-100* && "$out" != *"Tip:"* ]]'

# stub less: prints its args and env (one per line)
printf '%s\n' '#!/bin/sh' 'echo "ARGS $*"; env | sed "s/^/ENV /"' > "$T/bin/less"
chmod +x "$T/bin/less"
out=$(PATH="$T/bin:$PATH" TERM=xterm LESS=-evil LESSOPEN='|evil %s' LESSCLOSE=evil LESSSECURE_ALLOW=shell LESSKEY_CONTENT=evil $DRV -- bash "$T/h.sh" 2>&1)
check "5 less runs with LESSSECURE=1 and no history" '[[ "$out" == *"ENV LESSSECURE=1"* && "$out" == *"ENV LESSHISTFILE=-"* ]]'
check "5b caller's LESS/LESSOPEN/LESSKEY/ALLOW dropped" '! printf "%s" "$out" | grep -qE "ENV (LESS=|LESSOPEN|LESSCLOSE|LESSSECURE_ALLOW|LESSKEY)"'
check "5c flags: -X -F and the tip as -P prompt" '[[ "$out" == *"ARGS -X -F -PG=end space=page q=done then type yes"* ]]'
printf '%s\n' '#!/bin/sh' 'cat > /dev/null; exit 1' > "$T/bin/less"
out=$(PATH="$T/bin:$PATH" TERM=xterm $DRV -- bash "$T/h.sh" 2>&1)
check "6 less fails: plan shown as text, script goes on" '[[ "$out" == *"less failed"* && "$out" == *line-100* && "$out" == *after-less* ]]'

# Real less, escape keys (#388 review): ! and | run a shell, v an
# editor. send-keys-pty.py types them, then q until less exits.
# h.sh must refuse all three; u.sh (LESSSECURE=1 removed) is the
# control: there ! and | must create the file, so the keys really
# reach less and check 8 cannot pass by accident.
KEYS="timeout 60 python3 $HERE/tests/send-keys-pty.py"
sed 's/ LESSSECURE=1 / /' "$T/h.sh" > "$T/u.sh"
esc() { # $1 = script, $2 = file tag; sets out, rc
  out=$(TERM=xterm $KEYS "q=done" "!touch $T/pw-$2-bang" $'\r' $'\r' -- bash "$T/$1" 2>&1); rc=$?
  out2=$(TERM=xterm $KEYS "q=done" "|.touch $T/pw-$2-pipe" $'\r' $'\r' -- bash "$T/$1" 2>&1); rc=$((rc+$?))
  out3=$(TERM=xterm EDITOR="touch $T/pw-$2-edit" VISUAL="touch $T/pw-$2-edit" $KEYS "q=done" v $'\r' -- bash "$T/$1" 2>&1); rc=$((rc+$?))
  out="$out$out2$out3"; }
esc h.sh s
check "8 real less: ! | v refused, no file made" '[ $rc -eq 0 ] && [ ! -e "$T/pw-s-bang" ] && [ ! -e "$T/pw-s-pipe" ] && [ ! -e "$T/pw-s-edit" ] && [ "$(printf "%s" "$out" | grep -o "not available" | wc -l)" -eq 3 ] && [ "$(printf "%s" "$out" | grep -c after-less)" -eq 3 ]'
esc u.sh u
check "8b control: no LESSSECURE, ! and | make files" '! cmp -s "$T/h.sh" "$T/u.sh" && [ -e "$T/pw-u-bang" ] && [ -e "$T/pw-u-pipe" ]'

tip=$(sed -n 's/^TIP="\(.*\)"$/\1/p' "$SRC")
check "7 tip fits 38 cols, no less prompt specials" '[ -n "$tip" ] && [ ${#tip} -le 38 ] && ! printf "%s" "$tip" | grep -q "[%?:.\\\\]"'
echo "less used: $LESSBIN"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
