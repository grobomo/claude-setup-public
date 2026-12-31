#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4470: the board has 3 manager Now cards; the app showed 1.
# Cause: now_override (#219) makes Now = one fresh task line
# per agent, so the manager's other Now cards turn Queued.
# Default: pins that cause (passes on main). EXPECT_FIX=1:
# the follow-up's red test (all 3 board Now cards stay Now).
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/status"
NOW=$(date +%s)
printf '{"name":"claude","time":%s}\n' "$NOW" >"$T/status/claude.json"
printf '{"task":"#4390 Watching","time":%s}\n' "$NOW" >"$T/status/claude.task"
export STATE_DIR=$T CLAUDE_STATUS_DIRS='' R
OUT=$(python3 -I - <<'P'
import importlib.util, os
R = os.environ["R"]
sp = importlib.util.spec_from_file_location(
    "srv", R + "/modules/comms-app/serve-comms-app.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
st = m.now_override({4390: "Now", 4441: "Now", 4443: "Now"})
print(" ".join(f"{k}={v}" for k, v in sorted(st.items())))
P
)
echo "app view: $OUT"
if [ "${EXPECT_FIX:-0}" = 1 ]; then
  WANT="4390=Now 4441=Now 4443=Now"
else
  WANT="4390=Now 4441=Queued 4443=Queued"
fi
if [ "$OUT" = "$WANT" ]; then echo "ok   $WANT"; exit 0; fi
echo "FAIL want: $WANT"; exit 1
