#!/bin/sh
# send-client-configs-daily.sh: run send-client-configs.sh at most
# once a day, from your shell profile (#48). iSH runs ~/.profile each
# time the app opens, so one line there sends your configs on the
# first open of each day. Later opens that day do nothing.
#
#   sh send-client-configs-daily.sh HOST [FILE...]
#
# Same HOST and FILE as send-client-configs.sh (which must sit in the
# same folder). Success writes today's date to the stamp file; a
# failure prints one line and retries on the next open.
# Env: STATE (default ~/.local/state/claude-setup), SEND_TIMEOUT
# (seconds, default 60; used when a `timeout` command exists).
# Exit: 0 sent or already sent today, 1 send failed, 2 usage.
set -u
[ $# -ge 1 ] || { echo "usage: sh send-client-configs-daily.sh HOST [FILE...]" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
STATE=${STATE:-$HOME/.local/state/claude-setup}
STAMP=$STATE/client-configs-sent
LOG=$STATE/client-configs.log
today=$(date +%Y-%m-%d)
[ "$(cat "$STAMP" 2>/dev/null)" = "$today" ] && exit 0
mkdir -p "$STATE"
T=""
command -v timeout >/dev/null 2>&1 && T="timeout ${SEND_TIMEOUT:-60}"
{ echo "== $(date '+%Y-%m-%d %H:%M:%S')"
  $T sh "$HERE/send-client-configs.sh" "$@" 2>&1; echo "rc=$?"; } >> "$LOG"
# keep the log short
tail -n 200 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
if [ "$(tail -n 1 "$LOG")" = "rc=0" ]; then
  echo "$today" > "$STAMP"
  exit 0
fi
echo "config send failed; see $LOG (retries next open)" >&2
exit 1
