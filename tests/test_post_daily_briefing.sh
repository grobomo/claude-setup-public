#!/bin/bash
# Tests for tools/post-daily-briefing (#2257): five sections, phone
# width, posts once per day. Fakes for gh, board, secretary; TZ=UTC.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export REPO=o/board TZ=UTC STATE_DIR=$T/state BRIEF_CARD=77
export BRIEF_CHANGELOG=$T/cl.md BRIEF_PAIN_SPOOL=$T/nospool
mkdir -p "$STATE_DIR"
P=${POST_BRIEFING:-tools/post-daily-briefing}
cat > "$T/gh" <<'F'
#!/bin/bash
case "$1" in
run) echo '[{"name":"unit-tests","conclusion":"failure"}]' ;;
pr) if [ "$4" = open ]; then echo '[{"number":8,"title":"#12 (part of #10) broken","statusCheckRollup":[{"conclusion":"FAILURE"}]}]'; else echo '[{"number":5,"title":"#11 fresh change (part of #10)","mergedAt":"2026-12-20T08:00:00Z"},{"number":4,"title":"old one","mergedAt":"2026-12-10T08:00:00Z"}]'; fi ;;
issue) if [ "$2" = view ]; then echo "Rebuild plan"; exit; fi; echo '[{"number":13,"title":"done lately (part of #10)","closedAt":"2026-12-20T09:00:00Z"},{"number":14,"title":"old closed (part of #10)","closedAt":"2026-12-01T09:00:00Z"}]' ;;
esac
F
cat > "$T/board" <<'F'
#!/bin/bash
if [ "$1 $2" = "list Pending approval" ]; then echo "#31 Deploy tap needed"; exit; fi
echo "#10 [Now] Big project"
echo "#11 [Queued] one child (part of #10)"
echo "#12 [Verify] two child (part of #10)"
echo "#20 [Queued] Idle project"
echo "#21 [Queued] Other project"
F
cat > "$T/sec" <<'F'
#!/bin/bash
if [ "$1" = say ]; then echo "$@" >> "$POSTS"; else echo "waiting 2"; fi
F
chmod +x "$T/gh" "$T/board" "$T/sec"
export BRIEF_GH=$T/gh BRIEF_BOARD=$T/board BRIEF_SECRETARY=$T/sec
export POSTS=$T/posts
printf '#!/bin/bash\necho "[{\\"worker\\":\\"a\\",\\"busy\\":${BUSY:-90}}]"\n' > "$T/busy"
chmod +x "$T/busy"
export BRIEF_BUSY=$T/busy
# lesson repo: origin/main with one old and one new lesson
R=$T/repo
git init -q "$R" && cd "$R" && mkdir -p wiki/lessons
git config user.email a@b && git config user.name n
echo "# Lesson: old one (#1)" > wiki/lessons/1-old.md
git add . && GIT_COMMITTER_DATE="2026-12-18T10:00:00Z" git commit -qm a --date=2026-12-18T10:00:00Z
echo "# Lesson: new one (#2)" > wiki/lessons/2-new.md
git add . && GIT_COMMITTER_DATE="2026-12-20T10:00:00Z" git commit -qm b --date=2026-12-20T10:00:00Z
git update-ref refs/remotes/origin/main HEAD
cd "$OLDPWD" || exit 1
export BRIEF_LESSON_REPO=$R
cat > "$STATE_DIR/deadlines.json" <<'F'
{"next":4,"items":[
{"id":1,"when":1798200000,"text":"five days out","card":"11","done":null},
{"id":2,"when":1797465600,"text":"three days back","card":"10","done":1797465700},
{"id":3,"when":1799000000,"text":"far off","card":"21","done":null}]}
F
printf '| 2026-12-20 | me | added a swap file | x | yes |\n' > "$T/cl.md"
NOW=2026-12-20T12:00
fail=0
ok() { if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

OUT=$($P --dry-run --now $NOW)
for h in Projects Problems "New lessons" "Server changes" Questions; do
  grep -q "== $h ==" <<<"$OUT"; ok "section $h" $?
done
P10=$(sed -n "/^- #10 /,/^- #2/p" <<<"$OUT")
if grep -q "next deadline: 12-25 five days out (in 5 d)" <<<"$P10"; then ok "next deadline 5 days out" 0; else ok "next deadline 5 days out" 1; fi
if grep -q "last deadline: 12-17 three days back (met, 3 d ago)" <<<"$P10"; then ok "last deadline 3 days past" 0; else ok "last deadline 3 days past" 1; fi
if grep -q "status: now 0, queued 1, verify 1, closed 24h 1" <<<"$P10"; then ok "project status counts" 0; else ok "project status counts" 1; fi
if grep -q "problems: red PR 8" <<<"$P10"; then ok "project problem" 0; else ok "project problem" 1; fi
if grep -q "changes: PR 5" <<<"$P10"; then ok "project change" 0; else ok "project change" 1; fi
if grep -q "^- quiet: [0-9]* .*#20" <<<"$OUT"; then ok "quiet project listed" 0; else ok "quiet project listed" 1; fi
if grep -q "^- #21 " <<<"$OUT"; then ok "far deadline keeps project" 0; else ok "far deadline keeps project" 1; fi
O23=$($P --dry-run --now 2026-12-23T12:00)
P28=$(sed -n '/^- #1728/,/^  problems/p' <<<"$O23")
if grep -q "next deadline: 01-03 plan Phases 1-4" <<<"$P28" && grep -q "last deadline: 12-22 plan Phase 0" <<<"$P28"; then ok "plan phase dates for 1728" 0; else ok "plan phase dates for 1728" 1; fi
if grep -q "red on main: unit-tests" <<<"$OUT"; then ok "failing check" 0; else ok "failing check" 1; fi
if ! grep -q "PR 4" <<<"$OUT"; then ok "old PR left out" 0; else ok "old PR left out" 1; fi
if grep -q "server: added a swap" <<<"$OUT"; then ok "changelog row" 0; else ok "changelog row" 1; fi
if grep -q "approve: #31" <<<"$OUT"; then ok "pending approval" 0; else ok "pending approval" 1; fi
if grep -q "asks waiting 2" <<<"$OUT"; then ok "open asks" 0; else ok "open asks" 1; fi
LONG="a prose line well past thirty-eight columns wide"
printf '| 2026-12-20 | me | %s | x | yes |\n' "$LONG" > "$T/cl2.md"
if BRIEF_CHANGELOG=$T/cl2.md $P --dry-run --now $NOW | grep -qF "server: $LONG"; then ok "long prose kept whole" 0; else ok "long prose kept whole" 1; fi
if ! grep -q '\.\.$' <<<"$OUT"; then ok "no .. cut" 0; else ok "no .. cut" 1; fi
for a in --help --bogus "--now"; do
  $P $a >/dev/null 2>&1; rc=$?
  if [ "$rc" = 2 ]; then ok "arg $a exits 2" 0; else ok "arg $a exits 2" 1; fi
done
if [ ! -e "$POSTS" ] && [ ! -e "$STATE_DIR/daily-briefing.last" ]; then ok "bad args post nothing" 0; else ok "bad args post nothing" 1; fi
# lessons window: no state -> 24h (only new); old since -> both
if grep -q "new one" <<<"$OUT" && ! grep -q "old one" <<<"$OUT"; then ok "lessons: 24h default" 0; else ok "lessons: 24h default" 1; fi
echo 1797000000 > "$STATE_DIR/daily-briefing.since"
O2=$($P --dry-run --now $NOW)
if grep -q "new one" <<<"$O2" && grep -q "old one" <<<"$O2"; then ok "lessons: since old post" 0; else ok "lessons: since old post" 1; fi
echo 1797753600 > "$STATE_DIR/daily-briefing.since"
O3=$($P --dry-run --now $NOW)
if grep -q "new one" <<<"$O3"; then ok "lessons: since 12-20 06:00" 0; else ok "lessons: since 12-20 06:00" 1; fi
echo 1797764400 > "$STATE_DIR/daily-briefing.since"
O3=$($P --dry-run --now $NOW)
if ! grep -q "new one" <<<"$O3"; then ok "lessons: already reported" 0; else ok "lessons: already reported" 1; fi
rm "$STATE_DIR/daily-briefing.since"
if ! grep -q "fleet busy" <<<"$OUT"; then ok "busy fleet: no problem" 0; else ok "busy fleet: no problem" 1; fi
if BUSY=40 $P --dry-run --now $NOW | grep -q "fleet busy 40%"; then ok "low busy under Problems" 0; else ok "low busy under Problems" 1; fi
if [ ! -e "$POSTS" ]; then ok "dry run posts nothing" 0; else ok "dry run posts nothing" 1; fi

$P --now $NOW >/dev/null
if N=$(grep -c "^say" "$POSTS"); [ "$N" = 1 ]; then ok "first call posts" 0; else ok "first call posts" 1; fi
if grep -q "^say --no-ask --as L4 service o/board#77 " "$POSTS"; then ok "posts as L4 service before the card ref" 0; else ok "posts as L4 service before the card ref" 1; fi
if $P --now 2026-12-20T18:00 | grep -q already; then ok "same day: says already" 0; else ok "same day: says already" 1; fi
if N=$(grep -c "^say" "$POSTS"); [ "$N" = 1 ]; then ok "same day posts nothing" 0; else ok "same day posts nothing" 1; fi
$P --now 2026-12-21T12:00 >/dev/null
if N=$(grep -c "^say" "$POSTS"); [ "$N" = 2 ]; then ok "next day posts again" 0; else ok "next day posts again" 1; fi

$P --now 2026-12-21T13:00 --force >/dev/null
if N=$(grep -c "^say" "$POSTS"); [ "$N" = 3 ]; then ok "--force posts again" 0; else ok "--force posts again" 1; fi

# #2562: deadline first, 24 h activity only, cut cards named
S2=$T/state2 && mkdir -p "$S2"
echo '{"next":2,"items":[{"id":1,"when":1798200000,"text":"due","card":"1728","done":null}]}' > "$S2/deadlines.json"
{ echo '#!/bin/bash'; echo 'echo "#1728 [Now] Late project"'; echo 'echo "#90 [Verify] only verify"'; echo 'echo "#91 [Verify] v child (part of #90)"'
  for i in $(seq 100 124); do echo "echo \"#$i [Now] p$i\""; echo "echo \"#$((i+200)) [Now] c (part of #$i)\""; done; } > "$T/board2"
chmod +x "$T/board2"
O4=$(STATE_DIR=$S2 BRIEF_BOARD=$T/board2 $P --dry-run --now $NOW | sed -n '/== Projects/,/== Problems/p')
if [ "$(grep -m1 '^- #' <<<"$O4")" = "- #1728 Late project" ]; then ok "deadline project first" 0; else ok "deadline project first" 1; fi
if grep -q "^- quiet: .*#90" <<<"$O4"; then ok "verify-only is quiet" 0; else ok "verify-only is quiet" 1; fi
if grep -q "^- +7 more: #118 #119 #120 #121 #122 #123 #124$" <<<"$O4"; then ok "more line names cut cards" 0; else ok "more line names cut cards" 1; fi

# #2572: caps, closed alone, title from gh
cat > "$T/gh3" <<'F'
#!/bin/bash
case "$1" in
run) echo '[]' ;;
pr) if [ "$4" = open ]; then echo '[]'; else
  for i in $(seq 501 530); do printf '%s{"number":%d,"title":"x (part of #50)","mergedAt":"2026-12-20T08:00:00Z"}' "$([ $i = 501 ] && echo '[' || echo ,)" $i; done; echo ']'; fi ;;
