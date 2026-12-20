#!/usr/bin/env bash
# Tests modules/cloud-access/azure/render-azure-cloud-access.sh
# (#1361): no secret flags, Reader only, placeholders only,
# refuses missing config and symlinks. Nothing is run.
# Usage: bash tests/test_cloud_access_azure.sh
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd)
S="${SCRIPT:-$SRC/modules/cloud-access/azure/render-azure-cloud-access.sh}"
EX=$SRC/modules/cloud-access/azure/azure-cloud-access.conf.example
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
cp "$EX" "$T/c.conf"
out=$(bash "$S" "$T/c.conf" 2>&1) && ok render || bad "render: $out"
echo "$out" | grep -Eiq -- '--password|client.?secret|--create-cert|--sdk-auth' \
  && bad "secret flag printed" || ok "no secret flag"
n=$(echo "$out" | grep -c -- '--role ')
r=$(echo "$out" | grep -c -- '--role Reader ')
[ "$n" = 1 ] && [ "$r" = 1 ] && ok "Reader only" || bad "role: $n/$r"
echo "$out" | grep -q -- '--scope /subscriptions/00000000-0000-0000-0000-00000000000a' \
  && ok "subscription scope" || bad scope
echo "$out" | grep -q -- '--cert @/path/to/public-cert.pem' && ok cert || bad cert
echo "$out" | grep -q -- '--create-password false' && ok "password off" || bad "password off"
# placeholders only: every GUID in the example and output is all zeros
g=$(cat "$EX" "$T/c.conf" | grep -Eio '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' | grep -vc '^0\{8\}-0\{4\}-0\{4\}-0\{4\}-0\{11\}a$')
[ "$g" = 0 ] && ok "placeholder GUIDs" || bad "real-looking GUID in example"
refuse() { # name, expect failure
  if bash "$S" "$2" >/dev/null 2>&1; then bad "$1 accepted"; else ok "$1 refused"; fi
}
refuse "missing config" "$T/none.conf"
refuse "no args" ""
ln -s "$T/c.conf" "$T/l.conf"; refuse symlink "$T/l.conf"
mkdir "$T/d"; ln -s "$T" "$T/dl"; refuse "symlink dir" "$T/dl/c.conf"
sed 's/^TENANT_ID=.*/TENANT_ID=nope/' "$T/c.conf" >"$T/b.conf"; refuse "bad tenant" "$T/b.conf"
grep -v '^SP_NAME' "$T/c.conf" >"$T/e.conf"; refuse "missing SP_NAME" "$T/e.conf"
sed 's/^SP_NAME=.*/SP_NAME=a;rm/' "$T/c.conf" >"$T/x.conf"; refuse "shell chars" "$T/x.conf"
R=$(git -C "$(dirname "$S")" rev-parse --show-toplevel 2>/dev/null)
if [ -n "$R" ]; then
  git -C "$R" check-ignore -q modules/cloud-access/azure/azure-cloud-access.conf \
    && ok "real conf ignored" || bad "real conf not ignored"
fi
exit $fail
