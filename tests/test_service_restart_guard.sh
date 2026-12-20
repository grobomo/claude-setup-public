#!/usr/bin/env bash
# Every long-running service (not Type=oneshot) in modules/
# must heal itself and stop a restart loop (#245 step 2):
#   Restart=always (not on-failure: SIGTERM is a clean exit, so
#   on-failure never restarts it, #1615), StartLimitBurst=,
#   StartLimitIntervalSec=
# Source: systemd.service(5) Restart= table; systemd.unit(5) StartLimitIntervalSec=, StartLimitBurst=;
#         systemd.service(5) Restart=.
# Usage: test_service_restart_guard.sh [ROOT]  (default: repo root)
set -u
root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
fail=0
n=0
while IFS= read -r f; do
  grep -q '^Type=oneshot' "$f" && continue
  n=$((n + 1))
  for k in '^Restart=always' '^StartLimitBurst=' \
           '^StartLimitIntervalSec='; do
    if ! grep -q "$k" "$f"; then
      echo "FAIL ${f#"$root"/}: missing ${k#^}"
      fail=1
    fi
  done
done < <(find "$root/modules" -name '*.service' | sort)
if [ "$n" -eq 0 ]; then
  echo "FAIL: no long-running services found"
  exit 1
fi
[ "$fail" -eq 0 ] && echo "ok: $n long-running service(s) guarded"
exit "$fail"
