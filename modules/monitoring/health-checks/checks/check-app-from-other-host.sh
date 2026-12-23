#!/bin/sh
# check-app-from-other-host.sh (#1870, folded from the timer of #1623):
# runs heartbeat/check-app-from-other-host once per call. That script
# keeps its own 2-fails-in-a-row state and opens the app-down issue.
# No config file (this host is not the watcher) -> skip, exit 0.
# Exit 1 = bad config or gh error (the runner raises its card/log).
# Env: APP_CHECK_CONF, APP_CHECK_SCRIPT (tests).
here=$(cd "$(dirname "$0")" && pwd)
conf=${APP_CHECK_CONF:-$HOME/.config/claude-setup/app-check.env}
[ -r "$conf" ] || { echo "skipped: no $conf (not the watcher host)"; exit 0; }
# The old service set PATH and GH; the runner may not (#1897).
PATH=$HOME/.local/bin:$PATH; export PATH
GH=${GH:-$HOME/.local/bin/gh}; [ -x "$GH" ] || GH=gh; export GH
s=${APP_CHECK_SCRIPT:-$here/../../heartbeat/check-app-from-other-host}
exec sh "$s"