issue) if [ "$2" = view ]; then [ "$3" = 50 ] && echo "Parent from gh" || exit 1; exit; fi
  echo '[{"number":61,"title":"a","closedAt":"2026-12-20T09:00:00Z"},{"number":62,"title":"b","closedAt":"2026-12-20T09:00:00Z"},{"number":63,"title":"c","closedAt":"2026-12-20T09:00:00Z"},{"number":64,"title":"k (part of #65)","closedAt":"2026-12-20T09:00:00Z"}]' ;;
esac
F
{ echo '#!/bin/bash'; for i in $(seq 700 739); do echo "echo \"#$i [Queued] q$i\""; done; } > "$T/board3"
chmod +x "$T/gh3" "$T/board3"
S3=$T/state3 && mkdir -p "$S3"
O5=$(STATE_DIR=$S3 BRIEF_GH=$T/gh3 BRIEF_BOARD=$T/board3 $P --dry-run --now $NOW | sed -n '/== Projects/,/== Problems/p')
if grep -q "changes: PR 501, PR 502, PR 503, PR 504, PR 505, +25 more$" <<<"$O5"; then ok "changes capped at 5" 0; else ok "changes capped at 5" 1; fi
if grep -q "^- quiet: 40 #700 .* #709 +30 more$" <<<"$O5"; then ok "quiet: count plus 10" 0; else ok "quiet: count plus 10" 1; fi
if grep -q "^- closed alone: #61 #62 #63$" <<<"$O5" && ! grep -q "^- #6[123] " <<<"$O5"; then ok "closed alone one line" 0; else ok "closed alone one line" 1; fi
if grep -q "^- #50 Parent from gh$" <<<"$O5"; then ok "title from gh" 0; else ok "title from gh" 1; fi
if grep -q "^- #65$" <<<"$O5"; then ok "gh fails: number only" 0; else ok "gh fails: number only" 1; fi
if ! awk 'length>300' <<<"$O5" | grep -q .; then ok "no line over 300" 0; else ok "no line over 300" 1; fi

rm "$STATE_DIR/daily-briefing.last"
printf '#!/bin/bash\nexit 1\n' > "$T/sec"
$P --now $NOW >/dev/null 2>&1
if [ ! -e "$STATE_DIR/daily-briefing.last" ]; then ok "failed post: no stamp" 0; else ok "failed post: no stamp" 1; fi
exit $fail
