#!/bin/sh
# Install (or `undo`) the Claude launcher aliases: ~/.bashrc.d/claude-setup.sh
# (cl = start or resume Claude under the one-at-a-time lock).
#   sh install-lock.sh [install|undo]
# Needs a ~/.bashrc that sources ~/.bashrc.d/* (RHEL/Fedora default skel).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
F=$HOME/.bashrc.d/claude-setup.sh
case "${1:-install}" in
  install)
    mkdir -p "$HOME/.bashrc.d"
    # Backups go OUTSIDE ~/.bashrc.d: ~/.bashrc sources every file there,
    # so a backup there would run too and bring the old aliases back.
    B=${STATE_DIR:-$HOME/.local/state/claude-setup}/backups
    if [ -f "$F" ]; then mkdir -p "$B"; cp "$F" "$B/claude-setup.sh.bak-$(date +%Y%m%d-%H%M%S)"; fi
    # A symlink here would be written THROUGH (into its target, e.g. a
    # repo folder that later disappears: 2026-12-07). Always a real file.
    [ -L "$F" ] && rm -f "$F"
    sed "s|@LOCK_DIR@|$HERE|g" "$HERE/bashrc.d/claude-setup.sh.in" > "$F"
    grep -q 'bashrc.d' "$HOME/.bashrc" 2>/dev/null ||
      echo "note: ~/.bashrc does not read ~/.bashrc.d; add a loop that sources it"
    echo "installed: $F (open a new shell to use cl)" ;;
  undo)
    rm -f "$F"; echo "removed: $F" ;;
  *) echo "usage: $0 [install|undo]" >&2; exit 2 ;;
esac
