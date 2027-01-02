#!/bin/bash
# Test (#3967): update-wiki-daily with fake gh and claude, a real temp repo.
# A merge day gives one PR naming each merged PR; a day with no merges gives
# no PR; a page no merge touched stays byte-identical; code is never kept.
# The owner loop moved to tend-wiki-daily-prs (#4329).
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d/update-wiki-daily
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J" ] && bash -n "$J" && ok "job executable, syntax" || no "job missing or bad syntax"
sed -n 2p "$J" | grep -q '^# Clock user job (#' && ok "line 2 header" || no "line 2 header"
python3 -I - "$J.json" <<'PY' && ok "manifest" || no "manifest"
import json, sys
m = json.load(open(sys.argv[1]))
assert m["at"] == "22:30" and m["tz"] == "America/Chicago" and m["timeout"] == 60, m
PY
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
git init -q --bare "$T/origin.git"
git init -q -b main "$T/repo"
cd "$T/repo" || exit 1
mkdir -p modules/foo/sub modules/bar wiki/howto
echo "foo readme" > modules/foo/README.md
echo "bar readme" > modules/bar/README.md
printf 'run modules/foo/sub/x.sh\n' > wiki/howto/use-foo.md
echo "untouched howto" > wiki/howto/other.md
echo "code" > modules/foo/sub/x.sh
git add -A; git commit -qm init; git remote add origin "$T/origin.git"; git push -q origin main
# fake gh: pr list prints the fixture, pr create logs the body
cat > "$T/gh" <<'SH'
#!/bin/bash
if [ "$1 $2" = "pr list" ]; then
  case " $* " in
    *" --state open "*) [ -n "${OPENFAIL:-}" ] && exit 1; cat "${OPENFX:-/dev/null}" 2>/dev/null || echo '[]';;
    *) cat "$FIXTURE";;
  esac
