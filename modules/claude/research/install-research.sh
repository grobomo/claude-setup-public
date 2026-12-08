#!/bin/sh
# Install (or `undo`) the reddit skill for Claude Code:
# ~/.claude/skills/reddit/SKILL.md, pointing at this module's wrapper.
# The reader itself (reddit-reader, pinned commit + venv) is set up
# separately (wiki/plans/setup-script.md, decision 0007).
#   sh install-research.sh [install|undo]
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
D=$HOME/.claude/skills/reddit
case "${1:-install}" in
  install)
    mkdir -p "$D"
    if [ -f "$D/SKILL.md" ]; then
      B=${STATE_DIR:-$HOME/.local/state/claude-setup}/backups; mkdir -p "$B"
      cp "$D/SKILL.md" "$B/reddit-SKILL.md.bak-$(date +%Y%m%d-%H%M%S)"
    fi
    sed "s|@RESEARCH_DIR@|$HERE|g" "$HERE/skills/reddit/SKILL.md.in" > "$D/SKILL.md"
    echo "installed: $D/SKILL.md" ;;
  undo)
    rm -f "$D/SKILL.md"; rmdir "$D" 2>/dev/null || true; echo "removed: $D/SKILL.md" ;;
  *) echo "usage: $0 [install|undo]" >&2; exit 2 ;;
esac
