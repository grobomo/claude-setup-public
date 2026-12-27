#!/bin/bash
# Root step (#3462): swap the new sudo-window script in by rename.
# gsu-file already put the pinned copy at BIN.new (new file, root, 0755).
# Never writes into the running BIN: keeps a copy as BIN.old, then
# renames BIN.new over BIN. Undo: mv -f BIN.old BIN.
set -eu
BIN=/usr/local/sbin/claude-sudo-window
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ -f "$BIN.new" ] || { echo "missing $BIN.new"; exit 1; }
[ "$(stat -c '%U:%a' "$BIN.new")" = root:755 ] || { echo "bad owner or mode on $BIN.new"; exit 1; }
grep -q 'USER ACTION REQUIRED' "$BIN.new" || { echo "marker missing in $BIN.new"; exit 1; }
[ ! -f "$BIN" ] || cp -p "$BIN" "$BIN.old"
mv -f "$BIN.new" "$BIN"
grep -q 'USER ACTION REQUIRED' "$BIN" && echo "Done: $BIN replaced, old copy at $BIN.old"
