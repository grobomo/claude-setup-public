#!/bin/bash
# Offline test for tools/check-main-red (#1592): a red main after a PR
# merge files one revert card; green, pending, non-PR head, repeat and
# AUTO_REVERT_CARD=0 file nothing. M=path overrides the tool (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
M=${M:-"$D/tools/check-main-red"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin"
printf "PUBLIC_REPO=o/p\nREPO=o/board\n" >"$T/board.env"
SHA=$(printf 'a%.0s' $(seq 40))
printf '#!/bin/bash\necho "gh $*" >>"$RT/gh.log"\ncase "$1" in\nrun) if [ "$2" = list ]; then echo $RUNS; else echo "$3" >>"$RT/rerun.log"; fi; exit 0;;\nissue) if [ "$2" = list ]; then [ -e "$RT/healed" ] || printf "5\\tRevert? main red after PR 3\\n"; else : >"$RT/healed"; fi; exit 0;;\nlabel) exit 0;;\nesac\ncase "$2" in\n*check-runs*) printf "%%s\\n%%s\\n" $PEND $FAIL;;\n*commits/main) echo "$SHA $SUBJ";;\n*) exit 1;;\nesac\n' >"$T/bin/gh"
printf '#!/bin/bash\necho "board $*" >>"$RT/board.log"\n' >"$T/bin/board"
printf '#!/bin/bash\nexit 0\n' >"$T/bin/pain"
chmod +x "$T/bin/pain" "$T/bin/gh" "$T/bin/board"
run() { # PEND FAIL SUBJECT [extra env]
  : >"$T/board.log"
  OUT=$(env RT="$T" BOARD_CONFIG="$T/board.env" STATE_DIR="$T/st" BOARD_CMD="$T/bin/board" PAIN_CMD="$T/bin/pain" \
    PATH="$T/bin:$PATH" PEND="$1" FAIL="$2" SHA="$SHA" SUBJ="$3" "${4:-X=1}" bash "$M" 2>&1); RC=$?; BL=$(cat "$T/board.log"); }
# #3377: no failed run found (RUNS empty): card at once, as before.
run 0 0 "Fix x (#7)"
chk "green main: no card" '[ $RC = 0 ] && [ -z "$BL" ]'
run 2 1 "Fix x (#7)"
chk "pending checks: no card" '[ -z "$BL" ]'
run 0 1 "direct push no pr"
chk "head is not a PR merge: no card" '[ -z "$BL" ]'
run 0 1 "Fix x (#7)" AUTO_REVERT_CARD=0
chk "AUTO_REVERT_CARD=0: no card" '[ -z "$BL" ] && [[ $OUT == off:* ]]'
run 0 2 "Fix x (#7)"
chk "red after PR merge: one card naming PR 7" '[ $RC = 0 ] && [[ $BL == *"add Queued"*"PR 7"*"worker-ok"* ]] && [ "$(wc -l <"$T/board.log")" = 1 ]'
run 0 2 "Fix x (#7)"
chk "same head again: no second card" '[ -z "$BL" ] && [[ $OUT == *already* ]]'
# #3377: rerun once first. RUNS = failed workflow run ids of the head.
export RUNS="11 12"; rm -rf "$T/st/main-red" "$T/rerun.log"
run 0 2 "Fix x (#7)"
chk "red head: failed runs rerun once, no card" '[ -z "$BL" ] && [ "$(wc -l <"$T/rerun.log")" = 2 ] && [[ $OUT == *reran* ]]'
run 2 0 "Fix x (#7)"
chk "rerun still pending: no card, no second rerun" '[ -z "$BL" ] && [ "$(wc -l <"$T/rerun.log")" = 2 ]'
run 0 0 "Fix x (#7)"
chk "green after the rerun: no card" '[ -z "$BL" ]'
run 0 1 "Fix x (#7)"
chk "still red after the rerun: card, no second rerun" '[[ $BL == *"add Queued"*"PR 7"* ]] && [ "$(wc -l <"$T/rerun.log")" = 2 ]'
unset RUNS
# #2055: P0 active -> p0-of-N label + title suffix; heal once.
mkdir -p "$T/st"; rm -rf "$T/st/main-red"; echo '{"card": 99}' >"$T/st/P0"
run 0 2 "Fix x (#7)"
chk "(a) P0: new card has label p0-of-99 and suffix" '[[ $BL == *"PR 7 (part of #99)"* ]] && [[ $BL == *"--label p0-of-99"* ]]'
chk "(c) heal: open revert card gets label and suffix" '[[ $(cat "$T/gh.log") == *"issue edit 5 -R o/board --add-label p0-of-99"*"PR 3 (part of #99)"* ]]'
: >"$T/gh.log"; run 0 2 "Fix x (#7)"
chk "(c) second run: no edit" '! grep -q "issue edit" "$T/gh.log"'
# second run: issue list only; label create skipped by its marker (#3405)
chk "(a2) heal calls name the board repo, not the public one" '[ "$(grep -c "^gh \(issue\|label\).*-R o/board" "$T/gh.log")" = 1 ] && ! grep -E "^gh (issue|label)" "$T/gh.log" | grep -q "o/p"'
chk "(b2) check-runs call still names PUBLIC_REPO" 'grep -q "^gh api repos/o/p/commits/" "$T/gh.log"'
# REPO missing: no heal, rc 0
printf "PUBLIC_REPO=o/p\n" >"$T/board2.env"; rm -rf "$T/st/main-red" "$T/healed"; : >"$T/gh.log"
OUT=$(env RT="$T" BOARD_CONFIG="$T/board2.env" STATE_DIR="$T/st" BOARD_CMD="$T/bin/board" PAIN_CMD="$T/bin/pain" PATH="$T/bin:$PATH" PEND=0 FAIL=2 SHA="$SHA" SUBJ="Fix x (#7)" bash "$M" 2>&1); RC=$?
chk "(c2) REPO missing: no issue edit or list, rc 0" '[ $RC = 0 ] && ! grep -qE "^gh (issue|label)" "$T/gh.log"'
# #3405: label create once per repo+label (marker); an empty STATE_DIR makes it again.
rm -rf "$T/st" "$T/healed"; mkdir -p "$T/st"; echo '{"card": 99}' >"$T/st/P0"; : >"$T/gh.log"
run 0 2 "Fix x (#7)"; run 0 2 "Fix x (#7)"
chk "(d) two runs with a P0: one label create" '[ "$(grep -c "^gh label create" "$T/gh.log")" = 1 ]'
rm -rf "$T/st"; mkdir -p "$T/st"; echo '{"card": 99}' >"$T/st/P0"; run 0 2 "Fix x (#7)"
chk "(d2) empty STATE_DIR: label create again" '[ "$(grep -c "^gh label create" "$T/gh.log")" = 2 ]'
rm -rf "$T/st" "$T/healed" "$T/gh.log"; run 0 2 "Fix x (#7)"
chk "(b) no P0: plain title, no p0-of label" '[[ $BL != *"part of"* ]] && [[ $BL != *p0-of* ]] && ! grep -q "issue edit" "$T/gh.log"'
echo "$P passed, $F failed"; [ "$F" = 0 ]
