#!/bin/sh
# Install (or `undo`) the daily Claude Code verification user timer.
#   sh install-claude-code-verify.sh [install|undo]
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
U=$HOME/.config/systemd/user
case "${1:-install}" in
  install)
    mkdir -p "$U"
    sed "s|%h/claude-setup/modules/claude/install|$HERE|" "$HERE/claude-code-verify.service" > "$U/claude-code-verify.service"
    cp "$HERE/claude-code-verify.timer" "$U/"
    systemctl --user daemon-reload
    systemctl --user enable --now claude-code-verify.timer
    echo "installed: claude-code-verify.timer (daily)" ;;
  undo)
    systemctl --user disable --now claude-code-verify.timer 2>/dev/null || true
    rm -f "$U/claude-code-verify.service" "$U/claude-code-verify.timer"
    systemctl --user daemon-reload
    echo "removed: claude-code-verify.timer" ;;
  *) echo "usage: $0 [install|undo]" >&2; exit 2 ;;
esac
