#!/bin/bash
# restore-drill-dry-run.sh (#1846): runs tests/live/restore-drill.sh against fakes:
# a fake clock, deadman-check with file channels, restore-hub --drill on a fixture
# backup, fake stop/start commands. Touches no host and uses no sudo.
# Cases: 1 pass, 2 slow restore (must fail), 3 kill mid-wait (units must restart).
R=$(cd "$(dirname "$0")/.." && cd .. && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }

mkdir -p "$W/bk" "$W/tmp" "$W/dm"
cp -r "$R/modules" "$W/clone-modules" 2>/dev/null
mkdir -p "$W/clone"; mv "$W/clone-modules" "$W/clone/modules"
git -C "$W/clone" init -q
git -C "$W/clone" add -A
git -C "$W/clone" -c user.name=t -c user.email=t@example.invalid commit -qm x
# fixture backup: a real hub db with 4 events, like tests/restore
python3 -I - "$R" "$W" "$(git -C "$W/clone" rev-parse HEAD)" <<'PY' || { echo "FAIL: fixture"; exit 1; }
import hashlib, json, os, sqlite3, sys, time
R, W, commit = sys.argv[1:4]
sys.path.insert(0, os.path.join(R, "modules", "hub"))
import store as S
class C:
    def now(self): return 1000
db = os.path.join(W, "bk", "hub-1000.db")
st = S.Store(db, C())
for i in range(4):
    st.write("journal.test", "w", lambda c, i=i: (None, {"n": i}))
st.w.execute("PRAGMA wal_checkpoint(TRUNCATE)"); st.w.execute("PRAGMA journal_mode=DELETE"); st.w.close()
data = open(db, "rb").read()
c = sqlite3.connect(db); sv = c.execute("SELECT MAX(version) FROM schema_version").fetchone()[0]; c.close()
json.dump({"last_event_id": 4, "sha256": hashlib.sha256(data).hexdigest(), "size": len(data),
           "schema_version": sv, "hub_time": int(time.time()) - 60, "commit": commit},
          open(os.path.join(W, "bk", "hub-1000.json"), "w"))
PY

# fakes: each is a small file so no quoting tangles
echo 100000 > "$W/clock"
printf '#!/bin/bash\ncat %s/clock\n' "$W" > "$W/now"
# shellcheck disable=SC2016  # the $ must reach the file unexpanded
printf '#!/bin/bash\necho $(( $(cat %s/clock) + ${1:-60} )) > %s/clock\n' "$W" "$W" > "$W/adv"
printf '#!/bin/bash\n%s/adv 60\n' "$W" > "$W/nap"
printf '#!/bin/bash\necho stop >> %s/log\n' "$W" > "$W/stop"
printf '#!/bin/bash\necho start >> %s/log\n' "$W" > "$W/start"
printf '#!/bin/bash\ncd %s/dm && python3 -I -c "import json;print(json.load(open(\\"ping.json\\"))[\\"at\\"])"\n' "$W" > "$W/lastping"
printf '#!/bin/bash\necho 4\n' > "$W/mainevent"
cat > "$W/tick" <<TICK
#!/bin/bash
DEADMAN_DIR=$W/dm DEADMAN_CLOCK_FILE=$W/clock DEADMAN_CHANNELS=file:$W/chA,file:$W/chB \
  python3 -I $R/modules/deadman/deadman-check
TICK
cat > "$W/restore" <<RESTORE
#!/bin/bash
$W/adv \${RESTORE_COST:-600}
RESTORE_BACKUPS=$W/bk RESTORE_REPO=$W/clone TMPDIR=$W/tmp RESTORE_STATE_DIR=$W/state \
RESTORE_MAIN_STATE_DIR=$W/none RESTORE_MAIN_SOCKET=$W/none.sock \
  python3 -I $R/modules/restore/restore-hub --drill
RESTORE
chmod +x "$W"/*

setup_case() {   # fresh clock, ping at clock, no alerts
    echo 100000 > "$W/clock"; rm -rf "$W/chA" "$W/chB" "$W/log" "$W/dm"
    DEADMAN_DIR=$W/dm python3 -I "$R/modules/deadman/deadman-record" <<< "ping ok 100000"
    "$W/adv" 60   # the units stop a minute after the last ping
}
drill() {
    exec env RESTORE_FAKE_DISK_PCT=10 DRILL_STOP_CMD="$W/stop" DRILL_START_CMD="$W/start" DRILL_LAST_PING_CMD="$W/lastping" \
    DRILL_MAIN_EVENT_CMD="$W/mainevent" DRILL_RESTORE_CMD="$W/restore" \
    DRILL_ALERT_DIRS="$W/chA $W/chB" DRILL_NOW_CMD="$W/now" DRILL_SLEEP_CMD="$W/nap" \
    DRILL_TICK_CMD="$W/tick" "$@" bash "$R/tests/live/restore-drill.sh"
}

echo "== case 1: all targets met"
setup_case
out=$(drill  2>&1); rc=$?
echo "$out"
[ $rc = 0 ] || bad "case 1: drill exit $rc, wanted 0"
case $out in *"DRILL PASSED"*"") ;; *) bad "case 1: no DRILL PASSED" ;; esac
case $out in *"restored hub answers"*) ;; *) bad "case 1: no timeline" ;; esac
case $out in *"under the 37 min limit"*) ;; *) bad "case 1: no 37 min wording (#2141)" ;; esac
[ "$(cat "$W/log")" = "$(printf 'stop\nstart')" ] || bad "case 1: units not stopped then started"

echo "== case 2: slow restore (4000 s) must fail"
setup_case
out=$(drill RESTORE_COST=4000  2>&1); rc=$?
echo "$out" | tail -n 4
[ $rc = 1 ] || bad "case 2: exit $rc, wanted 1"
case $out in *"MISS: restore took"*) ;; *) bad "case 2: no MISS line" ;; esac

echo "== case 3: kill while waiting, units must restart"
setup_case
printf '#!/bin/bash\nsleep 30\n' > "$W/slow"; chmod +x "$W/slow"
drill DRILL_SLEEP_CMD="$W/slow" DRILL_TICK_CMD= > "$W/out3" 2>&1 &
pid=$!
for _ in $(seq 50); do grep -q stop "$W/log" 2>/dev/null && break; sleep 0.1; done
sleep 0.5
kill -TERM "$pid" 2>/dev/null
wait "$pid"; rc=$?
cat "$W/out3"
[ "$(cat "$W/log")" = "$(printf 'stop\nstart')" ] || bad "case 3: units not restarted after the kill: $(tr '\n' ' ' < "$W/log")"
[ $rc != 0 ] || bad "case 3: exit 0 after a kill"

[ $fails = 0 ] && echo "ok: restore drill dry run" || echo "FAIL: $fails"
exit $((fails > 0))
