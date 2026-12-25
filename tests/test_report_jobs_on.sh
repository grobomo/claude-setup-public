#!/bin/bash
# Test (#2854): retire loop turns a folded job on; check reports off jobs.
D=$(cd "$(dirname "$0")/.." && pwd)
C=$D/modules/claude/continuous-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fail=1; fi; }
mkdir -p "$T/bin" "$T/h" "$T/r"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/systemctl"; chmod +x "$T/bin/systemctl"
echo 'claude-usage-report weekly-report.timer 1948' >"$T/r/a"
echo 'other-unit cleanups.timer 1' >"$T/r/b"
sed -n '/^  cat "\$HERE"\/retired-units.d/,/^  done/p' "$C/install-continuous-work.sh" \
  | sed "s#\"\$HERE\"/retired-units.d#$T/r#" >"$T/loop.sh"
ok "loop found in installer" '[ -s "$T/loop.sh" ]'
HOME=$T/h PATH=$T/bin:$PATH HERE=$C U=$T/h/u sh "$T/loop.sh" >/dev/null 2>&1
ON=$T/h/.config/claude-setup/weekly-report.d
ok "enable file left in place" '[ -e "$ON/claude-usage-report" ]'
ok "unfolded unit gets none" '[ ! -e "$ON/other-unit" ]'
K=$D/modules/monitoring/health-checks/checks/check-report-jobs-on.sh
ok "check passes with file" 'RETIRED_DIR=$T/r ON_DIR=$ON sh $K >/dev/null'
rm -f "$ON/claude-usage-report"
out=$(RETIRED_DIR=$T/r ON_DIR=$ON sh "$K"); rc=$?
if [ "$rc" = 1 ] && echo "$out" | grep -q claude-usage-report; then echo "ok: check fails naming job"; else echo "FAIL: check fails naming job"; fail=1; fi
ok "check in checks.conf" 'grep -q "^report-jobs-on .*check-report-jobs-on.sh" $D/modules/monitoring/health-checks/checks.conf'
exit $fail
