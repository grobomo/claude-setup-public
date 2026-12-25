#!/bin/bash
# tests/test_draft_shadow_reply_claims.sh (#2689): claim rules in the
# prompt; refused draft -> second draft printed. Fake claude + check.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/tools/draft-shadow-reply
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
A='ACTION: reply'
check() { if [ "$2" = ok ]; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
# fake claude: call N prints the Nth line of $T/drafts; logs prompt
cat > "$T/claude" <<X
#!/bin/bash
n=\$(cat $T/n 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > $T/n
echo "\$2" > $T/prompt\$n
echo "ACTION: reply"
sed -n "\${n}p" $T/drafts
X
# fake check: refuse a file containing BAD, text on stderr
cat > "$T/chk" <<'X'
#!/bin/bash
if grep -q BAD "$1"; then echo "refused: no evidence entry" >&2; exit 1; fi
exit 0
X
chmod +x "$T/claude" "$T/chk"
run() { rm -f "$T"/n "$T"/prompt*
  printf '%s\n' "$@" > "$T/drafts"
  echo item | env -i PATH="$T:/usr/bin:/bin" DRAFT_CHECK_CMD="$T/chk" \
    python3 -I "$S"; }

out=$(run "BAD first" "clean second"); rc=$?
check "refused then clean prints clean" \
  "$([ "$out" = "$A"$'\n'"clean second" ] && [ $rc = 0 ] && echo ok)"
check "retry prompt has refusal lines" \
  "$(grep -q 'no evidence entry' "$T/prompt2" && echo ok)"

out=$(run "BAD first" "BAD second" 2>"$T/err"); rc=$?
check "both refused: no stdout, exit 1, reason (#2696)" \
  "$([ -z "$out" ] && [ $rc = 1 ] && grep -q 'claim gate refused both drafts: refused: no evidence entry' "$T/err" && echo ok)"

check "both refused: one line per draft with its reason (#2714)" \
  "$(grep -q '^draft-shadow-reply: draft 1 refused: refused: no evidence entry$' "$T/err" && grep -q '^draft-shadow-reply: draft 2 refused: refused: no evidence entry$' "$T/err" && ! grep -q 'BAD' "$T/err" && echo ok)"

# #2714: the REAL tools/check-claims (fake model) on a quote-line draft
cat > "$T/model" <<'X'
#!/bin/bash
if grep -q 'NOEVID' ; then
  echo '{"claims":[{"claim":"The tick NOEVID is fast","quote":"The tick NOEVID is fast","evidence":null}]}'
else echo '{"claims":[]}'; fi
X
chmod +x "$T/model"
real() { rm -f "$T"/n; printf '%s\n' "$1" > "$T/drafts"
  echo item | env -i PATH="$T:/usr/bin:/bin" CHECK_CLAIMS_MODEL="$T/model" \
    CHECK_CLAIMS_STATE="$T/st" python3 -I "$S" 2>"$T/err"; }
good=$'- "Draft only: it never posts." (evidence 1)\n\nEvidence:\n1. tools/draft-shadow-reply'
out=$(real "$good"); rc=$?
check "valid Evidence quote: gate allows, draft printed" \
  "$([ $rc = 0 ] && echo "$out" | grep -q 'never posts' && ! grep -q refused "$T/err" && echo ok)"
out=$(real "The tick NOEVID is fast."); rc=$?
check "no Evidence entry: refused, reason line (real gate)" \
  "$([ $rc = 1 ] && [ -z "$out" ] && grep -q '^draft-shadow-reply: draft 1 refused: refused: no evidence entry: The tick NOEVID is fast$' "$T/err" && echo ok)"

# #2696: a hanging check allows the draft and says so
printf '#!/bin/bash\nexec sleep 300\n' > "$T/hang"; chmod +x "$T/hang"
sed 's/^CHECK_TIMEOUT_S = 90$/CHECK_TIMEOUT_S = 1/' "$S" > "$T/dsr"
rm -f "$T"/n; printf 'hung draft\n' > "$T/drafts"
out=$(echo item | env -i PATH="$T:/usr/bin:/bin" DRAFT_CHECK_CMD="$T/hang" DRAFT_ROLE_FILE="$R/modules/runner/roles/secretary.json" \
  python3 -I "$T/dsr" 2>"$T/err"); rc=$?
check "check hangs: draft printed + timeout line" \
  "$([ "$out" = "$A"$'\n'"hung draft" ] && [ $rc = 0 ] && grep -q 'check timeout after 1 s, draft not checked' "$T/err" && echo ok)"
check "real script says 90 s" \
  "$(grep -q '^CHECK_TIMEOUT_S = 90$' "$S" && echo ok)"

out=$(run "fine first" "other"); rc=$?
check "clean first: one call only" \
  "$([ "$out" = "$A"$'\n'"fine first" ] && [ ! -e "$T/prompt2" ] && echo ok)"

check "rules in prompt" \
  "$(grep -q 'Evidence:' "$T/prompt1" && grep -q 'copied character for character' "$T/prompt1" && grep -q 'I think' "$T/prompt1" && echo ok)"

# #2694: every failure names its cause on stderr, nothing on stdout
cause() { # NAME WANT CLAUDE_BODY [stdin]
  printf '#!/bin/bash\n%s\n' "$3" > "$T/claude"
  err=$(printf '%s' "${4-item}" | env -i PATH="$T:/usr/bin:/bin" \
    DRAFT_CHECK_CMD="$T/chk" ${ROLEF:+DRAFT_ROLE_FILE=$ROLEF} \
    python3 -I "$S" 2>&1 >"$T/out"); rc=$?
  check "$1" "$(echo "$err" | grep -qF "$2" && [ $rc = 1 ] && [ ! -s "$T/out" ] && echo ok)"; }
cause "claude exit: code + last line" "claude exit 3: last words" \
  'echo first >&2; echo "last words" >&2; exit 3'
cause "empty stdout" "claude printed nothing" 'exit 0'
cause "empty stdin" "empty stdin" 'echo x' ""
ROLEF=$T/none.json cause "unreadable role" "unreadable role file" 'echo x'
printf '{"diet":{"tools":[],"setting_sources":""},"permission_mode":"x","time_limit_s":1}' > "$T/r.json"
ROLEF=$T/r.json cause "timeout with limit" "claude timeout after 1 s" 'exec sleep 5'

[ $fails = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
