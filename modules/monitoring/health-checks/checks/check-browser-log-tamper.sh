#!/bin/sh
# check-browser-log-tamper.sh (#892): fails while the browser log
# forwarder's tamper alarm file exists (forward-browser-log.sh
# writes it). One P1 card; clear with forward-browser-log.sh
# --accept. Test hook: FORWARD_STATE.
set -eu
A=${FORWARD_STATE:-$HOME/.local/state/claude-setup}/browser-log-tamper
[ ! -e "$A" ] || { cat "$A"; exit 1; }
