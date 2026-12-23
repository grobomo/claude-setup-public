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
pr) echo '[{"number":5,"title":"#9 fresh change","mergedAt":"2026-12-20T08:00:00Z"},{"number":4,"title":"old one","mergedAt":"2026-12-10T08:00:00Z"}]' ;;
esac
F
cat > "$T/board" <<'F'
#!/bin/bash
echo "#31 Deploy tap needed"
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
{"next":3,"items":[
{"id":1,"when":1797854400,"text":"soon item","done":null},
{"id":2,"when":1797724800,"text":"late item","done":null}]}
F
printf '| 2026-12-20 | me | added a swap file | x | yes |\n' > "$T/cl.md"
NOW=2026-12-20T12:00
fail=0
ok() { if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

OUT=$($P --dry-run --now $NOW)
for h in Deadlines Problems "New lessons" Changes Questions; do
  grep -q "== $h ==" <<<"$OUT"; ok "section $h" $?
done
if grep -q "soon 12-21 12:00 soon item" <<<"$OUT"; then ok "deadline soon" 0; else ok "deadline soon" 1; fi
if grep -q "PASSED 12-20 00:00 late item" <<<"$OUT"; then ok "deadline passed" 0; else ok "deadline passed" 1; fi
if grep -q "red on main: unit-tests" <<<"$OUT"; then ok "failing check" 0; else ok "failing check" 1; fi
if grep -q "PR 5 " <<<"$OUT"; then ok "recent PR" 0; else ok "recent PR" 1; fi
if ! grep -q "old one" <<<"$OUT"; then ok "old PR left out" 0; else ok "old PR left out" 1; fi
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

rm "$STATE_DIR/daily-briefing.last"
printf '#!/bin/bash\nexit 1\n' > "$T/sec"
$P --now $NOW >/dev/null 2>&1
if [ ! -e "$STATE_DIR/daily-briefing.last" ]; then ok "failed post: no stamp" 0; else ok "failed post: no stamp" 1; fi
exit $fail
