#!/usr/bin/env bash
# Tests for modules/cloud-access/gcp/render-gcp-cloud-access.sh (#1362).
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/cloud-access/gcp/render-gcp-cloud-access.sh
EX=$D/modules/cloud-access/gcp/gcp-cloud-access.conf.example
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
run() { GCP_CLOUD_ACCESS_CONFIG=$1 bash "$S" 2>&1; }

cp "$EX" "$T/c.conf"
out=$(run "$T/c.conf"); rc=$?
[ $rc = 0 ] && ok "example config renders" || no "render rc=$rc: $out"
case $out in *"--service-account-token-lifetime-seconds=3600"*) ok "lifetime 3600 set" ;; *) no "lifetime missing" ;; esac
case $out in *"--role=roles/browser"*) ok "role is roles/browser" ;; *) no "role" ;; esac
case $out in *roles/viewer*|*roles/editor*|*roles/owner*) no "a wider role is printed" ;; *) ok "no wider role" ;; esac
printf '%s\n' "$out" | grep -qE '^ *--credential-cert-path=' && ok "cert flag used" || no "cert flag"
case $out in *"grep -q -- --credential-cert-path"*) ok "flag-exists check printed" ;; *) no "flag check" ;; esac
# placeholders only: no real-looking key material or email
case $out in *"BEGIN "*|*@gmail.*|*"AIza"*) no "real-looking secret in output" ;; *) ok "placeholders only" ;; esac
# revoke steps printed
# real command lines only (comment lines start with #), in order: two unbinds, then the provider disable
printf '%s\n' "$out" | awk '
  /^gcloud .* remove-iam-policy-binding / { n++ }
  /^gcloud .* providers update-x509 .* --disabled/ && n == 2 { d = 1 }
  END { exit !d }' && ok "revoke steps" || no "revoke steps"
# the example file and script hold only placeholders
grep -qE 'BEGIN|AIza|@gmail' "$EX" "$S" && no "secret-like text in tracked files" || ok "tracked files clean"
# never runs gcloud: a fake gcloud on PATH must stay unused
mkdir "$T/bin"; printf '#!/bin/sh\ntouch %s/ran\n' "$T" > "$T/bin/gcloud"; chmod +x "$T/bin/gcloud"
PATH=$T/bin:$PATH run "$T/c.conf" >/dev/null
[ ! -e "$T/ran" ] && ok "gcloud never run" || no "gcloud was run"

out=$(run "$T/none.conf"); rc=$?
[ $rc = 2 ] && ok "missing config refused" || no "missing config rc=$rc"
ln -s "$T/c.conf" "$T/link.conf"
out=$(run "$T/link.conf"); rc=$?
[ $rc = 2 ] && case $out in *symlink*) ok "symlink refused" ;; *) no "symlink msg" ;; esac || no "symlink rc=$rc"
mkdir "$T/real"; cp "$EX" "$T/real/c.conf"; ln -s "$T/real" "$T/dirlink"
out=$(run "$T/dirlink/c.conf"); rc=$?
[ $rc = 2 ] && ok "symlinked directory refused" || no "dir symlink rc=$rc"
grep -v '^POOL_ID' "$EX" > "$T/m.conf"
out=$(run "$T/m.conf"); rc=$?
[ $rc = 2 ] && case $out in *POOL_ID*) ok "missing key refused" ;; *) no "missing key msg" ;; esac || no "missing key rc=$rc"
sed 's/^PROVIDER_ID=.*/PROVIDER_ID=x; rm -rf ~/' "$EX" > "$T/i.conf"
out=$(run "$T/i.conf"); rc=$?
[ $rc = 2 ] && ok "shell characters in a value refused" || no "injection rc=$rc"
[ $fail = 0 ] && echo "all ok"; exit $fail
