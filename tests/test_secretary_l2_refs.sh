#!/bin/bash
# Test (#3447): refs of "N new issue" lines are not lost when the L2 unit is
# active or does not start; the next free tick triages them.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
W=$R/modules/claude/continuous-work/run-secretary.sh
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# collect/relay and L1 stubs are Python: the wrapper runs them with python3 -I
sec() { printf 'import sys\nprint(sys.argv[1] == "collect" and "%s" or "relay: sent 0, failed 0")\n' "$1" > "$T/sec"; }
sec "o/r: queued 2 (#7 new issue, #9 new issue)"
printf 'import sys\nsys.exit(1 if sys.argv[1] == "capped" else 0)\n' > "$T/l1"
printf '#!/bin/sh\n[ -e "%s/active" ]\n' "$T" > "$T/systemctl"
printf '#!/bin/sh\n[ -e "%s/nostart" ] && exit 1\necho "$*" >> "%s/starts"\n' "$T" "$T" > "$T/systemd-run"
chmod +x "$T/systemctl" "$T/systemd-run"
run() { env SECRETARY="$T/sec" L1="$T/l1" BOARD= STATE_DIR="$T/st" LOG="$T/log" \
  SYSTEMCTL="$T/systemctl" SYSTEMD_RUN="$T/systemd-run" RETRY_SLEEP=0 sh "$W" >/dev/null 2>&1; }
mkdir -p "$T/st"
touch "$T/active"; run
grep -qx 'o/r#7' "$T/st/l2-refs-pending" && grep -qx 'o/r#9' "$T/st/l2-refs-pending" \
  && [ ! -e "$T/starts" ] && ok "unit active: refs saved, nothing started" || no "active: refs not saved"
sec "o/r: queued 0"
rm "$T/active"; run
grep -q 'o/r#7' "$T/starts" 2>/dev/null && grep -q 'o/r#9' "$T/starts" && [ ! -e "$T/st/l2-refs-pending" ] \
  && ok "next free tick starts L2 with the saved refs, file cleared" || no "saved refs not triaged"
rm -f "$T/starts"; sec "o/r: queued 1 (#11 new issue)"
touch "$T/nostart"; run
grep -qx 'o/r#11' "$T/st/l2-refs-pending" && ok "start failure: refs saved" || no "start failure: refs lost"
rm "$T/nostart"; sec "o/r: queued 0"; run
grep -q 'o/r#11' "$T/starts" && ok "retried after failed start" || no "not retried"
[ "$fail" = 0 ]
