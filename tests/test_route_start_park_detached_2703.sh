#!/bin/bash
# route-start-park (#2703): a detached checkout is parked by the age of
# its newest dirty path; a nested checkout is not dirt.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
G="git -c user.name=t -c user.email=t@example.invalid"
P=${PARK:-$D/tools/route-start-park}
cd "$T" && git init -q -b main o && cd o && echo a > f && git add f && $G commit -qm m
git clone -q "$T/o" "$T/c"; cd "$T/c" || exit 1
git switch -q --detach origin/main
n() { git stash list | wc -l; }
bash "$P" 3600 2>"$T/err"
ok "clean: nothing" '[ "$(n)" = 0 ]'
# nested checkout only
git init -q -b main nested; ( cd nested && echo x > g && git add g && $G commit -qm n )
touch -d '3 hours ago' nested/g
bash "$P" 3600 2>"$T/err"
ok "nested checkout only: no stash" '[ "$(n)" = 0 ] && [ -d nested ]'
# detached, fresh edit
echo fresh >> f
bash "$P" 3600 2>"$T/err"
ok "detached fresh edit: kept" '[ "$(n)" = 0 ] && grep -q fresh f'
# detached, 2 h old edit
touch -d '2 hours ago' f
bash "$P" 3600 2>"$T/err"
ok "detached 2h old edit: parked" '[ "$(n)" = 1 ] && ! grep -q fresh f'
ok "stderr line" 'grep -q "^route-start: parked dirty detached checkout, newest edit 7[0-9][0-9][0-9] s old" "$T/err"'
ok "park message" 'git stash list | grep -q "route-start park HEAD"'
ok "still detached at origin/main" '! git symbolic-ref -q HEAD >/dev/null && [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ]'
# deleted tracked file counts as old
rm f
bash "$P" 3600 2>"$T/err"
ok "deleted path counts old: parked" '[ "$(n)" = 2 ]'
# nested + one old edit: stash made, nested kept
echo z >> f; touch -d '2 hours ago' f
bash "$P" 3600 2>/dev/null
ok "nested kept when parking" '[ -d nested/.git ] && [ "$(n)" = 3 ]'
if [ "$fails" = 0 ]; then echo PASS; else echo "$fails failed"; cat "$T/err"; exit 1; fi
