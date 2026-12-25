#!/bin/bash
# Tests #2268: installer into a temp HOME; units verify; sg wrap present.
# Usage: bash tests/phase5/test_install_phase5_units.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ck() { if eval "$2"; then echo "ok $1"; else echo "FAIL $1"; fail=1; fi; }
export HOME=$T SKIP_SYSTEMCTL=1
bash "$ROOT/modules/phase5/install-phase5-units.sh" >/dev/null
U=$T/.config/systemd/user
ck "no unit files" "! ls $U/*.service $U/*.timer >/dev/null 2>&1"
ck "no phase5 units (clock jobs, #2641)" "! ls $U/phase5-* >/dev/null 2>&1"
ck "no runner" "[ ! -e $U/runner.timer ] && [ ! -e $U/runner.service ]"
E=$T/.config/claude-vps/phase5-shadow.env
for k in HUB_SOCKET ROUTE_HEARTBEAT PLANNER_WOULD_FILE PLANNER_FILED_CMD; do
  ck "env $k" "grep -q '^$k=.' $E"
done
ck "env no placeholder" "! grep -q '%' $E"
echo X=1 > "$E"; bash "$ROOT/modules/phase5/install-phase5-units.sh" >/dev/null
ck "env kept" "[ \"\$(head -1 $E)\" = X=1 ]"
# #3088: missing keys appended once; existing values never changed
ck "missing key added" "[ \$(grep -c '^PHASE5_PR_REPO=' $E) = 1 ]"
ck "commented key added" "grep -q '^# PHASE5_SAMPLE_PCT=' $E"
cp "$E" "$T/before"; bash "$ROOT/modules/phase5/install-phase5-units.sh" >/dev/null
ck "second run adds nothing" "cmp -s $E $T/before"
printf 'PHASE5_PR_REPO=a/b\n' > "$E"; bash "$ROOT/modules/phase5/install-phase5-units.sh" >/dev/null
ck "existing value kept" "[ \$(grep -c '^PHASE5_PR_REPO' $E) = 1 ] && grep -qx 'PHASE5_PR_REPO=a/b' $E"
# every PHASE5_ key read in code is in the template (#3088);
# test-only hooks (tools/phase5-ready, phase5-preflight) are exempt
TPL=$ROOT/modules/phase5/phase5-shadow.env.template
SKIP=" CLOCK_STATE CUTOVER HUB_CMD MIRROR_DEFAULT NOW ROOT SYSTEMCTL "
while read -r k; do
  case "$SKIP" in *" ${k#PHASE5_} "*) continue;; esac
  ck "template has $k" "grep -qE '^(# )?$k=' $TPL"
done < <(grep -rhoIE --exclude-dir=__pycache__ 'PHASE5_[A-Z0-9_]+' \
  "$ROOT/modules/phase5" "$ROOT/tools" | sort -u)
# no timer enabled (#2650): systemctl is a stub that logs
mkdir -p "$T/bin"; printf '#!/bin/sh\necho "$@" >> %s/sc.log\n' "$T" > "$T/bin/systemctl"; chmod +x "$T/bin/systemctl"
rm -f "$E"; PATH=$T/bin:$PATH SKIP_SYSTEMCTL="" bash "$ROOT/modules/phase5/install-phase5-units.sh" >/dev/null
ck "installer enables no timer" "! grep -q 'enable' $T/sc.log 2>/dev/null"
ck "installer starts no unit" "! grep -q 'start\|now' $T/sc.log 2>/dev/null"
exit $fail
