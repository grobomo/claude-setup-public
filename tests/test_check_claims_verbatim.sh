#!/usr/bin/env bash
# Tests #1847: a pure-quote claim found verbatim in its evidence passes
# with no verdict call; the verdict stub always answers "no".
# Usage: bash tests/test_check_claims_verbatim.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
EV="$ROOT/tests/.ccv-ev.$$.tmp"
trap 'rm -rf "$T" "$EV"' EXIT INT TERM
export CHECK_CLAIMS_STATE=$T/st CHECK_CLAIMS_TIMEOUT=4
export PAIN_CMD=true
export CHECK_CLAIMS_MODEL="python3 -I $T/fake.py" LIST_FILE=$T/list.json
cat > "$T/fake.py" <<'PY'
import json, os, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    print(open(os.environ["LIST_FILE"]).read()); sys.exit(0)
open(os.environ["LIST_FILE"] + ".verdicts", "a").write("x\n")
print(json.dumps({"verdict": "no"}))
PY
REL=${EV#"$ROOT/"}
: > "$EV"
for i in $(seq 1 12); do echo "claude$i completed $((i*3)) cards this week, none reopened" >> "$EV"; done
# Build reply + list from lines: each arg is one reply line (its own quote).
mk() {
  printf '%s\n' "$@" > "$T/reply"
  python3 -I - "$REL" "$@" > "$LIST_FILE" <<'PY'
import json, sys
ev, lines = sys.argv[1], sys.argv[2:]
print(json.dumps({"claims": [{"claim": "paraphrase of: " + l, "quote": l, "evidence": ev} for l in lines]}))
PY
  rm -f "$LIST_FILE.verdicts"
}
cc() { python3 -I "$ROOT/tools/check-claims" "$T/reply" 2>"$T/err"; }
verdicts() { cat "$LIST_FILE.verdicts" 2>/dev/null | wc -l; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (err: $(cat "$T/err"))"; fail=$((fail+1)); fi; }
L=(); while IFS= read -r x; do L+=("- \"$x\" (evidence 1)"); done < "$EV"
mk "${L[@]}"
cc; check "12 pure quotes in the file: allow" '[ $? -eq 0 ]'
check "12 pure quotes: no verdict call" '[ "$(verdicts)" = 0 ]'
check "metric row counts 12 verbatim" 'tail -1 "$T/st/flow-claims.jsonl" | grep -q "\"verbatim\": 12"'
mk "${L[@]:0:11}" '- "claude12 completed 99 cards this week, none reopened" (evidence 1)'
cc; check "one quote not in the file: refuse" '[ $? -eq 1 ] && grep -q "evidence says no" "$T/err" && [ "$(grep -c refused "$T/err")" = 1 ]'
mk "X is wrong: \"claude1 completed 3 cards this week, none reopened\""
cc; check "sentence wrapping a found quote: goes to the model, refused" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
mk '- "claude1 completed" (evidence 1)'
cc; check "short quote (<20 chars): goes to the model" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
mk "\"claude2 completed 6 cards this week, none reopened\""
cc; check "bare quote, no bullet or tag: allow" '[ $? -eq 0 ] && [ "$(verdicts)" = 0 ]'
# #2101: a whole line copied from the evidence, no quote marks
SC="- ok: workers idle 3 min while worker-ok cards were queued (claude2 1, claude4 2); limit 30"
printf '%s\n' "# Scorecard" "" "$SC" "- ok: other line that is long enough" > "$EV"
mk "$SC (evidence 1)"
cc; check "whole line copied: allow, no model call" '[ $? -eq 0 ] && [ "$(verdicts)" = 0 ]'
check "whole line counted as verbatim" 'tail -1 "$T/st/flow-claims.jsonl" | grep -q "\"verbatim\": 1"'
mk "- Idle: workers idle 3 min while worker-ok cards were NOT queued (evidence 1)"
cc; check "line with an extra word: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
printf '%s\n' "- ok: 1234" > "$EV"
mk "- ok: 1234 (evidence 1)"
cc; check "short line (<10 after strip): judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
printf '%s\n' "$SC" > "$EV"; EV2=$ROOT/tests/.ccv-ev2.$$.tmp
printf '%s\n' "unrelated text only here" > "$EV2"; trap 'rm -rf "$T" "$EV" "$EV2"' EXIT
printf '%s\n' "$SC" > "$T/reply"
python3 -I -c 'import json,sys;print(json.dumps({"claims":[{"claim":"c","quote":sys.argv[2],"evidence":sys.argv[1]}]}))' "${EV2#"$ROOT/"}" "$SC" > "$LIST_FILE"; rm -f "$LIST_FILE.verdicts"
cc; check "line only in a different entry: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
# #2111: part of an evidence line is not a whole line
printf '%s\n' "Do not run tools/deploy-main as" "root on the host" > "$EV"
mk "- run tools/deploy-main as root on the host (evidence 1)"
cc; check "part of a wrapped evidence line: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
# #2111: a whole line written as a quote, extractor drops the marks
printf '%s\n' "$SC" > "$EV"
SQ=${SC#- }
printf '%s\n' "- \"$SQ\" (evidence 1)" > "$T/reply"
python3 -I -c 'import json,sys;print(json.dumps({"claims":[{"claim":"c","quote":sys.argv[2],"evidence":sys.argv[1]}]}))' "$REL" "$SQ" > "$LIST_FILE"; rm -f "$LIST_FILE.verdicts"
cc; check "whole line in quote marks: allow, no model" '[ $? -eq 0 ] && [ "$(verdicts)" = 0 ]'
# #2468: 10+ chars pass if a whole evidence line, 20+ for a part
printf '%s\n' "passed 25, failed 0" "other" > "$EV"
mk '- "passed 25, failed 0" (evidence 1)'
cc; check "short whole-line quote: allow, no model" '[ $? -eq 0 ] && [ "$(verdicts)" = 0 ]'
mk '- "failed 0" (evidence 1)'
cc; check "8 char quote: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
mk '- "25, failed 0" (evidence 1)'
cc; check "13 char part of a line: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
# #4133: PATH:LINE says: "TEXT" decided in code against that line
SRC=tests/.ccv-src.$$.tmp; trap 'rm -rf "$T" "$EV" "$EV2" "$ROOT/$SRC"' EXIT
for i in $(seq 1 12); do echo "line $i of the source file has this exact sentence"; done > "$ROOT/$SRC"
A="$SRC:3"; B="$SRC:7"
QA="$A says: \"line 3 of the source file has this exact sentence\""
QB="$B says: \"line 7 of the source file has this exact sentence\""
sk() { # reply text $1, quotes $2.. ; entries A and B
  printf '%s\n' "$1" "Evidence: $A, $B" > "$T/reply"
  python3 -I -c 'import json,sys;print(json.dumps({"claims":[{"claim":"c","quote":q,"evidence":sys.argv[1]} for q in sys.argv[2:]]}))' "$A" "${@:2}" > "$LIST_FILE"; rm -f "$LIST_FILE.verdicts"
}
sk "- $QA (evidence 1); $QB (evidence 2)." "$QA" "$QB"
cc; check "two says spans, own entries: allow, no model" '[ $? -eq 0 ] && [ "$(verdicts)" = 0 ]'
check "two says spans: verbatim 2" 'tail -1 "$T/st/flow-claims.jsonl" | grep -q "\"verbatim\": 2"'
N="$A says: \"line 4 of the source file has this exact sentence\""
sk "- $N (evidence 1)" "$N (evidence 1)"
cc; check "text only on a neighbour line: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
sk "- $QB (evidence 1)" "$QB (evidence 1)"
cc; check "path:line is not the entry: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
S="$A says: \"line 3 of\""
sk "- $S (evidence 1)" "$S (evidence 1)"
cc; check "text under MIN_PART: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
W="$QA, but not in prod"
sk "- $W (evidence 1)" "$W (evidence 1)"
cc; check "words after the span: judged" '[ $? -eq 1 ] && [ "$(verdicts)" = 1 ]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
