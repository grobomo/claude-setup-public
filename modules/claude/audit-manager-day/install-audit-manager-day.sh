#!/bin/sh
# install-audit-manager-day.sh: daily 17:30 auditor (#1156).
# Usage:  sh install-audit-manager-day.sh [MEMORY_DIR]
# MEMORY_DIR: the manager's Claude memory folder (has MEMORY.md).
# Writes the private env file once (keeps edits on re-run) and
# turns the timer on. Needs gh (logged in) and claude. Undo:
#   systemctl --user disable --now audit-manager-day.timer
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
E=$HOME/.config/claude-setup/audit-manager-day.env
U=$HOME/.config/systemd/user
mkdir -p "$(dirname "$E")" "$U"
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
cp "$HERE/audit-manager-day.service" \
  "$HERE/audit-manager-day.timer" "$U/"
systemctl --user daemon-reload
systemctl --user enable --now audit-manager-day.timer
echo "auditor: timer on; config $E"
