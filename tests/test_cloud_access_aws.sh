#!/bin/bash
# shellcheck disable=SC2034  # out is read inside eval strings
# Tests for modules/cloud-access/aws (#1360): templates are valid
# JSON, every deny is present, 1 h sessions, no real account data,
# render refuses bad input. No AWS calls.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
A=$D/modules/cloud-access/aws
R=$A/render-aws-cloud-access.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
for f in trust-policy deny-policy revoke-before; do
  t "$f.json is valid JSON" "python3 -m json.tool '$A/$f.json' >/dev/null"
done
# Fixed list of all deny actions (#1458). A missing one fails and
# is named; an extra one fails too (review it, then add it here).
EXPECTED="secretsmanager:GetSecretValue
secretsmanager:BatchGetSecretValue ssm:GetParameter*
kms:Decrypt lambda:GetFunction lambda:GetFunctionConfiguration
s3:GetObject s3:GetObjectVersion dynamodb:GetItem
dynamodb:BatchGetItem dynamodb:Query dynamodb:Scan
ec2:GetPasswordData"
# check_deny FILE: print "missing X" / "extra X" lines.
check_deny() {
  set -f
  # shellcheck disable=SC2086
  python3 -I - "$1" $EXPECTED <<'PY'
import json, sys
have = set()
for st in json.load(open(sys.argv[1]))["Statement"]:
    a = st.get("Action", [])
    have |= {a} if isinstance(a, str) else set(a)
want = set(sys.argv[2:])
for x in sorted(want - have): print("missing " + x)
for x in sorted(have - want): print("extra " + x)
PY
  set +f
}
t "expected list has 13 actions" "[ \$(echo \$EXPECTED | wc -w) = 13 ]"
t "deny has exactly the expected actions" "d=\$(check_deny '$A/deny-policy.json'); [ -z \"\$d\" ] || { echo \"\$d\" >&2; false; }"
python3 -I -c "
import json,sys
p=json.load(open(sys.argv[1]))
p['Statement'][0]['Action'].remove('s3:GetObjectVersion')
p['Statement'][0]['Action'].append('iam:Foo')
json.dump(p,open(sys.argv[2],'w'))" "$A/deny-policy.json" "$T/mut.json"
t "mutant: missing action is named" "check_deny '$T/mut.json' | grep -qx 'missing s3:GetObjectVersion'"
t "mutant: extra action is named" "check_deny '$T/mut.json' | grep -qx 'extra iam:Foo'"
t "deny is Effect Deny only" "! grep -q '\"Allow\"' '$A/deny-policy.json'"
for a in sts:AssumeRole sts:TagSession sts:SetSourceIdentity \
  rolesanywhere.amazonaws.com x509Subject/CN aws:SourceArn; do
  t "trust has $a" "grep -q '$a' '$A/trust-policy.json'"
done
t "revoke uses aws:TokenIssueTime" "grep -q aws:TokenIssueTime '$A/revoke-before.json'"
# Rule 8: only the documentation account id may appear.
t "no real account id in repo" "! git -C '$D' grep -nE '(^|[^0-9])[0-9]{12}([^0-9]|$)' -- modules/cloud-access wiki/howto/aws-read-only-access.md | grep -v 123456789012 | grep -q ."
t "no real ARN in repo" "! git -C '$D' grep -nhoE 'arn:aws:[a-z-]+:[a-z0-9-]*:[0-9]{12}' -- modules/cloud-access wiki/howto/aws-read-only-access.md | grep -v ':123456789012' | grep -q ."
# Render: good config.
cp "$A/cloud-access.conf.example" "$T/c.conf"
echo ca > "$T/ca.pem"; echo leaf > "$T/leaf.pem"
out=$("$R" "$T/c.conf" "$T/ca.pem" "$T/leaf.pem" "$T/o" 2026-12-18T12:00:00Z 2>&1); rc=$?
t "render ok on example config" "[ $rc = 0 ]"
t "rendered trust is JSON" "python3 -m json.tool '$T/o/trust-policy.json' >/dev/null"
t "rendered trust has no placeholders" "! grep -q __ '$T/o/trust-policy.json'"
t "rendered revoke is JSON" "python3 -m json.tool '$T/o/revoke-before.json' >/dev/null"
t "steps: role max session 3600" "grep -q 'max-session-duration 3600' <<<\"\$out\""
t "steps: profile 3600" "grep -q 'duration-seconds 3600' <<<\"\$out\""
t "steps: no other duration" "! grep -oE '(duration[a-z-]*) [0-9]+' <<<\"\$out\" | grep -v ' 3600$' | grep -q ."
t "steps: phone width commands" "! grep -E '^[A-Z]=' <<<\"\$out\" | awk 'length>38' | grep -q ."
# Render: refusals.
r() { "$R" "$@" >/dev/null 2>&1; }
t "refuses missing config" "! r '$T/none' '$T/ca.pem' '$T/leaf.pem' '$T/o2'"
ln -s "$T/c.conf" "$T/link.conf"
t "refuses symlink config" "! r '$T/link.conf' '$T/ca.pem' '$T/leaf.pem' '$T/o2'"
ln -s "$T/ca.pem" "$T/link.pem"
t "refuses symlink CA" "! r '$T/c.conf' '$T/link.pem' '$T/leaf.pem' '$T/o2'"
ln -s "$T/o" "$T/linkdir"
t "refuses symlink outdir" "! r '$T/c.conf' '$T/ca.pem' '$T/leaf.pem' '$T/linkdir'"
sed 's/^CERT_CN=.*/CERT_CN=a"b/' "$T/c.conf" > "$T/bad.conf"
t "refuses CN with quote" "! r '$T/bad.conf' '$T/ca.pem' '$T/leaf.pem' '$T/o2'"
sed 's/^ACCOUNT_ID=.*/ACCOUNT_ID=999999999999/' "$T/c.conf" > "$T/bad2.conf"
t "refuses ARN of other account" "! r '$T/bad2.conf' '$T/ca.pem' '$T/leaf.pem' '$T/o2'"
t "refuses bad revoke time" "! r '$T/c.conf' '$T/ca.pem' '$T/leaf.pem' '$T/o2' 'now'"
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
