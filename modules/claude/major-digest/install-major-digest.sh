#!/bin/sh
# deploy-rerun: run
# install-major-digest.sh: turn on the 08:00/18:00 CT digest (#1153).
# Usage: sh install-major-digest.sh
# Copies the unit files to ~/.config/systemd/user and enables the
# timer. Needs board.env (REPO) and gh logged in. Undo:
#   sh modules/claude/weekly-report/install-weekly-report.sh \
#     --off major-digest
# (#1864: runs in the shared weekly-report.timer)
set -eu
# --dry-run (#1987): deploy-main's marker test calls this; change nothing.
case "${1:-}" in --dry-run) echo "major-digest: dry run, nothing changed"; exit 0 ;; esac
HERE=$(cd "$(dirname "$0")" && pwd)
sh "$HERE/../weekly-report/install-weekly-report.sh" major-digest
systemctl --user list-timers weekly-report.timer --no-pager || true
