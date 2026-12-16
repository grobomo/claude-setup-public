#!/bin/sh
# Tests the batch approval queue (#453): the request validator, the
# one-job loop, and the shape of the workflows (no network). Run:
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
check "card key" 0 '[{"kind":"deploy-fleet","tags":"a","card":554}]'
check "card on cert" 0 '[{"kind":"sign-log-cert","name":"h","csr_b64":"QUJD","card":7}]'
check "card string" 2 '[{"kind":"deploy-fleet","tags":"a","card":"5"}]'
check "card zero" 2 '[{"kind":"deploy-fleet","tags":"a","card":0}]'
check "card bool" 2 '[{"kind":"deploy-fleet","tags":"a","card":true}]'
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
# #651: the tar deploy (#624) is queued: remote_workers tag, real
# apply, card 651, no limit (the role skips hosts with no workers).
# #827, #814 and #880 add entries: four in total.
python3 -I "$V" "$ROOT/wiki/queue/deploy-requests.json" 2>/dev/null |
    grep -qxF 'deploy=[{"tags":"remote_workers","limit":"","apply":true},{"tags":"remote_workers","limit":"","apply":true},{"tags":"remote_workers","limit":"","apply":true},{"tags":"remote_workers","limit":"","apply":true}]' &&
    ok || bad "queue file lacks the #651 remote_workers deploy"
grep -q '"card": 651' "$ROOT/wiki/queue/deploy-requests.json" &&
    ok || bad "queue file lacks card 651"
# #814: worker-launch with choom is redeployed (same tag, own card).
grep -q '"card": 814' "$ROOT/wiki/queue/deploy-requests.json" &&
    ok || bad "queue file lacks card 814"

# 6. The loop (one gated job, spike 2): runs the REAL scripts with
# a fake ansible-playbook and a throwaway CA. Needs ssh-keygen,
# ssh-agent, openssl (as test_run_fleet_deploy / test_sign_log_cert).
A="$HERE/apply-approval-requests.py"
# OUT is baked in: the scoped env (#497) drops unlisted vars.
cat > "$T/fake" <<'EOF'
#!/bin/sh
OUT=@T@
echo "call $*" >> "$OUT/calls"
env | cut -d= -f1 | sed 's/^/deploy-env /' >> "$OUT/envs"
for a in "$@"; do [ "$a" = fail_tag ] && exit 3; done
exit 0
EOF
sed -i "s|@T@|$T|" "$T/fake"
chmod +x "$T/fake"
ssh-keygen -q -t ed25519 -N '' -C test -f "$T/key"
(cd "$T" && openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout ca.key -out ca.crt -days 2 -subj /CN=testca 2>/dev/null &&
    openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout h.key -subj /CN=x 2>/dev/null > h.csr)
CSR=$(base64 -w0 < "$T/h.csr")
loop() { # loop JSON [ALLOW_APPLY] -> rc in $rc, stdout in $T/lo, calls in $T/calls
    printf '%s' "$1" > "$T/q.json"; rm -f "$T/calls" "$T/envs"; rm -rf "$T/certs"
    ALLOW_APPLY="${2:-}" ANSIBLE_PLAYBOOK="$T/fake" \
    PATH="${3:-$PATH}" FLEET_STRAY_SECRET=decoy \
    FLEET_INVENTORY="all: {hosts: {h1: {}}}" \
    FLEET_KNOWN_HOSTS="h1 ssh-ed25519 AAAAtest" \
    FLEET_SSH_KEY="$(cat "$T/key")" \
    FLEET_LOG_CA_CERT="$(cat "$T/ca.crt")" FLEET_LOG_CA_KEY="$(cat "$T/ca.key")" \
    python3 -I "$A" "$T/q.json" "$T/certs" > "$T/lo" 2> "$T/le"
    rc=$?
}
calls() { [ -f "$T/calls" ] && wc -l < "$T/calls" | tr -d ' ' || echo 0; }
DA='{"kind":"deploy-fleet","tags":"claude_ro","apply":true}'
SG="{\"kind\":\"sign-log-cert\",\"name\":\"host-a\",\"csr_b64\":\"$CSR\"}"
# 6a. 2 deploys + 1 sign in one job: all run, cert signed by the CA.
loop "[$D1,$D2,$SG]"
[ "$rc" = 0 ] && ok || bad "loop rc=$rc $(cat "$T/le")"
[ "$(calls)" = 2 ] && ok || bad "want 2 deploy calls, got $(calls)"
grep -qx 'results: ok=3 failed=0' "$T/lo" && ok || bad "results line: $(tail -1 "$T/lo")"
openssl verify -CAfile "$T/ca.crt" "$T/certs/03-host-a.crt" > /dev/null 2>&1 &&
    ok || bad "cert not signed by the CA"
