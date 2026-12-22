#!/usr/bin/env bash
# Tests for tools/report-ci-health (#960): recorded gh JSON, fake board
# and secretary, no network. S=path overrides the tool (mutation checks).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$HERE/tools/report-ci-health}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
hasnt() { grep -qF -- "$2" <<<"$OUT" && bad "$1: unexpected '$2' in: $OUT" || ok; }
export FIX=$HERE/tests/fixtures/ci-health NOW=1797422400 STATE_DIR=$T/state
export CI_REPO=example/ci-repo REPO=example/board HOME=$T/home
export GH=$T/gh BOARD=$T/board SECRETARY=$T/secretary BLOG=$T/blog
# fake gh: runs list, or the jobs of run N
cat > "$T/gh" <<'X'
#!/bin/bash
[ -n "${GH_FAIL:-}" ] && { echo "${GH_FAIL/#1/boom}" >&2; exit 1; }
if [[ "$*" =~ runs/([0-9]+)/jobs ]]; then cat "$FIX/jobs-${BASH_REMATCH[1]}.json"; else cat "$FIX/runs.json"; fi
X
# fake board: list prints $T/cards; add logs and prints the new card; is-open by file
cat > "$T/board" <<'X'
#!/bin/bash
case $1 in
  list) cat "$CARDS" 2>/dev/null; exit 0 ;;
  add) { echo "ADD $*"; [ "$4" = -F ] && cat "$5"; } >> "$BLOG"; echo "#901 added" ;;
  is-open) [ -e "$T/open$2" ] ;;
esac
X
cat > "$T/secretary" <<'X'
#!/bin/bash
{ echo "SAY $*"; cat "${@: -1}"; } >> "$BLOG"
X
chmod +x "$T/gh" "$T/board" "$T/secretary"
export T CARDS=$T/cards

# 0 no repo known: fails clearly, no gh api call for a guessed name
OUT=$(env -u CI_REPO GH=/nonexistent "$S" 2>&1); rc=$?
[ "$rc" = 1 ] && ok || bad "norepo rc $rc"
has norepo "no repo: set CI_REPO"

# 1 report only: numbers, 38 columns, nothing filed
OUT=$("$S"); rc=$?
[ "$rc" = 0 ] && ok || bad "rc $rc"
has flaky "  runs   8 fail 28.6% flaky  2"
has p90 "  p50 20m p90 20m wait 2m"
has name "!ci / unit"
hasnt old-run "runs   9"
OUT=$("$S" | awk 'length($0) > 38 { print "LONG: " $0 }'); [ -z "$OUT" ] && ok || bad "over 38 cols: $OUT"
[ ! -e "$BLOG" ] && [ ! -e "$STATE_DIR/ci-health.jsonl" ] && ok || bad "report-only wrote something"

# 2 --file: ONE card, the worst job, worker-ok, evidence
OUT=$("$S" --file); has filed "filed #901: [L2] Plan: CI: ci / unit: flaky 2, fail 28.6"
OUT=$(cat "$BLOG")
has label "--label worker-ok"
has link "https://example.test/job/1-unit-1"
has cap "ADD add Queued"
[ "$(grep -c '^ADD' "$BLOG")" = 1 ] && ok || bad "more than one card"
[ -s "$STATE_DIR/ci-health.jsonl" ] && ok || bad "no snapshot stored"

# 3 no twin: an open card names the job -> the next job is filed
rm -rf "$STATE_DIR" "$BLOG"
echo '#50 [Queued] [L2] Plan: CI: ci / unit: flaky 2 {worker-ok}' > "$CARDS"
OUT=$("$S" --file); has next "filed #901: [L2] Plan: CI: ci / slow: p90 1200"
# a Done card is not a twin
rm -rf "$STATE_DIR" "$BLOG"
echo '#50 [Done] [L2] Plan: CI: ci / unit: flaky 2' > "$CARDS"
OUT=$("$S" --file); has done-ok "CI: ci / unit"
# all worst jobs have an open card
rm -rf "$STATE_DIR" "$BLOG"
printf '#50 [Queued] CI: ci / unit\n#51 [Now] CI: ci / slow\n' > "$CARDS"
OUT=$("$S" --file); has all "already have an open card"
[ ! -e "$BLOG" ] && ok || bad "filed a twin"
rm -f "$CARDS"

