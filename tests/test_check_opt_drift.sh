#!/bin/bash
# Tests for tools/check-opt-drift (#2363). Run: bash tests/test_check_opt_drift.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
X=${DRIFT:-$D/tools/check-opt-drift}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
# Fixture repo with the tool copied in, so the ref is local.
mkdir -p "$T/r/tools" "$T/r/tests" "$T/r/modules/a" "$T/r/modules/b" "$T/root/modules/a" "$T/root/tools" "$T/root/tests"
cp "$X" "$T/r/tools/check-opt-drift"
cd "$T/r" && git init -q . && echo one >modules/a/same && echo two >modules/a/chg && echo three >modules/a/gone; echo b >modules/b/f; echo t >tools/t; echo u >tests/u
git add . && git -c user.name=t -c user.email=t@t commit -qm x
cp modules/a/same "$T/root/modules/a/same"
cp tools/t "$T/root/tools/t"; echo OTHER >"$T/root/tests/u"; echo x >"$T/root/tools/extra"
echo OTHER >"$T/root/modules/a/chg"
C=$T/r/tools/check-opt-drift
out=$($C --ref HEAD --root "$T/root"); rc=$?
[ "$rc" = 1 ] && ok "exit 1 on drift" || no "exit 1 on drift ($rc)"
echo "$out" | grep -qx "DRIFT modules/a/chg" && ok "DRIFT line" || no "DRIFT line"
echo "$out" | grep -qx "MISSING modules/a/gone" && ok "MISSING line" || no "MISSING line"
echo "$out" | grep -q "same" && no "same file listed" || ok "same file not listed"
echo "$out" | grep -qx "DRIFT tests/u" && ok "tests DRIFT" || no "tests DRIFT"
echo "$out" | grep -qx "EXTRA tools/extra" && ok "EXTRA line" || no "EXTRA line"
echo "$out" | grep -q "tools/t$" && no "same tool listed" || ok "same tool not listed"
echo "$out" | grep -q "modules/b" && no "undeployed module listed" || ok "undeployed module hidden"
echo "$out" | grep -qx "skipped 1 module dirs not under ROOT (--all lists them)" && ok "skip line" || no "skip line"
all=$($C --all --ref HEAD --root "$T/root"); rc=$?
echo "$all" | grep -qx "MISSING modules/b/f" && ok "--all lists b" || no "--all lists b"
echo "$all" | grep -q "skipped\|EXTRA\|tests/" && no "--all extra output" || ok "--all old output"
[ "$rc" = 1 ] && ok "--all exit 1" || no "--all exit 1"
echo two >"$T/root/modules/a/chg"; echo OTHER >>"$T/root/tests/u"; rm "$T/root/tools/extra"; echo u >"$T/root/tests/u"; echo three >"$T/root/modules/a/gone"
out=$($C --ref HEAD --root "$T/root"); rc=$?
{ [ "$rc" = 0 ] && [ "$out" = "skipped 1 module dirs not under ROOT (--all lists them)" ]; } && ok "exit 0 when none" || no "exit 0 when none"
$C --bogus 2>/dev/null; [ $? = 2 ] && ok "bad flag exit 2" || no "bad flag exit 2"
$C --ref nope --root "$T/root" 2>/dev/null; [ $? = 2 ] && ok "bad ref exit 2" || no "bad ref exit 2"
exit $fail
