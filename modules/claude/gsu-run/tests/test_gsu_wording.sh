#!/bin/sh
# #227: user-facing text says "gsu run", not "sudo window".
# Allowed: history only (decisions, plans, lessons, their
# index lines). Names of files and paths are a later phase.
set -u
R="${REPO_ROOT:-$(cd "$(dirname "$0")/../../../.." && pwd)}"
cd "$R" || exit 1
ALLOW='^wiki/(decisions|plans)/|^wiki/lessons\.md:'
ALLOW="$ALLOW|^wiki/(README|INDEX)\.md:.*\]\((decisions|plans)/"
ALLOW="$ALLOW|/tests/test_gsu_wording\.sh:"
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
# #1107: the folder is gsu-run. The old name is only a
# symlink (user units still use it until step 5), and no
# live file names the old folder except history.
if [ -L modules/claude/sudo-window ] &&
  [ "$(readlink modules/claude/sudo-window)" = gsu-run ] &&
  [ -d modules/claude/gsu-run ]
then ok "sudo-window is a symlink to gsu-run"
else no "folder rename/symlink wrong" ""; fi
OLD=$(grep -rIn "claude/sudo-window" modules tools tests |
  grep -v '/tests/test_gsu_wording\.sh:' |
  grep -v '^modules/system/maintenance/setup-sudo-no-syslog\.sh:')
# ^ root-installed file: editing a comment would raise a gsu
# approval card for nothing (manager review, PR 859). Fix it
# together with the next real change to that file.
if [ -z "$OLD" ]; then ok "no live path names old folder"
else no "old folder path (#1107):" "$OLD"; fi
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
