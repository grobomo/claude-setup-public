#!/bin/bash
# Tests install-totp-approve.sh under a temp ROOT (no real root):
# layout and modes, secret shown once and kept, installed tools
# work end to end with that secret, undo, refusals.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/install-totp-approve.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/root; L=$R/usr/local/libexec/claude-approve
E=$R/etc/claude-approve; V=$R/var/lib/claude-approve
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (rc=$rc)"; fail=$((fail+1)); fi; }
inst() { ROOT=$R sh "$I" "$@" > "$T/out" 2>&1; rc=$?; }
mode() { stat -c %a "$1"; }
# code SECRET: TOTP code at unix time 59 (RFC 6238, SHA-1, 6 digits)
code() { python3 -I -c 'import base64,hmac,hashlib,struct,sys
k=base64.b32decode(sys.argv[1]); m=hmac.new(k,struct.pack(">Q",1),hashlib.sha1).digest()
o=m[-1]&15; print("%06d"%((struct.unpack(">I",m[o:o+4])[0]&0x7fffffff)%10**6))' "$1"; }

inst "$D/totp-verify.py" "$D/approve.py"
check "T1 install ok" '[ $rc = 0 ]'
check "T2 tools installed 755" '[ "$(mode "$L/approve.py")" = 755 ] && [ "$(mode "$L/totp-verify.py")" = 755 ] && cmp -s "$L/approve.py" "$D/approve.py"'
check "T3 secret + state dirs 700" '[ "$(mode "$E")" = 700 ] && [ "$(mode "$V")" = 700 ]'
check "T4 secret file 600, base32" '[ "$(mode "$E/secret")" = 600 ] && grep -qxE "[A-Z2-7]{32}" "$E/secret"'
S=$(cat "$E/secret")
check "T5 secret shown on first install" 'grep -q "NEW SECRET" "$T/out" && grep -qF "secret=$S&" "$T/out"'
inst "$D/totp-verify.py" "$D/approve.py"
check "T6 re-run keeps secret, never prints it" '[ $rc = 0 ] && [ "$(cat "$E/secret")" = "$S" ] && ! grep -qF "$S" "$T/out"'
# end to end with the installed copies and the new secret
ap() { APPROVE_NOW=59 TOTP_NOW=59 python3 -I "$L/approve.py" --dir "$V" --no-owner-check "$@"; }
ap request --id e1 --text "grant sudo 5 min" >/dev/null
code "$S" | ap confirm --id e1 --secret-file "$E/secret" --state-file "$V/state" --stdin 2>/dev/null; rc=$?
check "T7 installed tools: right code -> record" '[ $rc = 0 ] && [ -f "$V/e1.ok" ]'
ap check --id e1 --text "grant sudo 5 min"; rc=$?
check "T8 installed tools: check ok" '[ $rc = 0 ]'
inst "$T/nope" "$D/approve.py"
check "T9 missing source refused" '[ $rc != 0 ]'
inst only-one
check "T10 wrong arg count refused" '[ $rc != 0 ]'
rc=0; sh "$I" "$D/totp-verify.py" "$D/approve.py" >/dev/null 2>&1 || rc=$?
check "T11 non-root without ROOT refused" '[ "$(id -u)" = 0 ] || [ $rc != 0 ]'
inst undo
check "T12 undo removes all three dirs" '[ $rc = 0 ] && [ ! -e "$L" ] && [ ! -e "$E" ] && [ ! -e "$V" ]'
mkdir -p "$R/etc" "$T/elsewhere"; ln -s "$T/elsewhere" "$E"
inst "$D/totp-verify.py" "$D/approve.py"
check "T13 symlinked dir refused, nothing written there" '[ $rc != 0 ] && [ -z "$(ls -A "$T/elsewhere")" ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
