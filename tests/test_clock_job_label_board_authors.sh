#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #3084: label-board-authors sorts items into user / Claude / unsure,
# skips labelled ones, dry run changes nothing, --apply labels + posts once.
D="$(cd "$(dirname "$0")/.." && pwd)"
TOOL=${TOOL:-$D/tools/label-board-authors}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
no() { echo "FAIL $1"; fail=1; }
cat > "$T/i.json" <<'J'
[{"number":1,"title":"[L4] fix x","body":"","labels":[]},
 {"number":2,"title":"can you add dark mode","body":"please","labels":[]},
 {"number":3,"title":"notes","body":"## Plan\nlong","labels":[]},
 {"number":4,"title":"x","body":"[L4 router] hi","labels":[]},
 {"number":5,"title":"old","body":"","labels":[{"name":"by-claude"}]},
 {"number":6,"title":"a thing","body":"# Heading\ntext","labels":[]},
 {"number":7,"title":"mine","body":"","labels":[{"name":"by-user"}]}]
J
cat > "$T/p.json" <<'J'
[{"number":8,"title":"#1 x","body":"b","headRefName":"claude4/1-x","labels":[]},
 {"number":9,"title":"hi","body":"Co-Authored-By: Claude","labels":[]}]
J
run() { python3 -I "$TOOL" --issues "$T/i.json" --prs "$T/p.json" "$@"; }
o=$(run) || no "dry run exit"
for w in "issue #1 -> by-claude" "issue #2 -> by-user" "issue #3 -> by-claude" \
  "issue #4 -> by-claude" "issue #6 -> author-unsure" "pr #8 -> by-claude" \
  "pr #9 -> by-claude"; do
  echo "$o" | grep -qF "$w" || no "want: $w"
done
echo "$o" | grep -qE "issue #(5|7) " && no "labelled item not skipped"
echo "$o" | grep -qF "Issues: 7 total, user 2, Claude 4, unsure 1" || no "issue counts: $o"
echo "$o" | grep -qF "PRs: 2 total, user 0, Claude 2, unsure 0" || no "pr counts"
echo "$o" | grep -q "dry run" || no "dry run line"
# --apply with fake gh and secretary
cat > "$T/gh" <<'X'
#!/bin/bash
echo "gh $*" >> "$LOG"
[ "$1 $2" = "label list" ] && echo '[{"name":"by-claude"}]'
exit 0
X
cat > "$T/sec" <<'X'
#!/bin/bash
echo "sec $*" >> "$LOG"
X
chmod +x "$T/gh" "$T/sec"
export LOG="$T/log" GH="$T/gh" SECRETARY="$T/sec" STATE_DIR="$T/st" REPO=o/b
run >/dev/null; [ -e "$LOG" ] && no "dry run called gh"
run --apply >/dev/null || no "apply exit"
grep -q "label create by-user" "$LOG" || no "by-user not created"
grep -q "label create by-claude" "$LOG" && no "existing label recreated"
grep -q "issue edit 2 --add-label by-user" "$LOG" || no "issue 2 not labelled"
grep -q "pr edit 8 --add-label by-claude" "$LOG" || no "pr 8 not labelled"
grep -q "edit 5 " "$LOG" && no "labelled item edited"
[ "$(grep -c '^sec say o/b#3084' "$LOG")" = 1 ] || no "want 1 post"
run --apply >/dev/null
[ "$(grep -c '^sec say' "$LOG")" = 1 ] || no "posted twice"
[ $fail = 0 ] && echo "ok all"
exit $fail
