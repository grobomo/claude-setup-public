#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/retarget-stacked-prs (#516): fake gh and secretary,
# a REAL local bare repo as origin and a clone as the manager's tree.
# PR 20 (claude3/520-top) is stacked on PR 10 (claude2/510-base).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$T/bin" "$T/st"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in
  "pr list "*"--state open"*) cat "$T/open.json" ;;
  "pr list "*"--head claude2/510-base"*) cat "$T/base.json" ;;
  "pr edit "*) exit "\${EDIT_RC:-0}" ;;
  *) exit 1 ;;
esac
EOF
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH REPO=o/p STATE_DIR=$T/st
export SECRETARY=$T/bin/secretary CLONE=$T/clone ROUTE_DB=$T/st/routes.db
RT=$D/tools/retarget-stacked-prs
g() { git -C "$T/w" "$@" >/dev/null 2>&1; }
cm() { printf '%s\n' "$2" >"$T/w/$1"; g add -A; g commit -qm "$3"; }

# setup [conflict]: main M0; base = 2 commits (b.txt 1 then 2);
# top = 1 commit on base (t.txt, subject starts with #); base
# squash-merged into main. conflict: main also edits t.txt.
setup() {
  rm -rf "$T/o.git" "$T/w" "$T/clone" "$T"/*.log "$T/st/"*
  git init -q --bare -b main "$T/o.git"
  git clone -q "$T/o.git" "$T/w" 2>/dev/null
  g checkout -qb main; cm m.txt m0 "M0"; g push -q origin main
  g checkout -qb claude2/510-base; cm b.txt 1 "base 1"; cm b.txt 2 "base 2"
  BH=$(git -C "$T/w" rev-parse HEAD); g push -q origin claude2/510-base
  g checkout -qb claude3/520-top; cm t.txt top "#520 top commit"
  TH=$(git -C "$T/w" rev-parse HEAD); g push -q origin claude3/520-top
  g checkout -q main; g merge -q --squash claude2/510-base; g commit -qm "#510 base (#10)"
  [ "${1:-}" = conflict ] && cm t.txt other "main edits t"
  g push -q origin main
  git clone -q "$T/o.git" "$T/clone" 2>/dev/null
  echo '[{"number":20,"headRefName":"claude3/520-top","baseRefName":"claude2/510-base","headRefOid":"'"$TH"'"}]' >"$T/open.json"
  base MERGED
}
base() { echo '[{"number":10,"state":"'"$1"'","headRefOid":"'"$BH"'"}]' >"$T/base.json"; }
go() { out=$("$RT" "$@" 2>&1); rc=$?; }
tip() { git -C "$T/o.git" rev-parse claude3/520-top; }
edited() { grep -qx "pr edit 20 -R o/p --base main" "$T/gh.log" 2>/dev/null; }
own() { git -C "$T/o.git" diff --name-only main claude3/520-top | tr '\n' ' '; }

setup; go
t "merged: exit 0, retargeted" '[ $rc = 0 ] && edited'
t "merged: branch rebased (new tip)" '[ "$(tip)" != "$TH" ]'
t "merged: diff vs main is only t.txt" '[ "$(own)" = "t.txt " ]'
t "merged: one own commit on main" '[ "$(git -C "$T/o.git" rev-list --count main..claude3/520-top)" = 1 ] && [ "$(git -C "$T/o.git" rev-parse claude3/520-top~1)" = "$(git -C "$T/o.git" rev-parse main)" ]'
t "merged: # subject kept" '[ "$(git -C "$T/o.git" log -1 --format=%s claude3/520-top)" = "#520 top commit" ]'
t "merged: plain line" 'grep -q "retarget: PR 20 (#520, claude3): base PR 10 merged; retargeted and rebased onto main" <<<"$out"'
t "merged: temp worktree removed" '[ "$(git -C "$T/clone" worktree list | wc -l)" = 1 ]'
t "merged: clone tree untouched" '[ -z "$(git -C "$T/clone" status --porcelain)" ] && [ "$(git -C "$T/clone" rev-parse --abbrev-ref HEAD)" = main ]'

setup; base OPEN; go
t "open base: untouched, waiting" '[ $rc = 0 ] && ! edited && [ "$(tip)" = "$TH" ] && grep -q "base PR 10 still open, waiting" <<<"$out"'

setup; base CLOSED; go
t "closed base: one alert, untouched" '! edited && [ "$(tip)" = "$TH" ] && grep -q "^add-local alert PR 20 stacked on a closed PR" "$T/say.log"'
go
t "closed base: no second alert" '[ "$(wc -l <"$T/say.log")" = 1 ] && grep -q "already alerted" <<<"$out"'

setup conflict; go
t "conflict: retargeted, branch unchanged" 'edited && [ "$(tip)" = "$TH" ] && grep -q "rebase conflict, branch unchanged" <<<"$out"'
t "conflict: worktree gone, no rebase left" '[ "$(git -C "$T/clone" worktree list | wc -l)" = 1 ]'

setup
python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT)"); c.execute("INSERT INTO routes VALUES(520,\"claude3\",0,1,\"running\",\"\")"); c.commit()' "$ROUTE_DB"
go
t "worker running: untouched" '! edited && [ "$(tip)" = "$TH" ] && grep -q "claude3 is working on it now" <<<"$out"'

setup; go --dry-run
t "dry-run: nothing changed" '[ $rc = 0 ] && ! edited && [ "$(tip)" = "$TH" ] && grep -q "would retarget" <<<"$out"'

setup; EDIT_RC=1 go
t "gh edit fails: branch unchanged" '[ "$(tip)" = "$TH" ] && grep -q "gh pr edit failed" <<<"$out"'

setup; echo '[{"number":21,"headRefName":"claude3/521-x","baseRefName":"main","headRefOid":"'"$TH"'"}]' >"$T/open.json"; go
t "base main: ignored" '[ $rc = 0 ] && ! edited && [ -z "$out" ]'

setup; : >"$T/st/STOP-ALL"; go
t "STOP-ALL: nothing" '[ $rc = 0 ] && ! edited && ! grep -q "pr list" "$T/gh.log" 2>/dev/null'

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
