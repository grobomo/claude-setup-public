#!/bin/bash
# tests/test_draft_shadow_reply_timeout.sh (#3012): limits scaled by
# env. A slow first draft inside DRAFT_TIMEOUT_S passes; a refusal
# with too little budget left skips draft 2 with one stderr line.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/tools/draft-shadow-reply
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
check() { if [ "$2" = ok ]; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
# fake claude: sleeps SLEEP s, counts calls, prints line N of drafts
cat > "$T/claude" <<Y
#!/bin/bash
n=\$(cat $T/n 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > $T/n
sleep "\${SLEEP:-0}"
echo "ACTION: reply"
sed -n "\${n}p" $T/drafts
Y
cat > "$T/chk" <<'Y'
#!/bin/bash
if grep -q BAD "$1"; then echo "refused: no evidence" >&2; exit 1; fi
Y
chmod +x "$T/claude" "$T/chk"
# run SLEEP DRAFT BUDGET drafts...  (CHECK_TIMEOUT_S fixed at 0.5)
run() { rm -f "$T/n"; sl=$1 dr=$2 bu=$3; shift 3
  printf '%s\n' "$@" > "$T/drafts"
  echo item | env -i PATH="$T:/usr/bin:/bin" DRAFT_CHECK_CMD="$T/chk" \
    SLEEP="$sl" DRAFT_TIMEOUT_S="$dr" CHECK_TIMEOUT_S=0.5 \
    DRAFT_BUDGET_S="$bu" python3 -I "$S" 2>"$T/err"; }

# old limit scaled: 1.0 s timeout; draft takes 1.2 s; new 1.7 s passes
out=$(run 1.2 1.7 3.9 "good"); rc=$?
check "slow first draft inside the new limit passes" \
  "$([ $rc = 0 ] && [ "$out" = $'ACTION: reply\ngood' ] && echo ok)"
check "draft time line carries prompt size" \
  "$(grep -Eq '^draft time [0-9]+ s ok, prompt [0-9]+ chars$' "$T/err" && echo ok)"

# refusal after 1.2 s; left 3.9-1.2=2.7 >= 1.7+0.5: draft 2 runs
out=$(run 1.2 1.7 3.9 "BAD" "clean"); rc=$?
check "enough budget: second draft runs" \
  "$([ $rc = 0 ] && [ "$(cat "$T/n")" = 2 ] && echo ok)"

# budget 3.0: left ~1.8 < 2.2: skip, one line, claude called once
out=$(run 1.2 1.7 3.0 "BAD" "clean"); rc=$?
check "too little budget: skip line, exit 1, one call" \
  "$([ $rc = 1 ] && [ -z "$out" ] && [ "$(cat "$T/n")" = 1 ] && [ "$(grep -c 'draft 2 skipped: [0-9]* s left, need 2 s' "$T/err")" = 1 ] && echo ok)"

check "real defaults: draft 170 s, budget 390 s" \
  "$(grep -q '_limit("DRAFT_TIMEOUT_S", 170)$' "$S" && grep -q '_limit("DRAFT_BUDGET_S", 390)' "$S" && echo ok)"

echo "fails=$fails"
[ "$fails" = 0 ]
