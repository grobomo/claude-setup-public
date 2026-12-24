#!/bin/bash
# Test (#2571): the sudo-audit poster retry runs as a
# clock user job; the installer writes no timer; the
# old timer is retired but the .service (path unit) stays.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d
C=$R/modules/claude/continuous-work
G=$R/modules/claude/gsu-run
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J/claude-sudo-audit-post" ] && ok "job executable" || no "job missing or not executable"
bash -n "$J/claude-sudo-audit-post" && ok "job syntax" || no "job syntax"
sed -n 2p "$J/claude-sudo-audit-post" | grep -q '^# Clock user job (#' \
  && ok "line 2 header" || no "line 2 header"
grep -q 'post-sudo-audits-to-github.sh' "$J/claude-sudo-audit-post" \
  && ok "job runs poster" || no "job does not run the poster"
if python3 -I - "$J/claude-sudo-audit-post.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] >= 4, m   # no faster than the old hourly timer
assert m["timeout"] > 0 and "at" not in m, m
PY
then ok "manifest every>=4 (hourly)"; else no "manifest missing or wrong"; fi
grep -qx 'claude-sudo-audit-post cleanups.timer 2571' "$C/retired-units.d/claude-sudo-audit-post" \
  && ok "retired" || no "not in retired-units.d"
grep -q 'OnCalendar\|\.timer" <<' "$G/install-sudo-audit-github-record.sh" \
  && no "installer still writes a timer" || ok "installer writes no timer"
# the job runs retire then post (stub scripts in a copy of the tree)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/modules/clock/user-jobs.d" "$T/modules/claude/gsu-run"
cp "$J/claude-sudo-audit-post" "$T/modules/clock/user-jobs.d/"
for s in retire-ran-sudo-plans post-sudo-audits-to-github; do
  printf '#!/bin/sh\necho %s >> "%s/calls"\n' "$s" "$T" > "$T/modules/claude/gsu-run/$s.sh"
done
"$T/modules/clock/user-jobs.d/claude-sudo-audit-post" >/dev/null 2>&1
[ "$(tr '\n' ' ' < "$T/calls" 2>/dev/null)" = "retire-ran-sudo-plans post-sudo-audits-to-github " ] \
  && ok "job runs retire then post" || no "job call order wrong"
# retire keeps the .service when a .path exists
grep -q 'a unit with a .path still needs its .service' "$C/install-continuous-work.sh" \
  && grep -q 'a unit with a .path still needs its .service' "$C/install-worker-user-units.sh" \
  && ok "retire loops keep the .service of a path unit" || no "retire loops would delete the .service"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