elif [ "$1 $2" = "pr close" ]; then echo "$*" >> "$PRLOG.close"
elif [ "$1 $2" = "pr create" ]; then
  while [ $# -gt 0 ]; do [ "$1" = --title ] && echo "$2" > "$PRLOG.title"; [ "$1" = --body-file ] && cp "$2" "$PRLOG.$$"; shift; done
  echo created >> "$PRLOG.count"
fi
SH
# fake claude: edits a listed page and (badly) a code file
cat > "$T/claude" <<'SH'
#!/bin/bash
echo ran >> "$PRLOG.claude"
[ -n "${NOEDIT:-}" ] && exit 0
echo "claude was here" >> modules/foo/README.md
echo "claude was here" >> wiki/howto/use-foo.md
echo "bad" >> modules/foo/sub/x.sh
SH
chmod +x "$T/gh" "$T/claude"
export GH=$T/gh UPDATE_WIKI_DAILY_CLAUDE=$T/claude UPDATE_WIKI_DAILY_LAUNCH=env
export UPDATE_WIKI_DAILY_REPO=$T/repo UPDATE_WIKI_DAILY_DATE=2027-03-10 PRLOG=$T/pr TMPDIR=$T FIXTURE=$T/fx.json
cp wiki/howto/other.md "$T/other.before"; cp modules/bar/README.md "$T/bar.before"
# merges: two today (Chicago), one the day before, one wiki-daily
cat > "$T/fx.json" <<'JS'
[{"number":11,"title":"first change","createdAt":"2027-03-10T10:00:00Z","mergedAt":"2027-03-10T15:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]},
 {"number":12,"title":"second change","createdAt":"2027-03-10T10:00:00Z","mergedAt":"2027-03-11T03:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]},
 {"number":13,"title":"before last wiki-daily","createdAt":"2027-03-09T00:00:00Z","mergedAt":"2027-03-10T03:00:00Z","files":[{"path":"modules/bar/y"}]},
 {"number":14,"title":"wiki-daily: wiki pages for PRs merged 2027-03-09","createdAt":"2027-03-10T04:00:00Z","mergedAt":"2027-03-10T05:00:00Z","files":[{"path":"modules/foo/README.md"}]}]
JS
bash "$J" > "$T/out1" 2>&1
[ "$(wc -l < "$T/pr.count" 2>/dev/null)" = 1 ] && ok "merge day: exactly one PR" || no "merge day: PR count $(cat "$T/pr.count" 2>&1)"
b=$(cat "$T"/pr.[0-9]* 2>/dev/null)
echo "$b" | grep -q '#11 first change' && echo "$b" | grep -q '#12 second change' && ok "body names each merged PR" || no "body misses a PR"
echo "$b" | grep -qE '#13|#14' && no "body names a PR before the last wiki-daily PR" || ok "PRs before the last wiki-daily PR not named"
cmp -s "$T/other.before" "$T/origin.git/../repo/wiki/howto/other.md" && ok "untouched howto byte-identical" || no "untouched howto changed"
cmp -s "$T/bar.before" modules/bar/README.md && ok "untouched module README byte-identical" || no "bar README changed"
git --git-dir="$T/origin.git" show wiki-daily-2027-03-10:modules/foo/README.md | grep -q "claude was here" && ok "listed page edited on the branch" || no "listed page not edited"
git --git-dir="$T/origin.git" show wiki-daily-2027-03-10:modules/foo/sub/x.sh | grep -q bad && no "code edit kept" || ok "code edit dropped"
git --git-dir="$T/origin.git" show wiki-daily-2027-03-10:wiki/howto/other.md | cmp -s - "$T/other.before" && ok "branch keeps other howto identical" || no "branch changed other howto"
git --git-dir="$T/origin.git" show wiki-daily-2027-03-10:modules/bar/README.md | cmp -s - "$T/bar.before" && ok "branch keeps bar README identical" || no "branch changed bar README"
# the title must name a card the way tools/approve-pr reads it (#4317)
python3 -I - "$R/tools" "$(cat "$T/pr.title" 2>/dev/null)" <<'PY' && ok "title passes card_of (3967)" || no "title has no card number: $(cat "$T/pr.title" 2>&1)"
import sys
sys.path.insert(0, sys.argv[1])
import card_blocked
assert card_blocked.card_of(sys.argv[2]) == "3967", sys.argv[2]
PY
# missed day (#4947): last wiki-daily PR opened 03-05, PRs merged 03-08 and 03-09 are both covered on 03-10
rm -f "$T"/pr.*; git -C "$T/repo" checkout -q -- . ; git -C "$T/origin.git" branch -q -D wiki-daily-2027-03-10
cat > "$T/fx.json" <<'JS'
[{"number":51,"title":"old day one","createdAt":"2027-03-07T10:00:00Z","mergedAt":"2027-03-08T15:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]},
 {"number":52,"title":"old day two","createdAt":"2027-03-08T10:00:00Z","mergedAt":"2027-03-09T15:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]},
 {"number":53,"title":"wiki-daily: old","createdAt":"2027-03-05T10:00:00Z","mergedAt":"2027-03-06T15:00:00Z","files":[]},
 {"number":54,"title":"too early","createdAt":"2027-03-04T10:00:00Z","mergedAt":"2027-03-05T08:00:00Z","files":[{"path":"modules/bar/y"}]}]
JS
bash "$J" > "$T/out6" 2>&1
b=$(cat "$T"/pr.[0-9]* 2>/dev/null)
echo "$b" | grep -q '#51 old day one' && echo "$b" | grep -q '#52 old day two' && ! echo "$b" | grep -q '#54' && ok "missed day: both days covered, nothing older" || no "catch-up body: $b $(cat "$T/out6")"
# an open wiki-daily PR: no second one
rm -f "$T"/pr.*; git -C "$T/origin.git" branch -q -D wiki-daily-2027-03-10
echo '[{"headRefName":"wiki-daily-2027-03-08"}]' > "$T/open.json"
OPENFX=$T/open.json bash "$J" > "$T/out7" 2>&1
[ ! -e "$T/pr.count" ] && grep -q 'open wiki-daily PR exists' "$T/out7" && ok "open wiki-daily PR: no second PR" || no "second PR: $(cat "$T/out7")"
# conflict regen: the branch is force-updated from main, the PR stays (no create)
git -C "$T/repo" checkout -q -b stale main; echo stale > modules/foo/README.md; git commit -qam stale; git push -q origin stale:wiki-daily-stale
git -C "$T/repo" checkout -q main
bash "$J" --regen wiki-daily-stale > "$T/out8" 2>&1
git --git-dir="$T/origin.git" show wiki-daily-stale:modules/foo/README.md | grep -q "claude was here" && ! git --git-dir="$T/origin.git" show wiki-daily-stale:modules/foo/README.md | grep -q '^stale' && ok "regen: branch rebuilt from main, force-updated" || no "regen: $(cat "$T/out8")"
[ ! -e "$T/pr.count" ] && [ ! -e "$T/pr.close" ] && ok "regen: no new PR, no close" || no "regen opened or closed a PR"
# regen with nothing left to change: the PR is closed
NOEDIT=1 bash "$J" --regen wiki-daily-stale > "$T/out9" 2>&1
grep -q '^pr close wiki-daily-stale ' "$T/pr.close" 2>/dev/null && ok "regen with no change: PR closed" || no "regen no-change: $(cat "$T/out9")"
# no merges
rm -f "$T"/pr.*; echo '[]' > "$T/fx.json"
UPDATE_WIKI_DAILY_DATE=2027-03-11 bash "$J" > "$T/out2" 2>&1
[ ! -e "$T/pr.count" ] && ok "no merges: no PR" || no "no merges but a PR was made"
[ ! -e "$T/pr.claude" ] && ok "no merges: claude not started" || no "claude started on a day with no merges"
grep -q 'wiki-daily: nothing to update' "$T/out2" && ok "no merges: logs nothing to update" || no "no log line: $(cat "$T/out2")"
# merges but the run changes nothing
cat > "$T/fx.json" <<'JS'
[{"number":21,"title":"quiet","createdAt":"2027-03-12T10:00:00Z","mergedAt":"2027-03-12T15:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]}]
JS
NOEDIT=1 UPDATE_WIKI_DAILY_DATE=2027-03-12 bash "$J" > "$T/out3" 2>&1
[ ! -e "$T/pr.count" ] && grep -q 'nothing to update' "$T/out3" && ok "no page change: no PR" || no "PR for an unchanged wiki"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
