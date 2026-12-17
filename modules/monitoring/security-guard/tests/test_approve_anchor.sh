#!/bin/bash
# Tests for phase 4 (#1053): claude-guard-approve-anchor.py and the
# guard/installer reading its root-written anchor file. No root, no
# network: a fake approve tool stands in for the TOTP one (that one has
# its own tests in modules/security/totp/tests).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/ap" "$T/adir" "$T/w" "$T/home"
chmod 755 "$T/adir"
# fake approve.py: `check --id I --text X --consume` passes only if
# AP/I.ok holds exactly X; consume renames it (one use)
cat > "$T/approve.py" <<'S'
import os, sys
a = sys.argv[1:]
i, t = a[a.index("--id") + 1], a[a.index("--text") + 1]
p = os.path.join(os.environ["FAKE_AP"], i + ".ok")
try:
    ok = open(p).read() == t
except OSError:
    ok = False
if ok and "--consume" in a:
    os.rename(p, p + ".used")
sys.exit(0 if ok else 1)
S
export FAKE_AP=$T/ap
echo '{"entries":{}}' > "$T/base.json"
A=$(sha256sum "$T/base.json" | cut -d' ' -f1)
X="python3 -I $D/claude-guard-approve-anchor.py"
H=(--approve-tool "$T/approve.py" --anchor-dir "$T/adir")

