#!/bin/sh
# install-audit-manager-day.sh: daily 17:30 auditor (#1156).
# Usage:  sh install-audit-manager-day.sh [MEMORY_DIR]
# MEMORY_DIR: the manager's Claude memory folder (has MEMORY.md).
# Writes the private env file once (keeps edits on re-run).
# Needs gh (logged in) and claude. The daily run is the clock
# user job modules/clock/user-jobs.d/audit-manager-day (#2589).
set -eu
E=$HOME/.config/claude-setup/audit-manager-day.env
mkdir -p "$(dirname "$E")"
if [ ! -f "$E" ]; then
  L=$(gh api user --jq .login)
  umask 077
  {
    echo "MANAGER_LOGIN=$L"
    echo "AUDITOR_MODEL=sonnet"
    echo "AUDITOR_TURNS=30"
    echo "AUDITOR_MEMORY=${1:-}"
  } > "$E"
fi
echo "auditor: config $E (the clock runs it daily)"
