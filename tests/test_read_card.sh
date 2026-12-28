#!/usr/bin/env bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Tests for tools/read-card (#648): reactions are printed.
# Usage: bash tests/test_read_card.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf 'REPO=owner1/repo1\n' > "$T/board.env"
# fake gh api: a card, one comment (id 7) with a +1 from the owner and
# a heart from a worker; the card itself has a rocket from a worker.
cat > "$T/gh" <<'EOS'
#!/bin/sh
[ -n "${ARGLOG:-}" ] && echo "$*" >> "$ARGLOG"
for a; do p=$a; done; p=${p%%\?*}
case $p in
  repos/owner1/repo1/issues/5) echo '[{"title":"T","body":"B","user":{"login":"owner1"}}]' ;;
  repos/owner1/repo1/issues/5/reactions) echo '[[{"content":"rocket","user":{"login":"claude5"}}]]' ;;
  repos/owner1/repo1/issues/5/comments) echo '[[{"id":7,"body":"[L2 support] summary","user":{"login":"owner1"}}]]' ;;
  repos/owner1/repo1/issues/comments/7/reactions) echo '[[{"content":"+1","user":{"login":"owner1"}},{"content":"heart","user":{"login":"claude3"}}]]' ;;
  *) echo "bad path $p" >&2; exit 1 ;;
esac
EOS
chmod +x "$T/gh"
export BOARD_CONFIG=$T/board.env GH=$T/gh
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
out=$("$ROOT/tools/read-card" 5 2>&1); rc=$?
check "1 owner +1 on a comment prints '+1 by you'" '[ $rc -eq 0 ] && [[ "$out" == *"reaction: +1 by you"* ]]'
check "2 worker reaction prints its login" '[[ "$out" == *"reaction: heart by claude3"* ]]'
check "3 card reaction and body and comment shown" '[[ "$out" == *"rocket by claude5"* && "$out" == *"B"* && "$out" == *"[L2 support] summary"* ]]'
check "4 +1 line sits under the comment, not the body" '[[ "$out" == *"summary"*"+1 by you"* ]]'
out=$("$ROOT/tools/read-card" 2>&1); rc=$?
check "5 no argument exits 2" '[ $rc -eq 2 ]'
out=$("$ROOT/tools/read-card" x 2>&1); rc=$?
check "6 non-number exits 2" '[ $rc -eq 2 ]'
cat > "$T/gh404" <<'EOS'
#!/bin/sh
echo "gh: Not Found (HTTP 404)" >&2; exit 1
EOS
chmod +x "$T/gh404"
out=$(GH=$T/gh404 "$ROOT/tools/read-card" 5 2>&1); rc=$?
check "7 404 explains the token limit, exit 1 (#713)" '[ $rc -eq 1 ] && [[ "$out" == *"token cannot read the board repo"* ]]'
# B9b (#1688): repo resolver. Fake gh: card 5 in repo1 (above); card 8
# only in mgr; card 9 in both. "gh issue view N --repo R" = lookup.
cat > "$T/ghm" <<'EOS'
#!/bin/sh
echo "$*" >> "$GHLOG"
if [ "$1" = issue ]; then
  case "$3 $5" in
    "8 owner1/mgr"|"9 owner1/mgr"|"9 owner1/repo1"|"5 owner1/repo1") exit 0 ;;
  esac
  exit 1
