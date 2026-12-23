#!/bin/bash
# Tests for tools/post-daily-briefing (#2257): five sections, phone
# width, posts once per day. Fakes for gh, board, secretary; TZ=UTC.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export TZ=UTC STATE_DIR=$T/state BRIEF_CARD=77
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
grep -q "soon 12-21 12:00 soon item" <<<"$OUT"; ok "deadline soon" $?
grep -q "PASSED 12-20 00:00 late item" <<<"$OUT"; ok "deadline passed" $?
grep -q "red on main: unit-tests" <<<"$OUT"; ok "failing check" $?
grep -q "PR 5 " <<<"$OUT"; ok "recent PR" $?
! grep -q "old one" <<<"$OUT"; ok "old PR left out" $?
grep -q "server: added a swap" <<<"$OUT"; ok "changelog row" $?
grep -q "approve: #31" <<<"$OUT"; ok "pending approval" $?
grep -q "asks waiting 2" <<<"$OUT"; ok "open asks" $?
[ -z "$(awk 'length>38' <<<"$OUT")" ]; ok "38 columns" $?
[ ! -e "$POSTS" ]; ok "dry run posts nothing" $?

$P --now $NOW >/dev/null
N=$(grep -c "^say" "$POSTS"); [ "$N" = 1 ]; ok "first call posts" $?
$P --now 2026-12-20T18:00 | grep -q already
ok "same day: says already" $?
N=$(grep -c "^say" "$POSTS"); [ "$N" = 1 ]; ok "same day posts nothing" $?
$P --now 2026-12-21T12:00 >/dev/null
N=$(grep -c "^say" "$POSTS"); [ "$N" = 2 ]; ok "next day posts again" $?

$P --now 2026-12-21T13:00 --force >/dev/null
N=$(grep -c "^say" "$POSTS"); [ "$N" = 3 ]; ok "--force posts again" $?

rm "$STATE_DIR/daily-briefing.last"
printf '#!/bin/bash\nexit 1\n' > "$T/sec"
$P --now $NOW >/dev/null 2>&1
[ ! -e "$STATE_DIR/daily-briefing.last" ]; ok "failed post: no stamp" $?
exit $fail
