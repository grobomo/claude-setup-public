#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4137: a gsu run returns at once; its audit runs detached.
# Runs the real audit_bg text of the script with a fake slow audit.
S=modules/claude/gsu-run/claude-sudo-window.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
sed -n '/^audit_bg() {/,/^}/p' "$S" > "$T/fn.sh"
[ -s "$T/fn.sh" ] || { echo "FAIL: no audit_bg in $S"; exit 1; }
mkdir "$T/log"
cat > "$T/c.sh" <<EOT
. "$T/fn.sh"; LOGROOT="$T/log"
audit() { sleep 6; echo "audit \$1 \$3" > "$T/log/audit.md"; }
s=\$(date +%s)
audit_bg 20261229-000000 1 test
echo "t=\$((\$(date +%s)-s))"
test -e "$T/log/audit-running" && echo running
EOT
# the pipe must close when the script ends (the caller is not held)
out=$(timeout 30 bash "$T/c.sh" 2>&1)
t=$(echo "$out" | sed -n 's/^t=//p')
[ -n "$t" ] && [ "$t" -lt 5 ] && ok "returns in ${t}s with a 6 s audit" || bad "slow return: $out"
echo "$out" | grep -qx running && ok "audit-running marker set" || bad "no marker"
n=0; while [ ! -e "$T/log/audit.md" ] && [ "$n" -lt 12 ]; do sleep 1; n=$((n + 1)); done
grep -q 'test' "$T/log/audit.md" 2>/dev/null && ok "audit.md appears later" || bad "audit.md missing"
sleep 1
[ ! -e "$T/log/audit-running" ] && ok "marker removed" || bad "marker left"
# every gsu-run exit path uses audit_bg, none calls audit inline
grep -c 'audit_bg "\$ts"' "$S" | grep -qx 3 && ok "3 exit paths use audit_bg" || bad "exit paths"
exit $fail
