#!/bin/sh
# Tests for checks/check-installed-copies.sh (#893): a temp repo copy
# of the two real installers, HOME override. Source changed -> alert;
# unrelated change -> nothing. Usage: sh .../tests/test_check_installed_copies.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
R=$(cd "$D/../../.." && pwd)
S=${CHECK:-$D/checks/check-installed-copies.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
M=$T/repo/modules
mkdir -p "$T/home" "$M/claude"
cp -r "$R/modules/claude/subagent-models" "$R/modules/claude/research" "$M/claude/"
export HOME="$T/home" COPIES_MODULES="$M" STATE_DIR="$T/state"
fails=0
t() { # name want_rc want_text
  set +e; out=$(sh "$S" 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"
  then echo "ok   $1"
  else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
t "1 nothing installed -> ok" 0 "2 installers checked, all current"
sh "$M/claude/subagent-models/install-subagent-models.sh" >/dev/null
sh "$M/claude/research/install-research.sh" >/dev/null
t "2 fresh install -> ok" 0 "all current"
echo "# new rule" >> "$M/claude/subagent-models/scan-files.md"
t "3 agent source changed -> alert" 1 "scan-files.md differs from"
sh "$M/claude/subagent-models/install-subagent-models.sh" >/dev/null
t "4 re-installed -> ok" 0 "all current"
echo "extra" >> "$M/claude/research/skills/reddit/SKILL.md.in"
t "5 skill source changed -> alert" 1 "SKILL.md differs from"
sh "$M/claude/research/install-research.sh" >/dev/null
t "6 re-installed -> ok" 0 "all current"
echo "unrelated" > "$M/claude/research/README.md"
echo "unrelated" >> "$M/claude/subagent-models/README.md"
t "7 unrelated change -> nothing" 0 "all current"
echo "hand edit" >> "$HOME/.claude/agents/scan-files.md"
t "8 hand-edited copy -> alert" 1 "scan-files.md differs"
if [ "$fails" = 0 ]; then echo "all ok"; else echo "$fails failed"; exit 1; fi
