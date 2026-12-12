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
bad=$(grep -rIin "sudo window" modules wiki tools |
  grep -vE "$ALLOW")
if [ -n "$bad" ]; then
  echo "FAIL  old wording (#227):"
  echo "$bad"
  echo "passed 0, failed 1"
  exit 1
fi
echo "PASS  no 'sudo window' outside allow-list"
echo "passed 1, failed 0"
