#!/bin/bash
# Offline tests for verify-claude-code-install.sh: two throwaway GPG
# keys (release key + attacker key), downloads served from file://.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd); V=${1:-$D/verify-claude-code-install.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mk() {  # mk NAME -> key in $T/NAME (gpg home), prints fingerprint
  mkdir -m 700 "$T/$1"
  GNUPGHOME=$T/$1 gpg --batch -q --passphrase '' --quick-gen-key "$1 <$1@example.com>" ed25519 sign never 2>/dev/null
  GNUPGHOME=$T/$1 gpg --with-colons --fingerprint 2>/dev/null | awk -F: '/^fpr:/{print $10; exit}'
}
REL=$(mk rel); BAD=$(mk evil)
S=$T/srv; mkdir -p "$S/keys" "$S/claude-code-releases/9.9.9" "$T/claude/versions"
B=$T/claude/versions/9.9.9; echo "fake claude binary" > "$B"
serve() {  # serve SIGNER [KEY-SERVED]
  GNUPGHOME=$T/${2:-$1} gpg --armor --export > "$S/keys/claude-code.asc" 2>/dev/null
  python3 -c 'import hashlib,json,sys; h=hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest(); json.dump({"version":"9.9.9","platforms":{"linux-x64":{"checksum":h}}}, open(sys.argv[2],"w"))' "$B" "$S/claude-code-releases/9.9.9/manifest.json"
  rm -f "$S/claude-code-releases/9.9.9/manifest.json.sig"
  GNUPGHOME=$T/$1 gpg --batch -q --detach-sign -o "$S/claude-code-releases/9.9.9/manifest.json.sig" "$S/claude-code-releases/9.9.9/manifest.json" 2>/dev/null
}
export CLAUDE_DL_BASE=file://$S CLAUDE_KEY_FPR=$REL CLAUDE_PLATFORM=linux-x64
serve rel
out=$(sh "$V" "$B" 2>&1); rc=$?
check "1 good release: verified, exit 0" '[ $rc -eq 0 ] && [[ "$out" == "verified: Claude Code 9.9.9 (linux-x64)"* ]]'
echo "tampered" >> "$B"
out=$(sh "$V" "$B" 2>&1); rc=$?
check "2 binary changed: NOT VERIFIED (sha256)" '[ $rc -eq 1 ] && [[ "$out" == *"SHA256"* ]]'
serve rel; sed -i 's/"checksum": "./"checksum": "0/' "$S/claude-code-releases/9.9.9/manifest.json"
out=$(sh "$V" "$B" 2>&1); rc=$?
check "3 manifest edited after signing: NOT VERIFIED (signature)" '[ $rc -eq 1 ] && [[ "$out" == *"signature"* ]]'
serve evil
out=$(sh "$V" "$B" 2>&1); rc=$?
check "4 attacker key served: NOT VERIFIED (fingerprint)" '[ $rc -eq 1 ] && [[ "$out" == *"fingerprint"* ]]'
serve evil rel
out=$(sh "$V" "$B" 2>&1); rc=$?
check "5 real key served, attacker signed: NOT VERIFIED (signature)" '[ $rc -eq 1 ] && [[ "$out" == *"signature"* ]]'
serve rel; rm "$S/claude-code-releases/9.9.9/manifest.json.sig"
out=$(sh "$V" "$B" 2>&1); rc=$?
check "6 signature missing: could not check, exit 3 (not a mismatch)" '[ $rc -eq 3 ] && [[ "$out" == *"download failed"* ]]'
serve rel
out=$(CLAUDE_PLATFORM=linux-arm64 sh "$V" "$B" 2>&1); rc=$?
check "7 platform not in manifest: NOT VERIFIED" '[ $rc -eq 1 ]'
echo x > "$T/plain"
out=$(sh "$V" "$T/plain" 2>&1); rc=$?
check "8 version unknown (not in versions/): usage, exit 2" '[ $rc -eq 2 ]'
out=$(sh "$V" "$T/plain" 9.9.9 2>&1); rc=$?
check "9 version given: checks that file (differs: exit 1)" '[ $rc -eq 1 ]'
check "10 attacker key really differs (test sanity)" '[ "$REL" != "$BAD" ] && [ ${#REL} = 40 ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
