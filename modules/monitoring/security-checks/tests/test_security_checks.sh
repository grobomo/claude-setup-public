#!/bin/bash
# Test the folded security checks (#1863): one lock, OnFailure= on the
# folded unit, jobs in order, a hard failure does not stop later jobs.
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/run-security-checks.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
export SEC_STATE=$T/st0
t "service has OnFailure=" 'grep -q "^OnFailure=security-checks-failed.service" "$D/security-checks.service"'
t "failed unit exists" 'grep -q "^ExecStart=" "$D/security-checks-failed.service"'
t "exactly one flock in runner" '[ "$(grep -c "flock -n" "$R")" = 1 ]'
t "service runs exactly one ExecStart" '[ "$(grep -c "^ExecStart=" "$D/security-checks.service")" = 1 ]'
t "timer is daily" 'grep -q "^OnCalendar=daily" "$D/security-checks.timer"'
t "no old fold timer files left" '! ls "$D"/../../security/cloud-cert/*.timer "$D"/../repo-fingerprints/*.timer "$D"/../token-inventory/*.timer "$D"/../leak-scan/*.timer 2>/dev/null | grep -q .'
t "runner lists the jobs in order, renew-server-cert last (#1948)" '[ "$(grep -o "check-cloud-cert-expiry.sh\|check-repo-fingerprints.py\|check-token-inventory.py\|scan-all-repos-for-leaks.py\|renew-server-cert.sh" "$R" | tr "\n" " ")" = "check-cloud-cert-expiry.sh check-repo-fingerprints.py check-token-inventory.py scan-all-repos-for-leaks.py renew-server-cert.sh " ]'
# behaviour with fake jobs
printf 'a\techo a >>%s/log; exit 1\nb\techo b >>%s/log; exit 2\nc\techo c >>%s/log\n' "$T" "$T" "$T" >"$T/jobs"
SEC_LOCK=$T/lock SEC_JOBS=$T/jobs "$R" >/dev/null 2>"$T/err"; rc=$?
: "$rc"
t "hard failure: all jobs ran in order" '[ "$(tr "\n" " " <"$T/log")" = "a b c " ]'
t "hard failure: exit 1 so OnFailure fires" '[ $rc = 1 ]'
t "failed job is named" 'grep -q "b failed" "$T/err"'
printf 'a\techo a; exit 1\nc\ttrue\n' >"$T/jobs2"
SEC_LOCK=$T/lock SEC_JOBS=$T/jobs2 "$R" >/dev/null 2>&1
t "exit 1 of a job alone is success" '[ $? = 0 ]'
# second run while the lock is held is skipped
: >"$T/log"
printf 'a\techo a >>%s/log\n' "$T" >"$T/jobs3"
( exec 8>"$T/lock"; flock -n 8; SEC_LOCK=$T/lock SEC_JOBS=$T/jobs3 "$R" >"$T/out" 2>&1; echo $? >"$T/rc" )
t "held lock: skipped, exit 0, no job ran" '[ "$(cat "$T/rc")" = 0 ] && [ ! -s "$T/log" ] && grep -q skipping "$T/out"'
# one missing env file: that job is skipped, the others still run
: >"$T/log"
printf 'a\techo a >>%s/log\t%s/missing.env\nb\techo b >>%s/log\t%s/here.env\nc\techo c >>%s/log\n' "$T" "$T" "$T" "$T" "$T" >"$T/jobs4"
: >"$T/here.env"
SEC_LOCK=$T/lock SEC_JOBS=$T/jobs4 "$R" >"$T/out" 2>&1; rc=$?
t "missing env file: job skipped, others ran, exit 0" '[ $rc = 0 ] && [ "$(tr "\n" " " <"$T/log")" = "b c " ] && grep -q "a not installed" "$T/out"'
t "service has no EnvironmentFile or job-only Environment (#1885)" '! grep -q "^EnvironmentFile=\|^Environment=CLAUDE_BIN\|^Environment=GITLEAKS" "$D/security-checks.service"'
# per-job env files (#1885): each job sees only its own file
printf '# c\nREPO_OWNER=alice\nONLY_A="two words"\n; x\nQ='"'"'sq'"'"'\nEVIL=$(touch %s/pwned)\n' "$T" >"$T/a.env"
printf 'REPO_OWNER=bob\n' >"$T/b.env"
printf 'a\techo "a:$REPO_OWNER:$ONLY_A:$Q:$EVIL" >>%s/e\t%s/a.env\nb\techo "b:$REPO_OWNER:${ONLY_A:-unset}" >>%s/e\t%s/b.env\nc\techo "c:${REPO_OWNER:-unset}:${ONLY_A:-unset}" >>%s/e\n' "$T" "$T" "$T" "$T" "$T" >"$T/jobs5"
SEC_LOCK=$T/lock SEC_JOBS=$T/jobs5 "$R" >/dev/null 2>&1
t "each job sees only its own REPO_OWNER" 'grep -q "^a:alice:two words:sq:" "$T/e" && grep -q "^b:bob:unset$" "$T/e" && grep -q "^c:unset:unset$" "$T/e"'
t "env file is parsed, not sourced" '[ ! -e "$T/pwned" ] && grep -q "^a:alice:two words:sq:\$(touch" "$T/e"'
# real jobs: CLAUDE_BIN unset, a fake claude on PATH is found by both
mkdir -p "$T/bin" "$T/h/.config/claude-setup"
printf '#!/bin/sh\necho fake\n' >"$T/bin/claude"; chmod +x "$T/bin/claude"
t "token-inventory finds claude on PATH" 'PATH=$T/bin:$PATH python3 -I -c "
import importlib.util as u,sys
s=u.spec_from_file_location(\"m\",\"$D/../token-inventory/check-token-inventory.py\");m=u.module_from_spec(s);s.loader.exec_module(m)
sys.exit(0 if m.CLAUDE==\"$T/bin/claude\" else 1)"'
t "leak-scan finds claude on PATH" 'env -u CLAUDE_BIN PATH=$T/bin:$PATH python3 -I -c "
import importlib.util as u,sys
s=u.spec_from_file_location(\"m\",\"$D/../leak-scan/scan-all-repos-for-leaks.py\");m=u.module_from_spec(s);s.loader.exec_module(m)
import shutil
sys.exit(0 if shutil.which(m.CLAUDE)==\"$T/bin/claude\" else 1)"'
t "no hard-coded .local/bin/claude in jobs" '! grep -q "local/bin/claude" "$D/security-checks.service" "$D/../leak-scan/scan-all-repos-for-leaks.py" "$D/../token-inventory/check-token-inventory.py"'
# every_s cadence (#1948): a job with a 4th column runs only when its last success is old
printf 'slow\techo slow >>%s/slowlog\t-\t100000\n' "$T" >"$T/jobs6"
SEC_LOCK=$T/lock SEC_STATE=$T/st SEC_JOBS=$T/jobs6 "$R" >/dev/null 2>&1
SEC_LOCK=$T/lock SEC_STATE=$T/st SEC_JOBS=$T/jobs6 "$R" >/dev/null 2>&1
t "cadence: second run inside the window skips the job" '[ "$(wc -l <"$T/slowlog")" = 1 ]'
echo 1 >"$T/st/slow.ok"
SEC_LOCK=$T/lock SEC_STATE=$T/st SEC_JOBS=$T/jobs6 "$R" >/dev/null 2>&1
t "cadence: an old stamp runs the job again" '[ "$(wc -l <"$T/slowlog")" = 2 ]'

exit $fail
