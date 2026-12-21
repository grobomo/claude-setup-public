#!/bin/sh
# install-claude-usage-report.sh: hourly wiki/usage.md (tokens per day,
# chart) + a GitHub comment when the weekly limit passes 50/75/90 %.
# Usage:  sh install-claude-usage-report.sh OWNER/REPO#ISSUE
# Also sets the status line (install-claude-statusline.sh), which
# records the weekly %. Undo:
#   sh ../weekly-report/install-weekly-report.sh --off claude-usage-report
set -eu
# A Claude Bash shell has no XDG_RUNTIME_DIR; systemctl/systemd-run --user
# then cannot find the user bus (#315). RUN_USER_DIR: tests only.
R=${RUN_USER_DIR:-/run/user/$(id -u)}
if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -d "$R" ]; then XDG_RUNTIME_DIR=$R; export XDG_RUNTIME_DIR; fi
T=${1:-}
case "$T" in */*\#[0-9]*) ;; *) echo "Usage: sh $0 OWNER/REPO#ISSUE"; exit 2 ;; esac
HERE=$(cd "$(dirname "$0")" && pwd)
sh "$HERE/install-claude-statusline.sh"
E=$HOME/.config/claude-setup/usage-report.env
mkdir -p "$(dirname "$E")" "$HOME/.config/systemd/user"
printf 'USAGE_ALERT_TARGET=%s\n' "$T" > "$E"; chmod 600 "$E"
# #1948: the hourly job lives in the shared weekly-report timer; the
# installer also removes the old own timer.
sh "$HERE/../weekly-report/install-weekly-report.sh" claude-usage-report
systemctl --user start weekly-report.service
echo "usage report: job on in weekly-report.timer; page: ~/claude-setup-private/wiki/usage.md"
