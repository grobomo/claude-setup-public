#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/split_followups.py (#4630): a merged PR's numbered
# '## Split' lines go to delegate once; a second sweep files none; a
# body without the heading files none. Fakes: gh prints a body from
# $BODY_FILE, delegate appends its TEXT to $ROWS.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
cat > "$T/gh" <<'G'
#!/bin/bash
python3 -c 'import json,sys;print(json.dumps({"body":open(sys.argv[1]).read()}))' "$BODY_FILE"
G
cat > "$T/delegate" <<'D'
#!/bin/bash
[ "${2:-}" = --draft ] || exit 9
printf "%s\n" "$1" >> "$ROWS"
D
chmod +x "$T/gh" "$T/delegate"
export GH="$T/gh" SPLIT_DELEGATE="$T/delegate" REPO=OWNER/REPO
export STATE_DIR="$T/state" ROWS="$T/rows" BODY_FILE="$T/body"
cat > "$BODY_FILE" <<'B'
## Plan
1. not a split line
## Split (follow-up cards)
1. Writer for the label path.
2) Fix the alert writer.
3. Clock job for the detector.
## How to test
1. not a split line either
B
rows() { if [ -f "$ROWS" ]; then wc -l < "$ROWS"; else echo 0; fi; }
python3 -I tools/split_followups.py 101 4630 >/dev/null
[ "$(rows)" = 3 ] && ok "3 lines -> 3 rows" || bad "rows $(rows), want 3"
grep -q 'Writer for the label path. (part of #4630, split from PR https://github.com/OWNER/REPO/pull/101)' "$ROWS" \
  && ok "row names card and PR" || bad "row text: $(head -1 "$ROWS")"
grep -q 'RCA: none because' "$ROWS" && ok "RCA note for delegate gate" || bad "no RCA note"
python3 -I tools/split_followups.py 101 4630 >/dev/null
[ "$(rows)" = 3 ] && ok "second run -> 0 new rows" || bad "second run rows $(rows)"
printf '## Plan\n1. one\n## Split\nprose only\n' > "$BODY_FILE"
python3 -I tools/split_followups.py 102 4630 >/dev/null
[ "$(rows)" = 3 ] && ok "no numbered split -> 0 rows" || bad "no-split rows $(rows)"
printf '## Plan\n1. one\n2. two\n' > "$BODY_FILE"
python3 -I tools/split_followups.py 103 4630 >/dev/null
[ "$(rows)" = 3 ] && ok "no heading -> 0 rows" || bad "no-heading rows $(rows)"
# a failed delegate call is retried next sweep
printf '## Split\n1. retry me\n' > "$BODY_FILE"
SPLIT_DELEGATE=false python3 -I tools/split_followups.py 104 4630 >/dev/null
python3 -I tools/split_followups.py 104 4630 >/dev/null
[ "$(grep -c 'retry me' "$ROWS")" = 1 ] && ok "failed line retried once" || bad "retry"
# wiring: the sweep's manager_step calls it (all merge paths use it)
grep -q 'split_followups.file(n, card, body' tools/route-merge-green-prs \
  && ok "manager_step calls split_followups" || bad "not wired"
[ "$(grep -c 'manager_step(who, .*card' tools/route-merge-green-prs)" -ge 2 ] \
  && ok "call sites pass the card" || bad "card not passed"
exit $fail