fi
for a; do p=$a; done; p=${p%%\?*}
case $p in
  repos/*/issues/[0-9]) echo '[{"title":"T@'"${p%/issues/*}"'","body":"B","user":{"login":"o"}}]' ;;
  *) echo '[]' ;;
esac
EOS
chmod +x "$T/ghm"
export GHLOG=$T/ghlog
run() { : > "$GHLOG"; GH=$T/ghm "$ROOT/tools/read-card" "$@" 2>&1; }
out=$(run 5); rc=$?
check "8 bare N, no MANAGER_REPO: worker repo, old format, no lookup" '[ $rc -eq 0 ] && [[ "$out" == "Card #5: T@repos/owner1/repo1"* ]] && ! grep -q "issue view" "$GHLOG"'
export MANAGER_REPO=owner1/mgr
out=$(run 8); rc=$?
check "9 bare N only in manager repo: read there, full ref" '[ $rc -eq 0 ] && [[ "$out" == "Card owner1/mgr#8: T@repos/owner1/mgr"* ]]'
out=$(run 9); rc=$?
check "10 bare N in both: exit 2, names both refs" '[ $rc -eq 2 ] && [[ "$out" == *"owner1/repo1#9"* && "$out" == *"owner1/mgr#9"* ]] && ! grep -q "issues/9" "$GHLOG"'
out=$(run owner1/mgr#9); rc=$?
check "11 full ref: that repo, no lookup" '[ $rc -eq 0 ] && [[ "$out" == "Card owner1/mgr#9: "* ]] && ! grep -q "issue view" "$GHLOG"'
out=$(run '#5'); rc=$?
check "12 #N only in worker repo: worker repo, full ref" '[ $rc -eq 0 ] && [[ "$out" == "Card owner1/repo1#5: "* ]]'
unset MANAGER_REPO
# #2470: 50 comments, 2 with reactions (ids 10, 20): 2 reaction calls,
# not 50, and the output equals a run where no comment has the field.
cat > "$T/gh50" <<'EOS'
#!/bin/sh
echo "$*" >> "$GHLOG"
for a; do p=$a; done; p=${p%%\?*}
case $p in
  */issues/6) echo '[{"title":"T","body":"B","user":{"login":"o"}}]' ;;
  */issues/6/reactions) echo '[[]]' ;;
  */issues/6/comments)
    printf '[['; i=1
    while [ $i -le 50 ]; do
      [ $i -gt 1 ] && printf ','
      n=0; case $i in 10|20) n=1 ;; esac
      if [ "$NOFIELD" = 1 ]; then r=''
      else r=',"reactions":{"total_count":'$n'}'; fi
      printf '{"id":%s,"body":"c%s","user":{"login":"w"}%s}' $i $i "$r"
      i=$((i+1))
    done; echo ']]' ;;
  */comments/10/reactions|*/comments/20/reactions)
    echo '[[{"content":"+1","user":{"login":"owner1"}}]]' ;;
  */comments/*/reactions) echo '[[]]' ;;
esac
EOS
chmod +x "$T/gh50"
rc50() { grep -c 'comments/[0-9]*/reactions' "$GHLOG"; }
: > "$GHLOG"; new=$(GH=$T/gh50 "$ROOT/tools/read-card" 6 2>&1); n_new=$(rc50)
: > "$GHLOG"; old=$(NOFIELD=1 GH=$T/gh50 "$ROOT/tools/read-card" 6 2>&1); n_old=$(rc50)
out="calls $n_new/$n_old"
check "13 50 comments, 2 with reactions: 2 calls (#2470)" '[ "$n_new" -eq 2 ]'
check "14 no reactions field: every comment still called" '[ "$n_old" -eq 50 ]'
check "15 output same as with every call made" '[ "$new" = "$old" ] && [ "$(grep -c "+1 by you" <<<"$new")" -eq 2 ]'
# #3579: a quoting comment shows its own lines first.
cat > "$T/ghq" <<'EOS'
#!/bin/sh
for a; do p=$a; done; p=${p%%\?*}
case $p in
  */issues/4) echo '[{"title":"T","body":"B","user":{"login":"o"}}]' ;;
  */issues/4/comments)
    if [ "$MODE" = plain ]; then b='hello\nworld'
    elif [ "$MODE" = allq ]; then b='> a\n> b'
    else b='[user1] > quoted plan line'; i=0
      while [ $i -lt 40 ]; do b="$b\n> q$i"; i=$((i+1)); done
      b="$b\nplease resume the workers"; fi
    printf '[[{"id":1,"body":"%s","user":{"login":"w"},"reactions":{"total_count":0}}]]\n' "$b" ;;
  *) echo '[[]]' ;;
esac
EOS
chmod +x "$T/ghq"
out=$(GH=$T/ghq "$ROOT/tools/read-card" 4 2>&1)
after=$(sed -n '/^\[comment by w\]/,$p' <<<"$out" | sed -n '2,4p')
check "16 quoting comment: OWN WORDS in first 3 lines" '[[ "$after" == *"OWN WORDS (not the quote):"* && "$after" == *"please resume the workers"* ]]'
check "17 full body still follows" '[[ "$out" == *"> q39"* ]]'
out=$(MODE=plain GH=$T/ghq "$ROOT/tools/read-card" 4 2>&1)
check "18 no quote: no OWN WORDS, same as before" '[[ "$out" != *"OWN WORDS"* && "$out" == *"[comment by w]"$'"'"'\n'"'"'"hello"* ]]'
out=$(MODE=allq GH=$T/ghq "$ROOT/tools/read-card" 4 2>&1)
check "19 all-quote comment: no OWN WORDS" '[[ "$out" != *"OWN WORDS"* && "$out" == *"> b"* ]]'
# #3612: ask for 100 per page (30 is the default: 3x the requests).
export ARGLOG=$T/argv; : > "$ARGLOG"
out=$("$ROOT/tools/read-card" 5 2>&1)
unset ARGLOG
check "20 comments path ends in /issues/5/comments?per_page=100" 'grep -q "/issues/5/comments?per_page=100\$" "$T/argv"'
check "21 issue and comment reactions ask per_page=100" 'grep -q "/issues/5/reactions?per_page=100\$" "$T/argv" && grep -q "/issues/comments/7/reactions?per_page=100\$" "$T/argv"'
check "22 output equals the file made with the old read-card" '[ "$out" = "$(cat "$ROOT/tests/fixtures/read-card-5.expected")" ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
