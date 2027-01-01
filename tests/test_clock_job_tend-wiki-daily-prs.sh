#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test (#4329): tend-wiki-daily-prs with a fake gh and a real temp repo.
# A conflicting PR 2 h old is rebased and pushed once; one only behind main
# (mergeStateStatus BEHIND) too; one 25 h old is closed with a reason; a clean
# one gets nothing; a rebase that stops regenerates the PR (no close, #4947); gh failing logs one line.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d/tend-wiki-daily-prs
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$J" ] && bash -n "$J" && ok "job executable, syntax" || no "job missing or bad syntax"
sed -n 2p "$J" | grep -q '^# Clock user job (#' && ok "line 2 header" || no "line 2 header"
python3 -I - "$J.json" <<'PY' && ok "manifest every 4" || no "manifest"
import json, sys
m = json.load(open(sys.argv[1]))
assert m["every"] == 4 and "at" not in m and m["timeout"] > 0, m
PY
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
git init -q --bare "$T/origin.git"
git init -q -b main "$T/repo"
cd "$T/repo" || exit 1
mkdir -p modules/bar
echo "bar readme" > modules/bar/README.md
git add -A; git commit -qm init; git remote add origin "$T/origin.git"; git push -q origin main
cat > "$T/gh" <<'SH'
#!/bin/bash
if [ "$1 $2" = "pr list" ]; then [ -n "${OPENFAIL:-}" ] && exit 1; cat "$OPENFX"
elif [ "$1 $2" = "pr close" ]; then echo "$*" >> "$PRLOG.close"; fi
SH
chmod +x "$T/gh"
cat > "$T/origin.git/hooks/update" <<'SH'
#!/bin/bash
echo "$1" >> "$PUSHLOG"
SH
chmod +x "$T/origin.git/hooks/update"; export PUSHLOG=$T/pushes PRLOG=$T/pr
git checkout -q -b wiki-daily-old main; echo a > a.txt; git add a.txt; git commit -qm a; git push -q origin wiki-daily-old
git checkout -q -b wiki-daily-behind main; echo d > d.txt; git add d.txt; git commit -qm d; git push -q origin wiki-daily-behind
git checkout -q -b wiki-daily-cnf main; echo bad > modules/bar/README.md; git commit -qam c; git push -q origin wiki-daily-cnf
git checkout -q main; echo b > b.txt; echo main > modules/bar/README.md; git add -A; git commit -qm b; git push -q origin main
rm -f "$PUSHLOG"
h2=$(date -u -d '2 hours ago' +%FT%TZ); h25=$(date -u -d '25 hours ago' +%FT%TZ)
cat > "$T/open.json" <<JS
[{"number":41,"headRefName":"wiki-daily-old","createdAt":"$h2","mergeable":"CONFLICTING","mergeStateStatus":"DIRTY"},
 {"number":42,"headRefName":"wiki-daily-aged","createdAt":"$h25","mergeable":"MERGEABLE","mergeStateStatus":"CLEAN"},
 {"number":43,"headRefName":"wiki-daily-fine","createdAt":"$h2","mergeable":"MERGEABLE","mergeStateStatus":"CLEAN"},
 {"number":44,"headRefName":"claude2/9-x","createdAt":"$h25","mergeable":"CONFLICTING","mergeStateStatus":"DIRTY"},
 {"number":45,"headRefName":"wiki-daily-cnf","createdAt":"$h2","mergeable":"CONFLICTING","mergeStateStatus":"DIRTY"},
 {"number":46,"headRefName":"wiki-daily-behind","createdAt":"$h2","mergeable":"MERGEABLE","mergeStateStatus":"BEHIND"}]
JS
printf '#!/bin/bash\necho "$*" >> "$PRLOG.regen"\n' > "$T/regen"; chmod +x "$T/regen"
export TEND_WIKI_DAILY_REGEN=$T/regen
export GH=$T/gh TEND_WIKI_DAILY_REPO=$T/repo OPENFX=$T/open.json TMPDIR=$T
bash "$J" > "$T/out" 2>&1
[ "$(grep -cx refs/heads/wiki-daily-old "$PUSHLOG" 2>/dev/null)" = 1 ] && ok "conflicted 2 h PR: exactly one push" || no "pushes: $(cat "$PUSHLOG" 2>&1)"
grep -q 'rebased #41' "$T/out" && ok "conflicted 2 h PR: rebase logged" || no "rebase log: $(cat "$T/out")"
git fetch -q origin
git merge-base --is-ancestor origin/main origin/wiki-daily-old && ok "conflicted branch on top of main" || no "branch not rebased"
[ "$(grep -cx refs/heads/wiki-daily-behind "$PUSHLOG" 2>/dev/null)" = 1 ] && git merge-base --is-ancestor origin/main origin/wiki-daily-behind && ok "behind-only PR rebased" || no "behind PR not rebased"
[ "$(grep -c '^pr close 42 ' "$T/pr.close" 2>/dev/null)" = 1 ] && ok "25 h PR: exactly one close" || no "25 h close: $(cat "$T/pr.close" 2>&1)"
grep '^pr close 42 ' "$T/pr.close" 2>/dev/null | grep -q -- '--delete-branch' && grep '^pr close 42 ' "$T/pr.close" | grep -q 'open more than 24 h.*RCA 0037' && ok "25 h close: reason, branch deleted" || no "25 h close: no reason"
grep -qE '^pr close (41|43|46) ' "$T/pr.close" 2>/dev/null && no "a young PR was closed" || ok "young PRs not closed"
grep -qE 'wiki-daily-fine|#43' "$PUSHLOG" "$T/out" && no "clean PR touched" || ok "clean 2 h PR: no action"
grep -q '^pr close 44 ' "$T/pr.close" 2>/dev/null && no "non-bot PR closed" || ok "non-bot PR ignored"
[ "$(cat "$T/pr.regen" 2>/dev/null)" = "--regen wiki-daily-cnf" ] && ok "stopped rebase: regenerated, once" || no "regen call: $(cat "$T/pr.regen" 2>&1)"
grep -q '^pr close 45 ' "$T/pr.close" 2>/dev/null && no "conflicting PR closed" || ok "stopped rebase: not closed"
grep -qx refs/heads/wiki-daily-cnf "$PUSHLOG" && no "stopped rebase pushed" || ok "stopped rebase: no push"
git worktree list | grep -q rebase- && no "worktree left behind" || ok "no worktree left"
OPENFAIL=1 bash "$J" > "$T/out5" 2>&1; rc=$?
[ $rc = 0 ] && grep -q 'gh pr list (open) failed' "$T/out5" && ok "gh failing: one log line, exit 0" || no "gh failure: $rc $(cat "$T/out5")"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
