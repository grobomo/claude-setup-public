#!/bin/bash
# Fill the AWS policy templates from an untracked config and print
# the steps for the account owner. Never calls AWS (#1360).
# Usage: render-aws-cloud-access.sh CONFIG CA_CERT LEAF_CERT OUTDIR
#        [REVOKE_BEFORE]   (ISO time, e.g. 2026-12-18T12:00:00Z)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
die() { echo "render-aws-cloud-access: $*" >&2; exit 1; }
[ $# -ge 4 ] || die "usage: CONFIG CA_CERT LEAF_CERT OUTDIR [REVOKE_BEFORE]"
conf=$1 ca=$2 leaf=$3 out=$4 revoke=${5:-}
for f in "$conf" "$ca" "$leaf"; do
  [ -L "$f" ] && die "refusing symlink: $f"
  [ -f "$f" ] || die "missing file: $f"
done
[ -L "$out" ] && die "refusing symlink: $out"
# Read KEY=VALUE lines; never source the file (it is data).
get() { sed -n "s/^$1=//p" "$conf" | tail -1; }
acct=$(get ACCOUNT_ID) anchor=$(get TRUST_ANCHOR_ARN)
cn=$(get CERT_CN) region=$(get REGION) role=$(get ROLE_NAME)
role=${role:-claude-read-only}
[[ $acct =~ ^[0-9]{12}$ ]] || die "ACCOUNT_ID: 12 digits"
[[ $region =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || die "REGION: bad"
re="^arn:aws:rolesanywhere:$region:$acct:trust-anchor/[0-9a-f-]{36}$"
[[ $anchor =~ $re ]] || die "TRUST_ANCHOR_ARN: bad or other account/region"
[[ $cn =~ ^[A-Za-z0-9._-]{1,64}$ ]] || die "CERT_CN: letters, digits . _ -"
[[ $role =~ ^[A-Za-z0-9+=,.@_-]{1,64}$ ]] || die "ROLE_NAME: bad"
if [ -n "$revoke" ]; then
  [[ $revoke =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] \
    || die "REVOKE_BEFORE: YYYY-MM-DDTHH:MM:SSZ"
fi
mkdir -p "$out"
# Values are validated above, so they hold no sed or JSON specials.
sed -e "s|__CERT_CN__|$cn|" -e "s|__TRUST_ANCHOR_ARN__|$anchor|" \
  "$here/trust-policy.json" > "$out/trust-policy.json"
cp "$here/deny-policy.json" "$out/deny-policy.json"
[ -n "$revoke" ] && sed "s|__REVOKE_BEFORE__|$revoke|" \
  "$here/revoke-before.json" > "$out/revoke-before.json"
pol=arn:aws:iam::aws:policy/job-function/ViewOnlyAccess
cat <<S
# Steps for the account owner (run in CloudShell or your own shell;
# this script ran nothing). Files: $out
R=$region
N=$role
# 1. Trust anchor from our CA (skip if TRUST_ANCHOR_ARN exists):
aws rolesanywhere create-trust-anchor --region \$R --name claude-ca --enabled --source "sourceType=CERTIFICATE_BUNDLE,sourceData={x509CertificateData=\$(cat $ca)}"
# 2. Role, 1 h max session:
aws iam create-role --role-name \$N --max-session-duration 3600 --assume-role-policy-document file://$out/trust-policy.json
aws iam attach-role-policy --role-name \$N --policy-arn $pol
aws iam put-role-policy --role-name \$N --policy-name deny-data-reads --policy-document file://$out/deny-policy.json
# 3. Profile, 1 h sessions:
aws rolesanywhere create-profile --region \$R --name claude-read-only --enabled --duration-seconds 3600 --role-arns arn:aws:iam::$acct:role/$role
# 4. Server side (leaf cert $leaf): see wiki/howto/aws-read-only-access.md
S
if [ -n "$revoke" ]; then cat <<S
# Revoke sessions issued before $revoke:
aws iam put-role-policy --role-name \$N --policy-name revoke-older-sessions --policy-document file://$out/revoke-before.json
S
fi
