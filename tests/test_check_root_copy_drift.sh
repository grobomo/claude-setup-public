#!/bin/bash
# check-root-copy-drift + its clock job (#2950): temp repo, temp
# installed dir, fake master-log command.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
C=$R/modules/monitoring/root-copy-drift/check-root-copy-drift
J=$R/modules/clock/user-jobs.d/root-copy-drift
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
G="git -C $T/repo -c user.name=t -c user.email=t@x"
mkdir -p "$T/repo/tools" "$T/repo/modules/a" "$T/inst/tools" "$T/inst/modules/a" "$T/units"
git -C "$T/repo" init -q
echo one > "$T/repo/tools/t"; echo two > "$T/repo/modules/a/x.py"
echo unit > "$T/repo/modules/a/u.service"
$G add -A; $G commit -qm c; $G update-ref refs/heads/ref HEAD
cp "$T/repo/tools/t" "$T/inst/tools/t"; cp "$T/repo/modules/a/x.py" "$T/inst/modules/a/"
cp "$T/repo/modules/a/u.service" "$T/units/"
echo extra > "$T/inst/only-root"
export REPO=$T/repo REF=ref INSTALLED_DIR=$T/inst UNIT_DIR=$T/units IGNORE_FILE=$T/none
out=$(bash "$C"); rc=$?
chk "equal: exit 0" '[ $rc = 0 ]'
chk "equal: count 0" '[ "$out" = "0 file(s) lag" ]'
echo changed > "$T/inst/modules/a/x.py"
out=$(bash "$C"); rc=$?
chk "changed file: exit 2" '[ $rc = 2 ]'
chk "names the file" 'echo "$out" | grep -qx "LAG modules/a/x.py"'
chk "counts 1" 'echo "$out" | grep -qx "1 file(s) lag"'
echo old > "$T/units/u.service"
out=$(bash "$C"); rc=$?
chk "unit lag named" 'echo "$out" | grep -qx "LAG u.service"'
echo "u.service" > "$T/ign"; out=$(IGNORE_FILE=$T/ign bash "$C")
chk "ignore list skips" '! echo "$out" | grep -q u.service'
REF=nope bash "$C" 2>/dev/null; chk "bad ref: exit 1" '[ $? = 1 ]'
printf '#!/bin/sh\necho "$@" > %s/args\n' "$T" > "$T/ml"; chmod +x "$T/ml"
MASTER_LOG_CMD=$T/ml bash "$J"
chk "job: log line names file, level 2" 'grep -q "resources root.drift 2 .*modules/a/x.py" "$T/args"'
cp "$T/repo/modules/a/x.py" "$T/inst/modules/a/x.py"; cp "$T/repo/modules/a/u.service" "$T/units/"
rm -f "$T/args"; MASTER_LOG_CMD=$T/ml bash "$J"
chk "job: no drift, no line" '[ ! -e "$T/args" ]'
exit $fail