out=$($X text --baseline "$T/base.json"); rc=$?
check "1 text prints the text with the baseline sha" '[ $rc -eq 0 ] && [ "$out" = "security-guard baseline anchor $A" ]'
out=$($X accept --baseline "$T/base.json" --id r1 "${H[@]}" 2>&1); rc=$?
check "2 no approval record: refused, no anchor file" '[ $rc -eq 1 ] && [ ! -e "$T/adir/anchor.json" ]'
printf 'security-guard baseline anchor %s' "$(printf 1%.0s $(seq 64))" > "$T/ap/r2.ok"
out=$($X accept --baseline "$T/base.json" --id r2 "${H[@]}" 2>&1); rc=$?
check "3 approval for another anchor: refused" '[ $rc -eq 1 ] && [ ! -e "$T/adir/anchor.json" ]'
printf 'security-guard baseline anchor %s' "$A" > "$T/ap/r3.ok"
out=$($X accept --baseline "$T/base.json" --id r3 "${H[@]}" 2>&1); rc=$?
check "4 matching approval: anchor file written, mode 644" '[ $rc -eq 0 ] && grep -q "\"anchor\": \"$A\"" "$T/adir/anchor.json" && [ "$(stat -c %a "$T/adir/anchor.json")" = 644 ]'
out=$($X accept --baseline "$T/base.json" --id r3 "${H[@]}" 2>&1); rc=$?
check "5 same approval cannot be used twice" '[ $rc -eq 1 ]'
rm "$T/adir/anchor.json"
echo '{"entries":{"x":1}}' > "$T/base2.json"
printf 'security-guard baseline anchor %s' "$A" > "$T/ap/r4.ok"
out=$($X accept --baseline "$T/base2.json" --id r4 "${H[@]}" 2>&1); rc=$?
check "6 baseline changed after approval: refused" '[ $rc -eq 1 ] && [ ! -e "$T/adir/anchor.json" ]'
ln -s "$T/base.json" "$T/link.json"
out=$($X text --baseline "$T/link.json" 2>&1); rc=$?
check "7 symlink baseline refused" '[ $rc -eq 2 ]'
out=$($X accept --baseline "$T/base.json" --id r5 2>&1); rc=$?
check "8 accept without test hooks needs root" '[ $rc -eq 2 ] && grep -q "must run as root" <<<"$out"'
out=$(python3 -I -c "
import importlib.util as u
s=u.spec_from_file_location('g','$D/claude-guard-approve-anchor.py');m=u.module_from_spec(s);s.loader.exec_module(m)
print(m.main(['accept','--baseline','$T/base.json','--id','r6','--approve-tool','/bin/true'],euid=0))" 2>&1)
check "9 test hooks refused as root" '[ "${out##*$'"'"'\n'"'"'}" = 2 ] && grep -q "refused as root" <<<"$out"'
chmod 777 "$T/adir"
printf 'security-guard baseline anchor %s' "$A" > "$T/ap/r7.ok"
out=$($X accept --baseline "$T/base.json" --id r7 "${H[@]}" 2>&1); rc=$?
check "10 group/other-writable anchor dir: refused" '[ $rc -eq 2 ] && [ ! -e "$T/adir/anchor.json" ]'
chmod 755 "$T/adir"

# --- guard side ---
cat > "$T/m.json" <<M
{"entries": [{"name": "f", "path": "$T/w/f.txt"}]}
M
echo one > "$T/w/f.txt"
export GUARD_MANIFEST=$T/m.json GUARD_STATE=$T/st
# the guard has no env hook for the anchor file: use the helper
ME=$(id -u)   # we are not root
H2="$D/tests/run-guard-with-anchor.py"
P="python3 -I $H2 $T/af.json $ME"
BA=$($P baseline --approved https://example.invalid/1 | sed -n 's/^security-guard anchor: //p')
out=$($P check --anchor "$BA" 2>&1); rc=$?
check "11 no anchor file, phase 1 mode: clean" '[ $rc -eq 0 ]'
out=$(GUARD_REQUIRE_2FA=1 $P check --anchor "$BA" 2>&1); rc=$?
check "12 GUARD_REQUIRE_2FA=1 without file: finding" '[ $rc -eq 1 ] && grep -q "^anchor-2fa" <<<"$out"'
printf '{"anchor": "%s"}' "$BA" > "$T/af.json"; chmod 644 "$T/af.json"
out=$($P check --anchor "$BA" 2>&1); rc=$?
check "13 approved anchor = baseline: clean" '[ $rc -eq 0 ]'
out=$($P check 2>&1); rc=$?
check "14 approved anchor works without --anchor" '[ $rc -eq 0 ]'
# claude rewrites the baseline and names its own anchor
echo two > "$T/w/f.txt"
BB=$($P baseline --approved https://example.invalid/2 | sed -n 's/^security-guard anchor: //p')
out=$($P check --anchor "$BB" 2>&1); rc=$?
check "15 new unapproved anchor: anchor-unapproved + anchor-mismatch" '[ $rc -eq 1 ] && grep -q "^anchor-unapproved" <<<"$out" && grep -q "^anchor-mismatch" <<<"$out"'
printf '{"anchor": "%s"}' "$BB" > "$T/af.json"
out=$($P check 2>&1); rc=$?
check "16 after approval of the new anchor: clean" '[ $rc -eq 0 ]'
chmod 666 "$T/af.json"
out=$($P check 2>&1); rc=$?
check "17 writable anchor file: finding" '[ $rc -eq 1 ] && grep -q "^anchor-2fa" <<<"$out"'
chmod 644 "$T/af.json"
out=$(python3 -I "$H2" "$T/af.json" 0 check 2>&1); rc=$?
check "18 anchor file not owned by root: finding" '[ $(id -u) = 0 ] || { [ $rc -eq 1 ] && grep -q "^anchor-2fa" <<<"$out"; }'
echo 'not json' > "$T/af.json"
out=$($P check 2>&1); rc=$?
check "19 garbage anchor file: finding" '[ $rc -eq 1 ] && grep -q "^anchor-2fa" <<<"$out"'

# env vars cannot move the anchor file or its owner (review of #805)
printf '{"anchor": "%s"}' "$BB" > "$T/af.json"
REAL=/var/lib/claude-guard-anchor/anchor.json
out=$(GUARD_ANCHOR_FILE=$T/af.json GUARD_ANCHOR_OWNER_UID=$ME GUARD_REQUIRE_2FA=1 \
  python3 -I "$D/check-security-drift.py" check --anchor "$BB" 2>&1)
check "22 env GUARD_ANCHOR_FILE/_OWNER_UID have no effect" '[ -e "$REAL" ] || grep -q "^anchor-2fa .*no approved anchor file" <<<"$out"'

# --- installer ---
export HOME=$T/home GUARD_NO_SYSTEMCTL=1 GUARD_ANCHOR_FILE=$T/af.json  # installer hook only
I="sh $D/install-security-guard.sh"
printf '{"anchor": "%s"}' "$BA" > "$T/af.json"
out=$($I "$BB" o/r#1 2>&1); rc=$?
check "20 installer refuses an anchor that is not the approved one" '[ $rc -eq 1 ] && grep -q "not the 2FA-approved" <<<"$out"'
printf '{"anchor": "%s"}' "$BB" > "$T/af.json"
out=$($I "$BB" o/r#1 2>&1); rc=$?
check "21 installer accepts the approved anchor" '[ $rc -eq 0 ]'

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
