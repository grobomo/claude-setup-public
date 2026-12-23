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
mkdir -p "$T/r/tools" "$T/r/modules/a" "$T/root/modules/a"
cp "$X" "$T/r/tools/check-opt-drift"
cd "$T/r" && git init -q . && echo one >modules/a/same && echo two >modules/a/chg && echo three >modules/a/gone
git add . && git -c user.name=t -c user.email=t@t commit -qm x
cp modules/a/same "$T/root/modules/a/same"
echo OTHER >"$T/root/modules/a/chg"
C=$T/r/tools/check-opt-drift
out=$($C --ref HEAD --root "$T/root"); rc=$?
[ "$rc" = 1 ] && ok "exit 1 on drift" || no "exit 1 on drift ($rc)"
echo "$out" | grep -qx "DRIFT modules/a/chg" && ok "DRIFT line" || no "DRIFT line"
echo "$out" | grep -qx "MISSING modules/a/gone" && ok "MISSING line" || no "MISSING line"
echo "$out" | grep -q "same" && no "same file listed" || ok "same file not listed"
echo two >"$T/root/modules/a/chg"; echo three >"$T/root/modules/a/gone"
out=$($C --ref HEAD --root "$T/root"); rc=$?
{ [ "$rc" = 0 ] && [ -z "$out" ]; } && ok "exit 0 when none" || no "exit 0 when none"
$C --ref nope --root "$T/root" 2>/dev/null; [ $? = 2 ] && ok "bad ref exit 2" || no "bad ref exit 2"
exit $fail
