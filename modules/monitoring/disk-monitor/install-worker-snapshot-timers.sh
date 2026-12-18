#!/bin/bash
# Install the disk-fill snapshot timer under each worker account
# (#1221). Workers cannot read the manager's repo, so the script
# and units are piped as a tar through tools/as-worker and the
# unit's ExecStart is pointed at the worker's own copy.
#   install-worker-snapshot-timers.sh [--dry-run] [USER...]
# Default USERs: claude2 .. claude9. A user that fails is reported
# and skipped; exit 1 if any failed. Env: AS_WORKER (command).
set -u
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../../.." && pwd)
AS=${AS_WORKER:-$R/tools/as-worker}
dry=0
[ "${1:-}" = --dry-run ] && { dry=1; shift; }
[ $# -gt 0 ] || set -- claude2 claude3 claude4 claude5 claude6 claude7 claude8 claude9
# Runs as the worker: unpack, repoint ExecStart, enable the timer.
# shellcheck disable=SC2016  # expands on the worker, not here
REMOTE='D=$HOME/.local/share/claude-setup/snapshot
U=$HOME/.config/systemd/user
mkdir -p "$D" "$U" && tar -x -C "$D" &&
cp "$D"/snapshot-disk-fill.timer "$U"/ &&
sed "s|^ExecStart=.*|ExecStart=/usr/bin/python3 -I $D/snapshot-disk-fill.py|" \
  "$D"/snapshot-disk-fill.service > "$U"/snapshot-disk-fill.service &&
export XDG_RUNTIME_DIR=/run/user/$(id -u) &&
systemctl --user daemon-reload &&
systemctl --user enable --now snapshot-disk-fill.timer'
bad=0
for u in "$@"; do
  if [ $dry = 1 ]; then echo "would install for $u"; continue; fi
  if tar -C "$H" -cf - snapshot-disk-fill.py snapshot-disk-fill.service \
      snapshot-disk-fill.timer |
      "$AS" "$u" "1221-snapshot" bash -c "$REMOTE"; then
    echo "ok   $u"
  else
    echo "FAIL $u"; bad=1
  fi
done
exit $bad
