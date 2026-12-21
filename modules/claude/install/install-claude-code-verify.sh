#!/bin/sh
# Retire the old daily Claude Code verification user timer (#1870).
# The check now runs as claude-code-verify in the health-check runner
# (modules/monitoring/health-checks/checks.conf, every 24h).
#   sh install-claude-code-verify.sh [install|undo]
# Both words only remove the old timer (safe to re-run).
set -eu
U=$HOME/.config/systemd/user
case "${1:-install}" in
  install|undo)
    systemctl --user disable --now claude-code-verify.timer 2>/dev/null || true
    rm -f "$U/claude-code-verify.service" "$U/claude-code-verify.timer"
    systemctl --user daemon-reload
    echo "removed old claude-code-verify.timer (now a health check)" ;;
  *) echo "usage: $0 [install|undo]" >&2; exit 2 ;;
esac
