#!/bin/sh
# deploy-rerun: run
# Install the 1-minute log forwarding timer (#892).
# Undo: systemctl --user disable --now forward-browser-log.timer
set -eu
# --dry-run (#1987): deploy-main's marker test calls this; change nothing.
case "${1:-}" in --dry-run) echo "forward-browser-log: dry run, nothing changed"; exit 0 ;; esac
R=${RUN_USER_DIR:-/run/user/$(id -u)}
if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -d "$R" ]; then XDG_RUNTIME_DIR=$R; export XDG_RUNTIME_DIR; fi
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$HOME/.config/systemd/user"
cp "$HERE/forward-browser-log.service" "$HERE/forward-browser-log.timer" "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now forward-browser-log.timer
echo "log forwarding: timer on; host copy: ~/.local/state/claude-setup/browser-actions.jsonl"
