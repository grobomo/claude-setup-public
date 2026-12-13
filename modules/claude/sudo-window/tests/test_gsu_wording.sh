#!/bin/sh
# #227: user-facing text says "gsu run", not "sudo window".
# Allowed: history (decisions, plans, lessons, their index
# lines) and root-installed scripts (phase 2, need a gsu run).
set -u
R="${REPO_ROOT:-$(cd "$(dirname "$0")/../../../.." && pwd)}"
cd "$R" || exit 1
ALLOW='^wiki/(decisions|plans)/|^wiki/lessons\.md:'
ALLOW="$ALLOW|^wiki/README\.md:.*\]\((decisions|plans)/"
P2='^modules/claude/sudo-window/claude-sudo-window\.sh:'
P2="$P2|^modules/system/maintenance/[a-z-]+\.sh:"
ALLOW="$ALLOW|$P2|/tests/test_gsu_wording\.sh:"
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; echo "$2"; fail=$((fail+1)); }
bad=$(grep -rIin "sudo window" modules wiki tools |
  grep -vE "$ALLOW")
if [ -z "$bad" ]; then ok "no 'sudo window' outside allow-list"
else no "old wording (#227):" "$bad"; fi
# Card: history keeps the old name, so the
# index points each such link to the new one.
I=wiki/README.md
NOTE='now "gsu run", see 0030'
miss=$(grep -n '^- \[.*sudo window' "$I" |
  grep -v 'gsu-run-rename' | grep -vF "$NOTE")
if [ -z "$miss" ]; then ok "old-name index links say gsu run"
else no "index link lacks the pointer:" "$miss"; fi
if grep -q '^Names: .*"sudo window".*"gsu run"' "$I"
then ok "index has the Names note"
else no "index lacks the Names note" ""; fi
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
