#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4491: when the guide's 5b box fails in a box test, the test must
# print "FAIL 5b box" and the last lines of the box output (was
# hidden by >/dev/null, so a CI failure had no cause). A fake
# podman: every command works, but the 5b box prints a marker and
# exits 1.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
cat > "$W/podman" <<'FAKE'
#!/bin/sh
case $1 in
  info|run|cp|rm) exit 0;;
  exec) case "$*" in
    *"is-system-running"*) echo running; exit 0;;
    *"rhel-system-roles"*) echo "MARKER-5B-OUT"; exit 1;;
    *"bash -s snap"*) echo "home x"; exit 0;;
    *) exit 0;; esac;;
esac
exit 0
FAKE
chmod +x "$W/podman"
bad=0
for t in test_set_up_new_vps_dry_run_all test_quickstart_step10_leftovers test_set_up_new_vps_real_run; do
  out=$(PATH="$W:$PATH" timeout 120 bash "$D/tests/$t.sh" 2>&1)
  case $out in *"FAIL 5b box"*) ;; *) echo "FAIL $t: no 'FAIL 5b box'"; echo "$out" | tail -5; bad=1; continue;; esac
  case $out in *"out: MARKER-5B-OUT"*) ;; *) echo "FAIL $t: 5b output not printed"; bad=1;; esac
done
[ $bad = 0 ] && echo ok
exit $bad
