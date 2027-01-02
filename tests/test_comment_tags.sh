#!/bin/bash
# #1207: every `gh issue comment` / `gh pr comment` call in tools/ and
# modules/ must be preceded (within 25 lines) by a literal speaker tag
# that the readers accept ("[claude]", "[L4 name]", ...: the same shape as
# TAG_RX in tools/secretary and tools/board). A body that starts with
# $tag must get it from a literal, not from `board tag`: that prints the
# bare "[L4]", which readers take as the user's own comment (the tag is
# the only marker, all posts use one account).
# Usage: bash tests/test_comment_tags.sh   (S=DIR scans DIR instead of the repo)
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D}
RX='\[(claude|router|L2|L[1-4] [a-z][a-z0-9-]*)\]'
F=0; N=0
while IFS= read -r f; do
  while IFS=: read -r ln _; do
    N=$((N+1))
    cl=$(sed -n "${ln}p" "$f")
    if grep -Eq '\$\{?tag\b' <<<"$cl"; then
      # the body starts with $tag: its last assignment must be a literal tag
      asg=$(sed -n "1,${ln}p" "$f" | grep -E '(^|[ ;])tag=' | tail -1)
      grep -Eq "tag=\"$RX" <<<"$asg" && continue
    else
      lo=$((ln > 25 ? ln - 25 : 1))
      grep -Eq "$RX" < <(sed -n "${lo},${ln}p" "$f") && continue
    fi
    echo "FAIL  $f:$ln comment without a valid speaker tag (bare [L4]? use \"[L4 name]\")"; F=$((F+1))
  done < <(grep -nE '(^|[ ({;|])(\$\{GH:-gh\}|gh) (issue|pr) comment +["$A-Za-z0-9-]' "$f" | grep -vE '^[0-9]+: *#')
done < <(find "$S/tools" "$S/modules" -type f ! -path '*/tests/*' ! -name '*.md' ! -name 'deny-raw-gh-comment.py' ! -name '*.txt' -print0 2>/dev/null | xargs -0 grep -lE '(issue|pr) comment' 2>/dev/null)
# #5102: Python list-arg calls (gh("pr", "comment", ...) and
# subprocess [gh, "issue", "comment", ...]) need a tag within 25 lines
# before or 4 after (the body is often built on the next lines).
while IFS=: read -r f ln _; do
  N=$((N+1))
  lo=$((ln > 25 ? ln - 25 : 1))
  grep -Eq "$RX" < <(sed -n "${lo},$((ln+4))p" "$f") && continue
  echo "FAIL  $f:$ln python comment call without a valid speaker tag"; F=$((F+1))
done < <(find "$S/tools" "$S/modules" -type f ! -path '*/tests/*' ! -name '*.md' -print0 2>/dev/null | xargs -0 grep -nE '(gh\(|\[gh,) *"(issue|pr)", *"comment"' 2>/dev/null | grep -vE ':[0-9]+: *#')
# #4567: `gh issue close --comment` posts a comment too. Its text must not
# come from issue_tag() (bare "[L4]"), and comment_tag() must match TAG_RX.
while IFS= read -r hit; do
  N=$((N+1))
  echo "FAIL  $hit --comment uses issue_tag() (bare [L4]): use comment_tag()"; F=$((F+1))
done < <(grep -rnE '"--comment", *f"\{issue_tag\(\)\}' "$S/tools" "$S/modules" 2>/dev/null)
for as in "" "L4" "L3 claude2"; do
  N=$((N+1))
  t=$(BOARD_AS="$as" CLAUDE_AGENT=x python3 -I -c '
import importlib.machinery as m, sys
b = m.SourceFileLoader("board", sys.argv[1]).load_module()
print(b.comment_tag() + " Dropped: x")' "$D/tools/board" 2>&1)
  grep -Eq "^$RX Dropped" <<<"$t" || { echo "FAIL  drop comment tag (BOARD_AS='$as'): $t"; F=$((F+1)); }
done
[ "$N" -gt 0 ] || { echo "FAIL  no comment call found: the scan is broken"; F=1; }
echo "checked $N comment calls, $F bad"
[ $F = 0 ]
