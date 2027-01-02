#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4864: the filer runs from the 1-min clock lane every 5 min as a
# 10 s launcher: one systemd-run with flock -n and --clock; skipped
# while the unit is active.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
L=$R/modules/clock/user-jobs-fast.d/file-delegate-cards
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$L" ] && bash -n "$L" && ok "launcher executable, syntax" || no "launcher"
sed -n 2p "$L" | grep -q '^# Clock user job (#' && ok "line 2 header" || no "line 2"
python3 -I - "$L.json" <<'PY' && ok "manifest every 5, timeout 10" || no "manifest"
import json, sys
m = json.load(open(sys.argv[1]))
assert m.get("every") == 5 and m.get("timeout") == 10 and "at" not in m, m
PY
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home"
printf '#!/bin/sh\necho "$@" >> "%s/run.log"\n' "$T" > "$T/run"
printf '#!/bin/sh\n[ "$CTL_STATE" = active ]\n' > "$T/ctl"
chmod +x "$T/run" "$T/ctl"
go() { HOME=$T/home SYSTEMD_RUN=$T/run SYSTEMCTL=$T/ctl CLOCK_STATE_DIR=$T/st CTL_STATE=$1 bash "$L" >/dev/null 2>&1; }
go inactive; a=$(cat "$T/run.log" 2>/dev/null)
for w in RuntimeMaxSec=200 --unit=clock-file-delegate-cards-run "flock -n $T/home/.cache/file-delegate-cards.lock" "tools/file-delegate-cards --clock"; do
  case $a in *"$w"*) ok "passes $w" ;; *) no "missing $w: $a" ;; esac
done
rm -f "$T/run.log"; go active
[ ! -e "$T/run.log" ] && ok "active: skipped" || no "active: started"
exit $fail
