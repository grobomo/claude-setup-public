#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# wiki/queue/1296.steps (#1296, part of #1728): provider is the first
# command line (the first gsu-file lines are skipped).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/wiki/queue/1296.steps
fails=0
first=$(grep -v "^#" "$S" | grep -v "^gsu-file" | head -1)
if [ "$first" = "/opt/claude-setup/modules/console-runner/gsu-console-step.sh provider" ]; then
  echo "ok: provider is the first command line"
else
  echo "FAIL: provider is the first command line [$first]"; fails=1
fi
exit "$fails"
