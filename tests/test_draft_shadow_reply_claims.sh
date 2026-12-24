#!/bin/bash
# tests/test_draft_shadow_reply_claims.sh (#2689): claim rules in the
# prompt; refused draft -> second draft printed. Fake claude + check.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/tools/draft-shadow-reply
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
check() { if [ "$2" = ok ]; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
# fake claude: call N prints the Nth line of $T/drafts; logs prompt
cat > "$T/claude" <<X
#!/bin/bash
n=\$(cat $T/n 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > $T/n
echo "\$2" > $T/prompt\$n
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
  "$([ "$out" = "clean second" ] && [ $rc = 0 ] && echo ok)"
check "retry prompt has refusal lines" \
  "$(grep -q 'no evidence entry' "$T/prompt2" && echo ok)"

out=$(run "BAD first" "BAD second"); rc=$?
check "both refused prints second, exit 0" \
  "$([ "$out" = "BAD second" ] && [ $rc = 0 ] && echo ok)"

out=$(run "fine first" "other"); rc=$?
check "clean first: one call only" \
  "$([ "$out" = "fine first" ] && [ ! -e "$T/prompt2" ] && echo ok)"

check "rules in prompt" \
  "$(grep -q 'Evidence:' "$T/prompt1" && grep -q 'verbatim quote' "$T/prompt1" && grep -q 'opinion' "$T/prompt1" && echo ok)"

[ $fails = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