# 6b. apply=true is a dry run unless ALLOW_APPLY=true.
loop "[$DA]"
grep -q -- '--check' "$T/calls" && ok || bad "apply without ALLOW_APPLY not dry"
loop "[$DA]" true
grep -q -- '--check' "$T/calls" && bad "ALLOW_APPLY did not apply" || ok
loop "[$D1]" true
grep -q -- '--check' "$T/calls" && ok || bad "apply=false applied"
# 6c. One failing request does not stop the others; exit 1.
loop "[{\"kind\":\"deploy-fleet\",\"tags\":\"fail_tag\"},$D2,$SG]"
[ "$rc" = 1 ] && ok || bad "failing batch rc=$rc"
[ "$(calls)" = 2 ] && ok || bad "second deploy skipped after a failure"
grep -qx 'results: ok=2 failed=1' "$T/lo" && ok || bad "results: $(tail -1 "$T/lo")"
# 6d. A failed sign leaves no cert file behind.
loop "[$S1]"
[ "$rc" = 1 ] && [ ! -e "$T/certs/01-host-a.crt" ] && ok || bad "bad sign rc=$rc or file left"
# 6e. Secrets scoped per sub-run (#497). A probe openssl (first on
# PATH, then the real one) logs the env names a sign run sees; the
# fake ansible logs the deploy run's. Listed in KEEP or not passed.
mkdir -p "$T/probe"
cat > "$T/probe/openssl" <<EOF
#!/bin/sh
env | cut -d= -f1 | sed 's/^/sign-env /' >> "$T/envs"
exec $(command -v openssl) "\$@"
EOF
chmod +x "$T/probe/openssl"
loop "[$D2,$SG]" "" "$T/probe:$PATH"
[ "$rc" = 0 ] && ok || bad "probe loop rc=$rc $(cat "$T/le")"
has() { grep -qx "$1-env $2" "$T/envs"; }
has sign FLEET_LOG_CA_KEY && ok || bad "sign run lacks the CA key"
has sign LOG_CSR_B64 && ok || bad "sign run lacks LOG_CSR_B64"
for v in FLEET_SSH_KEY FLEET_INVENTORY FLEET_KNOWN_HOSTS FLEET_STRAY_SECRET ALLOW_APPLY; do
    has sign "$v" && bad "sign run sees $v" || ok
done
has deploy FLEET_SSH_KEY && ok || bad "deploy run lacks FLEET_SSH_KEY"
has deploy FLEET_TAGS && ok || bad "deploy run lacks FLEET_TAGS"
for v in FLEET_STRAY_SECRET ALLOW_APPLY LOG_CSR_B64; do
    has deploy "$v" && bad "deploy run sees $v" || ok
done

# 6f. A bad queue runs nothing (exit 2).
loop "[$D1,{\"kind\":\"x\"}]"
[ "$rc" = 2 ] && [ "$(calls)" = 0 ] && ok || bad "bad queue rc=$rc calls=$(calls)"

# 7. Workflow shape (needs PyYAML; skipped if missing). Worker tokens
# cannot push .github/workflows: the manager applies the file from
# the PR body, so the old matrix shape is skipped until then.
W="$ROOT/.github/workflows/apply-pending-approvals.yml"
if [ ! -f "$W" ] || ! grep -q '^  apply:$' "$W"; then
    echo "skip: one-job apply-pending-approvals.yml not applied yet"
elif python3 -I -c 'import yaml' 2> /dev/null; then
    if python3 -I - "$ROOT/.github/workflows" > "$T/shape" 2>&1 <<'PY2'
import sys, yaml
d = sys.argv[1]
def load(n):
    w = yaml.safe_load(open("%s/%s.yml" % (d, n)))
    w["on"] = w.get(True, w.get("on"))  # YAML reads "on" as True
    return w
errs = []
b = load("apply-pending-approvals")
if "workflow_dispatch" not in b["on"]: errs.append("batch needs workflow_dispatch")
if "environment" in b["jobs"]["validate"]: errs.append("validate must have no environment")
gated = [n for n, j in b["jobs"].items() if j.get("environment")]
# Spike 2: a gated job that starts after the tap asks again.
if gated != ["apply"]: errs.append("exactly one gated job (apply), got %s" % gated)
a = b["jobs"]["apply"]
if a.get("needs") != "validate": errs.append("apply must need validate")
if a.get("environment") != "fleet": errs.append("apply must use fleet")
if "refs/heads/main" not in a.get("if", ""): errs.append("apply must pin main")
if "strategy" in a or "uses" in a: errs.append("apply must be one plain job")
if a.get("concurrency", {}).get("group") != "deploy-fleet":
    errs.append("apply must share the deploy-fleet concurrency group")
if not any("apply-approval-requests.py" in s.get("run", "") for s in a["steps"]):
    errs.append("apply must run apply-approval-requests.py")
for n in ("deploy-fleet", "sign-log-cert"):
    job = next(iter(load(n)["jobs"].values()))
    if job.get("environment") != "fleet": errs.append(n + " must use fleet")
    if "refs/heads/main" not in job.get("if", ""): errs.append(n + " must pin main")
print("\n".join(errs))
sys.exit(1 if errs else 0)
PY2
    then ok; else bad "workflow shape: $(cat "$T/shape")"; fi
else
    echo "skip: PyYAML missing, workflow shape not checked"
fi

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
