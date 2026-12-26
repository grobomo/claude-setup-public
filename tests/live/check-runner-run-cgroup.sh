#!/bin/bash
# check-runner-run-cgroup.sh (card MK, part of #1728): does a
# worker run started by as-worker (sudo -> PAM -> pam_systemd)
# stay inside the runner unit's cgroup, so MemoryMax bounds it?
# Decision 0229 assumes yes. Must run as root FROM A SYSTEM UNIT
# (it starts one): a run from a login reuses that login's
# session, so it proves nothing. Installs and changes nothing.
#   bash tests/live/check-runner-run-cgroup.sh MANAGER WORKER
#   ... --dry-run   only print the systemd-run command
# Exit: 0 ok, 1 FAIL (run left the unit cgroup), 2 inconclusive
# or needs root or usage.
# Env: CGROUP_MEM (1G), CGROUP_AS_WORKER (this repo's
# tools/as-worker), CGROUP_CHECK_TEST=1 (test mode, non-root only:
# keeps PATH, skips the root check; lesson 2782).
set -u
if [ "${CGROUP_CHECK_TEST:-}" = 1 ] && [ "$(id -u)" != 0 ]; then
    test_mode=1
else
    test_mode=0
    PATH=/usr/bin:/usr/sbin:/bin:/sbin
fi
dry=0
args=()
for a in "$@"; do
    case $a in --dry-run) dry=1 ;; *) args+=("$a") ;; esac
done
[ ${#args[@]} = 2 ] || {
    echo "usage: check-runner-run-cgroup.sh MANAGER WORKER [--dry-run]" >&2
    exit 2
}
manager=${args[0]} worker=${args[1]}
here=$(cd "$(dirname "$0")/../.." && pwd)
asw=${CGROUP_AS_WORKER:-$here/tools/as-worker}
mem=${CGROUP_MEM:-1G}
home=$(getent passwd "$manager" | cut -d: -f6)
# shellcheck disable=SC2016  # expanded inside the unit
body='echo "unit-cg:$(head -n1 /proc/self/cgroup)"
echo "run-cg:$("$1" "$2" cgroup-check /bin/cat /proc/self/cgroup 2>&1 | head -n1)"'
cmd=(systemd-run --quiet --wait --collect --pipe -p "User=$manager"
     -p "MemoryMax=$mem" -E "HOME=$home" -- /bin/bash -c "$body"
     check "$asw" "$worker")
if [ $dry = 1 ]; then printf '%q ' "${cmd[@]}"; echo; exit 0; fi
if [ $test_mode = 0 ] && [ "$(id -u)" != 0 ]; then
    echo "needs root (run from the gsu steps)"; exit 2
fi
[ -n "$home" ] || { echo "inconclusive: no passwd entry for $manager"; exit 2; }
out=$("${cmd[@]}" 2>&1)
unit=$(printf '%s\n' "$out" | sed -n 's/^unit-cg:0::*//p' | head -n1)
run=$(printf '%s\n' "$out" | sed -n 's/^run-cg://p' | head -n1)
echo "unit: $unit"
echo "run: $run"
case $run in
    '') echo "inconclusive: empty run line"; exit 2 ;;
    *sudo:*|*password*|*'not allowed'*)
        echo "inconclusive: sudo refused: $run"; exit 2 ;;
esac
run=${run#0::}
[ -n "$unit" ] || { echo "inconclusive: empty unit line"; exit 2; }
if [ "$run" = "$unit" ] || [ "${run#"$unit"/}" != "$run" ]; then
    echo "ok: run stays in the unit cgroup"; exit 0
fi
echo "FAIL: the run left the unit cgroup, MemoryMax does not bound it"
exit 1
