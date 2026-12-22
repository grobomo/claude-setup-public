#!/usr/bin/env bash
# #2007: workers must not be told (or allowed) to push with
# --no-verify; a lock wait is logged to size the hook wait.
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; fail=$((fail+1)); }
P=tools/route-start
if grep -qF 'Never --no-verify: a long lock wait is not a reason' "$P"
then ok "prompt bans --no-verify for a lock wait"
else no "prompt lacks the --no-verify ban"; fi
# no prompt line may suggest using it (only "never"/"not" lines)
if grep -n -- '--no-verify' "$P" | grep -viE 'never|not a reason' | grep -q .
then no "prompt suggests --no-verify"; else ok "prompt never suggests --no-verify"; fi
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
L=$d/lock; W=$d/waits
exec 9>"$L"; flock 9
python3 -I - "$L" "$W" <<'PY'
import importlib.machinery as m, importlib.util as u, os, sys
os.environ.update(RUN_LOCAL_TESTS_LOCK=sys.argv[1], RUN_LOCAL_TESTS_WAIT="2", RUN_LOCAL_TESTS_WAIT_LOG=sys.argv[2])
l = m.SourceFileLoader("r", "tools/run-local-tests"); mod = u.module_from_spec(u.spec_from_loader("r", l)); l.exec_module(mod)
mod.take_lock()
PY
if grep -q 'wait=2s gave-up' "$W"
then ok "lock wait is logged"; else no "lock wait not logged"; fi
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
