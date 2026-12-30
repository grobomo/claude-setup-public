#!/bin/bash
# Test (#3967): update-wiki-daily with fake gh and claude, a real temp repo.
# A merge day gives one PR naming each merged PR; a day with no merges gives
# no PR; a page no merge touched stays byte-identical; code is never kept.
# Owner loop (#3957 card 7): a conflicted wiki-daily PR 2 h old is rebased
# and pushed once; one 25 h old is closed once with a reason; a clean one
# 2 h old gets nothing; a rebase that stops closes the PR; gh failing on
# the open list does not stop the daily run.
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
[{"number":11,"title":"first change","mergedAt":"2027-03-10T15:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]},
 {"number":12,"title":"second change","mergedAt":"2027-03-11T03:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]},
 {"number":13,"title":"yesterday","mergedAt":"2027-03-10T03:00:00Z","files":[{"path":"modules/bar/y"}]}]
JS
bash "$J" > "$T/out1" 2>&1
[ "$(wc -l < "$T/pr.count" 2>/dev/null)" = 1 ] && ok "merge day: exactly one PR" || no "merge day: PR count $(cat "$T/pr.count" 2>&1)"
b=$(cat "$T"/pr.[0-9]* 2>/dev/null)
echo "$b" | grep -q '#11 first change' && echo "$b" | grep -q '#12 second change' && ok "body names each merged PR" || no "body misses a PR"
echo "$b" | grep -q '#13' && no "body names a PR from another day" || ok "other day's PR not named"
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
# no merges
rm -f "$T"/pr.*; echo '[]' > "$T/fx.json"
UPDATE_WIKI_DAILY_DATE=2027-03-11 bash "$J" > "$T/out2" 2>&1
[ ! -e "$T/pr.count" ] && ok "no merges: no PR" || no "no merges but a PR was made"
[ ! -e "$T/pr.claude" ] && ok "no merges: claude not started" || no "claude started on a day with no merges"
grep -q 'wiki-daily: nothing to update' "$T/out2" && ok "no merges: logs nothing to update" || no "no log line: $(cat "$T/out2")"
# merges but the run changes nothing
cat > "$T/fx.json" <<'JS'
[{"number":21,"title":"quiet","mergedAt":"2027-03-12T15:00:00Z","files":[{"path":"modules/foo/sub/x.sh"}]}]
JS
NOEDIT=1 UPDATE_WIKI_DAILY_DATE=2027-03-12 bash "$J" > "$T/out3" 2>&1
[ ! -e "$T/pr.count" ] && grep -q 'nothing to update' "$T/out3" && ok "no page change: no PR" || no "PR for an unchanged wiki"
# owner loop: real branches on origin, fake open-PR list
cat > "$T/origin.git/hooks/update" <<'SH'
#!/bin/bash
echo "$1" >> "$PUSHLOG"
SH
chmod +x "$T/origin.git/hooks/update"; export PUSHLOG=$T/pushes
git checkout -q -b wiki-daily-old main; echo a > a.txt; git add a.txt; git commit -qm a; git push -q origin wiki-daily-old
git checkout -q -b wiki-daily-cnf main; echo bad > modules/bar/README.md; git commit -qam c; git push -q origin wiki-daily-cnf
git checkout -q main; echo b > b.txt; echo main > modules/bar/README.md; git add -A; git commit -qm b; git push -q origin main
rm -f "$T"/pr.* "$PUSHLOG"; echo '[]' > "$T/fx.json"
h2=$(date -u -d '2 hours ago' +%FT%TZ); h25=$(date -u -d '25 hours ago' +%FT%TZ)
cat > "$T/open.json" <<JS
[{"number":41,"headRefName":"wiki-daily-old","createdAt":"$h2","mergeable":"CONFLICTING"},
 {"number":42,"headRefName":"wiki-daily-aged","createdAt":"$h25","mergeable":"MERGEABLE"},
 {"number":43,"headRefName":"wiki-daily-fine","createdAt":"$h2","mergeable":"MERGEABLE"},
 {"number":44,"headRefName":"claude2/9-x","createdAt":"$h25","mergeable":"CONFLICTING"},
 {"number":45,"headRefName":"wiki-daily-cnf","createdAt":"$h2","mergeable":"CONFLICTING"}]
JS
old_sha=$(git rev-parse origin/wiki-daily-old)
OPENFX=$T/open.json UPDATE_WIKI_DAILY_DATE=2027-03-13 bash "$J" > "$T/out4" 2>&1
[ "$(grep -cx refs/heads/wiki-daily-old "$PUSHLOG" 2>/dev/null)" = 1 ] && ok "conflicted 2 h PR: exactly one push" || no "conflicted PR pushes: $(cat "$PUSHLOG" 2>&1)"
[ "$(grep -c 'rebased #41' "$T/out4")" = 1 ] && ok "conflicted 2 h PR: one rebase logged" || no "rebase log: $(cat "$T/out4")"
git fetch -q origin
new_sha=$(git rev-parse origin/wiki-daily-old)
[ "$new_sha" != "$old_sha" ] && git merge-base --is-ancestor origin/main origin/wiki-daily-old && ok "branch now on top of main" || no "branch not rebased"
[ "$(grep -c '^pr close 42 ' "$T/pr.close" 2>/dev/null)" = 1 ] && ok "25 h PR: exactly one close" || no "25 h close: $(cat "$T/pr.close" 2>&1)"
grep '^pr close 42 ' "$T/pr.close" 2>/dev/null | grep -q -- '--delete-branch' && grep '^pr close 42 ' "$T/pr.close" | grep -q 'open more than 24 h.*RCA 0037' && ok "25 h close: reason comment, branch deleted" || no "25 h close: no reason"
grep -qE '^pr close (41|43) ' "$T/pr.close" 2>/dev/null && no "a young PR was closed" || ok "young PRs not closed"
grep -qE 'wiki-daily-fine|#43' "$PUSHLOG" "$T/out4" && no "clean 2 h PR touched" || ok "clean 2 h PR: no action"
grep -q '^pr close 44 ' "$T/pr.close" 2>/dev/null && no "non-bot PR closed" || ok "non-bot PR ignored"
grep '^pr close 45 ' "$T/pr.close" 2>/dev/null | grep -q 'conflict the rebase cannot fix' && ok "stopped rebase: PR closed with reason" || no "stopped rebase not closed"
grep -qx refs/heads/wiki-daily-cnf "$PUSHLOG" && no "stopped rebase pushed" || ok "stopped rebase: no push"
git worktree list | grep -q rebase- && no "rebase worktree left behind" || ok "no worktree left"
grep -q 'nothing to update' "$T/out4" && ok "daily run goes on after the loop" || no "daily run stopped: $(cat "$T/out4")"
OPENFAIL=1 UPDATE_WIKI_DAILY_DATE=2027-03-13 bash "$J" > "$T/out5" 2>&1
grep -q 'gh pr list (open) failed' "$T/out5" && grep -q 'nothing to update' "$T/out5" && ok "gh failing: one log line, run goes on" || no "gh failure: $(cat "$T/out5")"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
