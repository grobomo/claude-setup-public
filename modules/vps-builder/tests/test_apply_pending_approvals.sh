#!/bin/sh
# Tests the batch approval queue (#453): the request validator and
# the shape of the workflows (no network). Run:
#   sh modules/vps-builder/tests/test_apply_pending_approvals.sh
# shellcheck disable=SC2015  # ok/bad always return 0
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
V="$HERE/validate-approval-requests.py"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }

# check NAME EXPECTED_RC JSON  -> runs the validator on JSON
check() {
    printf '%s' "$3" > "$T/in.json"
    python3 -I "$V" "$T/in.json" > "$T/out" 2> "$T/err"
    rc=$?
    [ "$rc" = "$2" ] && ok || bad "$1: rc=$rc want $2: $(cat "$T/err")"
}

D1='{"kind":"deploy-fleet","tags":"claude_ro","limit":"h1,h2","apply":false}'
D2='{"kind":"deploy-fleet","tags":"log_forward"}'
S1='{"kind":"sign-log-cert","name":"host-a","csr_b64":"QUJD"}'

# 1. Two requests give two list entries (2 jobs).
check "two deploys" 0 "[$D1,$D2]"
[ "$(grep '^deploy=' "$T/out" | grep -o '"tags"' | wc -l)" = 2 ] &&
    ok || bad "want 2 deploy entries: $(cat "$T/out")"
grep -q '^sign=\[\]$' "$T/out" && ok || bad "sign should be empty"
# Defaults filled in, so the matrix always has all keys.
grep -q '"limit":"","apply":false' "$T/out" && ok || bad "defaults missing"
# 2. Mixed kinds split into the two outputs.
check "mixed" 0 "[$D1,$S1]"
grep -q '^sign=\[{"name":"host-a"' "$T/out" && ok || bad "sign entry missing"
# 3. Empty queue is fine and gives two empty lists.
check "empty" 0 "[]"
grep -q '^deploy=\[\]$' "$T/out" && ok || bad "empty deploy"

# 4. Malformed requests fail (rc 2) before any approval.
check "not json" 2 "{nope"
check "not a list" 2 "$D1"
check "unknown kind" 2 '[{"kind":"rm-rf"}]'
check "unknown key" 2 '[{"kind":"deploy-fleet","tags":"a","extra":1}]'
check "missing tags" 2 '[{"kind":"deploy-fleet"}]'
check "tags injection" 2 '[{"kind":"deploy-fleet","tags":"a;id"}]'
check "limit injection" 2 '[{"kind":"deploy-fleet","tags":"a","limit":"h1 -e x"}]'
check "newline in tags" 2 '[{"kind":"deploy-fleet","tags":"a\nb"}]'
check "apply not bool" 2 '[{"kind":"deploy-fleet","tags":"a","apply":"yes"}]'
check "bad name" 2 '[{"kind":"sign-log-cert","name":"-x","csr_b64":"QUJD"}]'
check "csr not base64" 2 '[{"kind":"sign-log-cert","name":"h","csr_b64":"a b"}]'
big=$(head -c 8001 /dev/zero | tr '\0' A)
check "csr too long" 2 "[{\"kind\":\"sign-log-cert\",\"name\":\"h\",\"csr_b64\":\"$big\"}]"
check "6 requests" 2 "[$D1,$D1,$D1,$D1,$D1,$D1]"
check "5 requests" 0 "[$D1,$D1,$D1,$D1,$D1]"
# One bad request spoils the whole batch (nothing partial).
check "one bad of two" 2 "[$D1,{\"kind\":\"x\"}]"
[ ! -s "$T/out" ] && ok || bad "output printed for a bad batch"

# 5. The committed queue file is valid.
python3 -I "$V" "$ROOT/wiki/queue/deploy-requests.json" > /dev/null 2>&1 &&
    ok || bad "wiki/queue/deploy-requests.json invalid"

# 6. Workflow shape (needs PyYAML; skipped if missing, or if the
# workflow file is not on this branch yet: worker tokens cannot push
# .github/workflows, so the manager applies it from the PR body).
if [ ! -f "$ROOT/.github/workflows/apply-pending-approvals.yml" ]; then
    echo "skip: apply-pending-approvals.yml not applied yet"
elif python3 -I -c 'import yaml' 2> /dev/null; then
    if python3 -I - "$ROOT/.github/workflows" > "$T/shape" 2>&1 <<'PY'
import sys, yaml
d = sys.argv[1]
def load(n):
    w = yaml.safe_load(open("%s/%s.yml" % (d, n)))
    w["on"] = w.get(True, w.get("on"))  # YAML reads "on" as True
    return w
errs = []
b = load("apply-pending-approvals")
if "workflow_dispatch" not in b["on"]: errs.append("batch needs workflow_dispatch")
v = b["jobs"]["validate"]
if "environment" in v: errs.append("validate must have no environment")
for j in ("deploy", "sign"):
    job = b["jobs"][j]
    if "validate" not in (job["needs"] if isinstance(job["needs"], list) else [job["needs"]]):
        errs.append(j + " must need validate")
    if job.get("secrets") != "inherit": errs.append(j + " needs secrets: inherit")
    if not job["uses"].startswith("./.github/workflows/"): errs.append(j + " must use a local workflow")
    if job["strategy"].get("max-parallel") != 1: errs.append(j + " max-parallel 1")
for n in ("deploy-fleet", "sign-log-cert"):
    w = load(n)
    if "workflow_dispatch" not in w["on"] or "workflow_call" not in w["on"]:
        errs.append(n + " needs both dispatch and call")
    if w["on"]["workflow_dispatch"]["inputs"].keys() != w["on"]["workflow_call"]["inputs"].keys():
        errs.append(n + ": dispatch and call inputs differ")
    job = next(iter(w["jobs"].values()))
    if job.get("environment") != "fleet": errs.append(n + " must use fleet")
    if "refs/heads/main" not in job.get("if", ""): errs.append(n + " must pin main")
print("\n".join(errs))
sys.exit(1 if errs else 0)
PY
    then ok; else bad "workflow shape: $(cat "$T/shape")"; fi
else
    echo "skip: PyYAML missing, workflow shape not checked"
fi

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
