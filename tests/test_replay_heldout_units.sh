#!/bin/bash
# #3212: replay units carry each plan property; --runner fork replays
# a fires and a silent scenario; expect swapped fails; no names leak.
# Usage: bash tests/test_replay_heldout_units.sh
D=$(cd "$(dirname "$0")/.." && pwd)
H=${H:-$D/modules/pain/heldout}
PLAN=$D/wiki/plans/pain-heldout-weekly.md
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
for p in DynamicUser=yes PrivateNetwork=yes ProtectSystem=strict ProtectHome=yes PrivateTmp=yes NoNewPrivileges=yes CapabilityBoundingSet= RuntimeMaxSec=120 BindReadOnlyPaths= InaccessiblePaths=; do
  grep -q -- "-p $p" "$PLAN" || no "plan lists $p"
  grep -q -- "-p $p" "$H/pain-heldout-replay.service" && ok "unit has $p" || no "unit has $p"
  grep -q "\"$p\|$p" "$H/replay_heldout.py" && ok "script has $p" || no "script has $p"
done
grep -q '^OnCalendar=Sun 03:00' "$H/pain-heldout-replay.timer" && ok "timer weekly" || no "timer weekly"
grep -q '^Persistent=yes' "$H/pain-heldout-replay.timer" && ok "timer persistent" || no "timer persistent"
grep -q -- '--runner systemd-run' "$H/pain-heldout-replay.service" && ok "unit uses systemd-run" || no "unit uses systemd-run"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir "$T/sens" "$T/a" "$T/b"
printf '#!/bin/sh\n[ "$FIRE" = 1 ] && exit 1\nexit 0\n' > "$T/sens/fake"
chmod 755 "$T/sens/fake"
echo '{"name":"zzname1","sensor":"fake","env":{"FIRE":"1"},"expect_exit":1}' > "$T/a/1.json"
echo '{"name":"zzname2","sensor":"fake","env":{"FIRE":"0"},"expect_exit":0}' > "$T/a/2.json"
echo '{"name":"zzname1","sensor":"fake","env":{"FIRE":"1"},"expect_exit":0}' > "$T/b/1.json"
echo '{"name":"zzname2","sensor":"fake","env":{"FIRE":"0"},"expect_exit":1}' > "$T/b/2.json"
R="python3 -I $H/replay_heldout.py --runner fork"
out=$($R "$T/a" "$T/sens"); [ "$out" = "passed 2 failed 0" ] && ok "passed 2 failed 0" || no "passed 2 failed 0 (got: $out)"
out=$($R "$T/b" "$T/sens"); [ "$out" = "passed 0 failed 2" ] && ok "swapped: failed 2" || no "swapped: failed 2 (got: $out)"
all=$($R "$T/a" "$T/sens" 2>&1; $R "$T/b" "$T/sens" 2>&1)
echo "$all" | grep -q 'zzname\|fake' && no "no name leak" || ok "no name leak"
python3 -I "$H/replay_heldout.py" --runner bogus "$T/a" "$T/sens" >/dev/null; [ $? = 2 ] && ok "bad runner is usage" || no "bad runner is usage"
exit $fail
