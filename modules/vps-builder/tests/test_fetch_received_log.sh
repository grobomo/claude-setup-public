#!/bin/bash
# Test fetch-received-log.sh with a fake ssh first on PATH (#3709).
# shellcheck disable=SC2317  # helpers are called through ck()
cd "$(dirname "$0")/../../.." || exit 1
S=modules/vps-builder/fetch-received-log.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0

mkdir "$T/bin" "$T/s"
cat > "$T/bin/ssh" <<'FAKE'
#!/bin/bash
echo "$@" >> "$FAKE_ARGV"
[ "${FAKE_RC:-0}" -eq 0 ] || exit "$FAKE_RC"
cat "$FAKE_DATA"
FAKE
chmod +x "$T/bin/ssh"
export FAKE_ARGV="$T/argv" FAKE_DATA="$T/data"
export PATH="$T/bin:$PATH"

# A real 3-line chain, as the runner writes it.
python3 -I - "$T" <<'PY'
import sys, os
sys.path.insert(0, "modules/console-runner")
import console_runner as c
T = sys.argv[1]
got = []
log = c.AuditLog(T + "/s", got.append)
for i in range(3):
    log.add("http://x/", "act%d" % i, "-")
with open(T + "/data", "w") as f:
    f.write("Dec 28 10:00:00 hostA sshd[1]: accepted key\n")
    for ln in got:
        f.write("Dec 28 10:00:01 hostA console-runner: %s\n" % ln)
    f.write("Dec 28 10:00:02 hostB cron[2]: job done\n")
    f.write("Dec 28 10:00:03 hostB CRON[3]: (root) CMD (echo console-runner: x)\n")
PY

ck() { n=$1; shift; if "$@"; then echo "PASS $n"; else echo "FAIL $n"; fail=1; fi; }
none() { for f in $1; do [ -e "$f" ] && return 1; done; return 0; }
only_cr() { awk '$5 != "console-runner:" && $5 !~ /^console-runner\[[0-9]+\]:$/ { bad = 1 } END { exit bad }' "$1"; }
only_cr_iso() { ! grep -q CRON "$1"; }
n_lines() { [ "$(wc -l < "$1")" -eq "$2" ]; }
mode600() { [ "$(stat -c %a "$1")" = 600 ]; }
kept() { [ "$(cat "$1")" = keep ]; }
nocall() { [ ! -s "$FAKE_ARGV" ]; }
says_why() { printf '%s\n' "$msg" | grep -q 'OUT is inside the repo tree'; }
argv_has() { grep -q -- "$1" "$FAKE_ARGV" && grep -q -- "$2" "$FAKE_ARGV"; }
rc_is() { [ "$1" -eq "$2" ]; }
check_ok() { python3 -I modules/console-runner/log_sender.py check --local "$T/s/actions.jsonl" --received "$1" >/dev/null; }
R=/var/log/remote/hostA/syslog.log
out=$("$S" USER@LOG-HOST "$R" "$T/out"); rc=$?
ck "first: exit 0" rc_is $rc 0
ck "first: count line" [ "$out" = "fetched 3 console-runner lines" ]
ck "OUT has 3 lines" n_lines "$T/out" 3
ck "OUT holds only console-runner lines" only_cr "$T/out"
ck "OUT mode 0600" mode600 "$T/out"
ck "ssh argv has target and file" argv_has USER@LOG-HOST "$R"
ck "log_sender check exits 0" check_ok "$T/out"
ck "no temp files left" none "$T/out.*"

: > "$FAKE_ARGV"
for bad in /etc/passwd /var/log/remote/../../etc/passwd "/var/log/remote/a b"; do
    "$S" USER@LOG-HOST "$bad" "$T/o2" 2>/dev/null; rc=$?
    ck "bad path '$bad' exits 2" rc_is $rc 2
    ck "bad path '$bad' writes nothing" none "$T/o2*"
done
"$S" -oProxyCommand=x "$R" "$T/o2" 2>/dev/null; rc=$?
ck "dash target exits 2" rc_is $rc 2
ck "ssh never called on bad input" nocall

echo keep > "$T/exist"
"$S" USER@LOG-HOST "$R" "$T/exist" 2>/dev/null; rc=$?
ck "existing OUT exits 2" rc_is $rc 2
ck "existing OUT untouched" kept "$T/exist"
ln -s "$T/victim" "$T/link"
"$S" USER@LOG-HOST "$R" "$T/link" 2>/dev/null; rc=$?
ck "symlink OUT exits 2" rc_is $rc 2
ck "symlink OUT writes nothing" none "$T/victim*"
ck "ssh not called for OUT errors" nocall

# OUT inside the repo tree (#3883): plain path, then via a symlinked dir.
: > "$FAKE_ARGV"
msg=$("$S" USER@LOG-HOST "$R" "$PWD/inrepo-fetch.out" 2>&1); rc=$?
ck "in-repo OUT exits 2" rc_is $rc 2
ck "in-repo OUT says why" says_why
ck "in-repo OUT writes nothing" none "$PWD/inrepo-fetch.out*"
ck "in-repo OUT never calls ssh" nocall
ln -s "$PWD" "$T/repolink"
msg=$("$S" USER@LOG-HOST "$R" "$T/repolink/inrepo-fetch.out" 2>&1); rc=$?
ck "symlinked-dir OUT exits 2" rc_is $rc 2
ck "symlinked-dir OUT says why" says_why
ck "symlinked-dir OUT writes nothing" none "$PWD/inrepo-fetch.out*"
ck "symlinked-dir OUT never calls ssh" nocall
out=$("$S" USER@LOG-HOST "$R" "$T/outside.out"); rc=$?
ck "outside-repo OUT still works" rc_is $rc 0
ck "outside-repo OUT written" n_lines "$T/outside.out" 3
: > "$FAKE_ARGV"

FAKE_RC=255 "$S" USER@LOG-HOST "$R" "$T/o3" 2>/dev/null; rc=$?
ck "ssh 255 exits 1" rc_is $rc 1
ck "ssh 255 leaves no OUT" none "$T/o3*"
echo "other line" > "$FAKE_DATA"
"$S" USER@LOG-HOST "$R" "$T/o4" 2>/dev/null; rc=$?
ck "no console-runner lines exits 1" rc_is $rc 1
ck "no console-runner lines leaves no OUT" none "$T/o4*"
# Tag rule (#3921): only another tag holds 'console-runner: ' -> exit 1.
printf '%s\n' 'Dec 28 10:00:03 hostB CRON[3]: (root) CMD (echo console-runner: x)' \
    'Dec 28 10:00:04 hostB logger: console-runner: y' > "$FAKE_DATA"
"$S" USER@LOG-HOST "$R" "$T/o5" 2>/dev/null; rc=$?
ck "other-tag-only exits 1" rc_is $rc 1
ck "other-tag-only leaves no OUT" none "$T/o5*"
# A console-runner[PID] tag is kept.
printf '%s\n' 'Dec 28 10:00:01 hostA console-runner[42]: {"a":1}' \
    'Dec 28 10:00:03 hostB CRON[3]: console-runner: x' \
    '2026-12-28T10:00:05+00:00 hostC console-runner: iso' > "$FAKE_DATA"
out=$("$S" USER@LOG-HOST "$R" "$T/o6"); rc=$?
ck "pid tag exits 0" rc_is $rc 0
ck "pid tag: 2 kept (pid + iso)" n_lines "$T/o6" 2
ck "pid tag: count line" [ "$out" = "fetched 2 console-runner lines" ]
ck "pid tag: only tag lines" only_cr_iso "$T/o6"
exit $fail
