#!/bin/bash
# run-pain-scenarios-worker.sh (#1980, part of #1728): run all pain scenarios
# (tests/harness/scenarios/pain-*) from a worker account.
#   tests/live/run-pain-scenarios-worker.sh [--wrong-owner KIND] [--target stub|hub]
# Uses podman (run-scenario --container) when podman is installed, else runs
# host-direct on the stub hub. Prints "ok NAME Ns" or "FAIL NAME Ns" per scenario,
# then "N scenarios: P ok, F FAIL". Exit 0 only if exactly as many ran as the catalog has RCAs and all are ok;
# a skip (exit 77) counts as FAIL: a skipped scenario proves nothing.
#   --wrong-owner KIND  proof of the check: runs on a temp copy of modules/pain whose
#                       catalog gives KIND the owner "nobody"; only that RCA must fail.
# Env: PAIN_SCENARIOS_WANT (default: the number of RCAs in
# modules/pain/rcas.d, #2037), PAIN_RCA_SIGNALS (catalog path), HARNESS_SCENARIOS_DIR
# (the test uses the last two).
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
dir=${HARNESS_SCENARIOS_DIR:-$repo/tests/harness/scenarios}
runner=${HARNESS_RUN_SCENARIO:-$repo/tests/harness/run-scenario}
signals=${PAIN_RCA_SIGNALS:-}
want=${PAIN_SCENARIOS_WANT:-}
if [ -z "$want" ]; then
    if [ -z "$signals" ]; then
        want=$(ls "$repo"/modules/pain/rcas.d/[0-9][0-9][0-9][0-9].json 2>/dev/null | wc -l)
        [ "$want" -gt 0 ] || { echo "FAIL: no RCA files in modules/pain/rcas.d" >&2; exit 2; }
    else
        want=$(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["rcas"]))' "$signals" 2>/dev/null) \
            || { echo "FAIL: cannot count the RCAs in $signals" >&2; exit 2; }
    fi
fi
kind='' opts=()
while [ $# -gt 0 ]; do
    case $1 in
        --wrong-owner) kind=${2:?usage: --wrong-owner KIND}; shift 2 ;;
        --target) opts+=(--target "${2:?usage: --target stub|hub}"); shift 2 ;;
        *) echo "usage: run-pain-scenarios-worker.sh [--wrong-owner KIND] [--target stub|hub]" >&2; exit 2 ;;
    esac
done
if command -v podman >/dev/null 2>&1; then
    opts+=(--container); echo "mode: podman"
else
    echo "mode: host-direct on the stub (no podman)"
fi
if [ -n "$kind" ]; then
    tmp=$(mktemp -d) || exit 1
    trap 'rm -rf "$tmp"' EXIT
    cp -r "$repo/modules/pain" "$tmp/pain" && rm -rf "$tmp/pain/__pycache__"
    mkdir "$tmp/hub" && cp "$repo/modules/hub/client_env.py" "$tmp/hub/"  # responder needs it (#1992)
    python3 -I - "$tmp/pain/catalog.json" "$kind" <<'PY' || { echo "FAIL: no kind '$kind' in the catalog" >&2; exit 2; }
import json, sys
p, k = sys.argv[1:3]
c = json.load(open(p))
c["kinds"][k]["owner"] = "nobody"
json.dump(c, open(p, "w"))
PY
    export PAIN_MODULE_DIR=$tmp/pain
    echo "mutation: owner of kind $kind is 'nobody'"
fi
ok=0 bad=0
for d in "$dir"/pain-*/; do
    [ -d "$d" ] || continue
    name=$(basename "$d")
    t0=$SECONDS
    out=$("$runner" "${opts[@]}" "$name" 2>&1); rc=$?
    secs=$((SECONDS - t0))
    if [ "$rc" = 0 ]; then
        echo "ok $name ${secs}s"; ok=$((ok + 1))
    else
        echo "FAIL $name ${secs}s (exit $rc)"; bad=$((bad + 1))
        printf '%s\n' "$out" | tail -5 | sed 's/^/    /'
    fi
done
total=$((ok + bad))
echo "$total scenarios: $ok ok, $bad FAIL"
if [ "$total" != "$want" ]; then echo "FAIL: found $total pain scenarios, wanted $want"; exit 1; fi
[ "$bad" = 0 ]