# 4 trend: a snapshot a week old is shown
rm -rf "$STATE_DIR"; mkdir -p "$STATE_DIR"
echo '{"t":1796817600,"units":{"ci / unit":{"n":6,"fail":5.0,"flaky":0,"p90":280}}}' > "$STATE_DIR/ci-health.jsonl"
OUT=$("$S"); has trend "  was fail 5.0% flaky 0 p90 5m"
has nodata "was: no data a week ago"  # the other jobs
echo '{"t":1797336000,"units":{"ci / unit":{"n":6,"fail":1.0,"flaky":0,"p90":280}}}' > "$STATE_DIR/ci-health.jsonl"
OUT=$("$S"); hasnt yesterday "was fail 1.0%"

# 5 closed card, job no better -> one comment; improved -> none
rm -rf "$STATE_DIR" "$BLOG"; mkdir -p "$STATE_DIR"
echo '{"t":1796817600,"filed":{"key":"ci / unit","card":70,"m":{"flaky":2,"fail":20.0}}}' > "$STATE_DIR/ci-health.jsonl"
echo '{"t":1796817600,"filed":{"key":"ci / slow","card":71,"m":{"p90":2400}}}' >> "$STATE_DIR/ci-health.jsonl"
touch "$T/open72" "$T/open901"; echo '{"t":1796817600,"filed":{"key":"ci / lint","card":72,"m":{"p90":2400}}}' >> "$STATE_DIR/ci-health.jsonl"
"$S" --file >/dev/null; OUT=$(cat "$BLOG")
has say "SAY say example/board#70 -F"
has worse "#70 is closed but 'ci / unit' did not improve: flaky 2 (was 2), fail 28.6 (was 20.0)"
hasnt improved "#71 is closed"
hasnt open "#72 is closed"
"$S" --file >/dev/null; OUT=$(grep -c '^SAY' "$BLOG"); [ "$OUT" = 1 ] && ok || bad "commented twice: $OUT"

# 6 thresholds: the limits are in one place and exact
OUT=$(python3 -I -c '
import sys, importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("rch", sys.argv[1]); sp = u.spec_from_loader("rch", l)
r = u.module_from_spec(sp); l.exec_module(r)
b = {"flaky": 0, "main_n": 10, "fail": 10.0, "p90": 900}
print(r.problems(b))
print(r.problems(dict(b, flaky=1)), r.problems(dict(b, flaky=2)))
print(r.problems(dict(b, fail=10.1)), r.problems(dict(b, fail=50.0, main_n=4)))
print(r.problems(dict(b, p90=901)))' "$S")
has none "[]"
has flaky "[] [('flaky', 2"
has fail "[('fail', 10.1"
has few "[('fail', 10.1, '> 10 % on main')] []"
has p90 "[('p90', 901"

# 7 gh failure, bad usage
OUT=$(GH_FAIL=1 "$S" 2>&1); rc=$?; [ "$rc" = 1 ] && ok || bad "gh fail rc $rc"
has msg "gh failed: boom"
# 7b a GitHub blip exits 75 (the runner retries); auth stays 1 (#2207)
OUT=$(GH_FAIL="gh: Server Error (HTTP 502)" "$S" 2>&1); rc=$?
[ "$rc" = 75 ] && ok || bad "HTTP 502 rc $rc: $OUT"
OUT=$(GH_FAIL="dial tcp: i/o timeout" "$S" 2>&1); rc=$?
[ "$rc" = 75 ] && ok || bad "timeout rc $rc: $OUT"
OUT=$(GH_FAIL="gh: Bad credentials (HTTP 401)" "$S" 2>&1); rc=$?
[ "$rc" = 1 ] && ok || bad "HTTP 401 rc $rc: $OUT"
# 7c a blip in the repo lookup (CI_REPO unset) retries too; auth stays 1 (#2211)
OUT=$(env -u CI_REPO GH_FAIL="gh: Server Error (HTTP 502)" "$S" 2>&1); rc=$?
[ "$rc" = 75 ] && ok || bad "lookup 502 rc $rc: $OUT"
OUT=$(env -u CI_REPO GH_FAIL="gh: Bad credentials (HTTP 401)" "$S" 2>&1); rc=$?
[ "$rc" = 1 ] && ok || bad "lookup 401 rc $rc: $OUT"
has lookup401 "no repo: set CI_REPO"
"$S" --foo >/dev/null 2>&1; [ $? = 2 ] && ok || bad "usage rc"
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
