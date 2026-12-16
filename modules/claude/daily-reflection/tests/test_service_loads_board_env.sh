#!/bin/sh
# #730: the unit must load board.env (PUBLIC_REPO) before
# daily-reflection.env, so the latter's values win.
set -eu
U=$(cd "$(dirname "$0")/.." && pwd)/daily-reflection.service
B=$(grep -n '^EnvironmentFile=-%h/.config/claude-setup/board.env$' "$U" | cut -d: -f1)
R=$(grep -n '^EnvironmentFile=%h/.config/claude-setup/daily-reflection.env$' "$U" | cut -d: -f1)
[ -n "$B" ] || { echo "FAIL unit does not load optional board.env"; exit 1; }
echo "ok   unit loads optional board.env"
[ -n "$R" ] && [ "$B" -lt "$R" ] || { echo "FAIL board.env must come before daily-reflection.env"; exit 1; }
echo "ok   board.env is loaded first"
