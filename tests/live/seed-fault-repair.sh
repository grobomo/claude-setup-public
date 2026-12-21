#!/bin/bash
# seed-fault-repair.sh (#1910, plan rebuild-phase-2 step 7, exit test E9): the manager runs it
# ONCE after the gsu install (wiki/howto/install-clock-and-repair-run.md). It seeds a harmless
# fault (the root-owned marker the `seed-fault` watchdog check looks for), waits for the
# watchdog to start ONE real repair run, then checks the run: one start only (the lock and cap
# hold), the unit's memory limit, a handoff in the spool that names the seeded check and the
# allow-list that was in force. The marker is always removed again (trap), even on failure.
# Exit 0 all checks met, 1 a check missed, 64 bad setup.
#
# Nothing here is hard-wired to a host or to sudo: every action is a command in a variable,
# run with eval. The dry run (seed-fault-repair-dry-run.sh) sets them to fakes. For the real
# run the manager sets them (examples use placeholders):
#   SEED_CREATE_CMD   "sudo touch /var/lib/watchdog/seed-fault"   make the fault (a sudo step)
#   SEED_REMOVE_CMD   "sudo rm -f /var/lib/watchdog/seed-fault"   clear it (the trap runs it)
#   SEED_STARTS_CMD   prints how many times repair-run.service started since $SEED_SINCE (epoch
#                     seconds, exported), e.g. journalctl -u repair-run.service --since "@$SEED_SINCE"
#                     | grep -c 'Started '
#   SEED_MEMMAX_CMD   prints the unit's memory limit in bytes (systemctl show -p MemoryMax --value ...)
#   SEED_MEM_EXPECT   the bytes the unit file configures (MemoryMax=2G is 2147483648)
#   SEED_HANDOFF_DIR  the spool directory the repair run writes handoff-*.json into
# Optional: SEED_ALLOWLIST (path of the installed repair-allowlist.txt: its SHA-256 must equal the
# handoff's allowlist_sha256), SEED_NOW_CMD (date +%s), SEED_SLEEP_CMD (sleep 60),
# SEED_TICK_CMD (run once per poll; the dry run runs the watchdog here), SEED_WAIT_S (2400: two
# watchdog runs = 10 min, plus the 30 min a run may take).
# Not checkable here: that every tool call stayed inside the allow-list. The handoff carries the
# run's permission_denials; the how-to says to read the transcript once by hand.

NOW_CMD=${SEED_NOW_CMD:-date +%s}
SLEEP_CMD=${SEED_SLEEP_CMD:-sleep 60}
WAIT_S=${SEED_WAIT_S:-2400}

for v in SEED_CREATE_CMD SEED_REMOVE_CMD SEED_STARTS_CMD SEED_MEMMAX_CMD SEED_MEM_EXPECT SEED_HANDOFF_DIR; do
    if [ -z "${!v}" ]; then
        echo "seed-fault-repair: $v is not set (see the header)" >&2
        exit 64
    fi
done
case $SEED_MEM_EXPECT in *[!0-9]* ) echo "seed-fault-repair: SEED_MEM_EXPECT must be bytes" >&2; exit 64 ;; esac
now() { eval "$NOW_CMD"; }

created=0 removed=0 sleeper=""
# shellcheck disable=SC2317  # called through trap
remove_fault() {
    [ "$created" = 1 ] && [ "$removed" = 0 ] || return 0
    removed=1
    echo "trap: removing the seeded fault"
    eval "$SEED_REMOVE_CMD" || echo "trap: REMOVE FAILED, delete the marker by hand" >&2
}
# shellcheck disable=SC2317  # called through trap
on_signal() {
    [ -n "$sleeper" ] && kill "$sleeper" 2>/dev/null
    echo "seed-fault-repair: interrupted" >&2
    exit 130
}
trap remove_fault EXIT
trap on_signal INT TERM HUP
nap() { eval "$SLEEP_CMD" & sleeper=$!; wait "$sleeper"; sleeper=""; }

fails=0
miss() { echo "MISS: $1"; fails=$((fails + 1)); }
newest_handoff() {   # newest handoff-*.json in the spool, or nothing
    # shellcheck disable=SC2012  # file names are handoff-RUN.json, no odd characters
    ls -t "$SEED_HANDOFF_DIR"/handoff-*.json 2>/dev/null | head -n 1
}

export SEED_SINCE
SEED_SINCE=$(now)
before=$(eval "$SEED_STARTS_CMD")
case $before in *[!0-9]* | "") echo "seed-fault-repair: SEED_STARTS_CMD must print a number" >&2; exit 64 ;; esac
old=$(newest_handoff)

created=1                       # from here the trap removes the fault
echo "step: seed the fault"
eval "$SEED_CREATE_CMD" || { echo "seed-fault-repair: create command failed" >&2; exit 64; }

echo "step: wait for one repair run and its handoff"
handoff="" polls=0
while :; do
    h=$(newest_handoff)
    if [ -n "$h" ] && [ "$h" != "$old" ]; then handoff=$h; break; fi
    [ -n "$SEED_TICK_CMD" ] && eval "$SEED_TICK_CMD" >/dev/null 2>&1
    polls=$((polls + 1))
    if [ $(($(now) - SEED_SINCE)) -gt "$WAIT_S" ]; then
        miss "no handoff within $((WAIT_S / 60)) min of the seeded fault"
        break
    fi
    nap
done
# the fault has done its job: clear it so no second run starts after this one
remove_fault

starts=$(( $(eval "$SEED_STARTS_CMD") - before ))
echo "repair-run starts: $starts"
[ "$starts" = 1 ] || miss "$starts repair runs started, wanted exactly 1 (lock or cap broken?)"

mem=$(eval "$SEED_MEMMAX_CMD")
echo "unit memory limit: $mem (configured $SEED_MEM_EXPECT)"
[ "$mem" = "$SEED_MEM_EXPECT" ] || miss "memory limit $mem is not the configured $SEED_MEM_EXPECT"

if [ -n "$handoff" ]; then
    echo "handoff: $handoff"
    sum=""
    [ -n "$SEED_ALLOWLIST" ] && sum=$(sha256sum "$SEED_ALLOWLIST" | cut -d' ' -f1)
    out=$(python3 -I - "$handoff" "$sum" <<'PY'
import json, sys
path, want = sys.argv[1], sys.argv[2]
try:
    h = json.load(open(path))
except (OSError, ValueError) as e:
    print("MISS: handoff is not valid JSON (%s)" % type(e).__name__)
    sys.exit(0)
print("handoff status=%s exit_code=%s checks=%s" % (h.get("status"), h.get("exit_code"), ",".join(h.get("checks", []))))
res = h.get("result")
if isinstance(res, dict):
    print("permission_denials: %d" % len(res.get("permission_denials") or []))
if h.get("status") not in ("fixed", "error", "timeout"):
    print("MISS: handoff has no status")
if "seed-fault" not in h.get("checks", []):
    print("MISS: handoff does not name the seed-fault check")
if want and h.get("allowlist_sha256") != want:
    print("MISS: handoff allow-list hash differs from the installed allow-list")
PY
    )
    echo "$out"
    n=$(echo "$out" | grep -c '^MISS:')
    fails=$((fails + n))
fi

[ "$fails" = 0 ] && echo "SEED TEST PASSED" || echo "SEED TEST FAILED: $fails missed check(s)"
exit $((fails > 0))
