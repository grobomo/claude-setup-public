#!/bin/bash
# Offline tests for tools/swap-live-tree (#288). The remote is a
# local bare repo, systemctl is a fake that logs. S=path overrides
# the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/swap-live-tree"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
# The tool is run with ALLOW_DIFF=1 for real swaps; the tests run
# inside it and must not inherit it (#288).
unset ALLOW_DIFF REMOTE
# fresh world: bare remote with main, a plain live folder, units
mk() {
  rm -rf "$T/w"; mkdir -p "$T/w/units" "$T/w/seed"
  W=$T/w
  (cd "$W/seed" && git init -q -b main && echo a >a.txt \
    && mkdir tools && echo t >tools/x && git add -A \
    && git commit -qm one && git clone -q --bare . "$W/remote.git")
  mkdir -p "$W/live/tools"; echo a >"$W/live/a.txt"
  echo t >"$W/live/tools/x"
  echo secret >"$W/live/board.env"      # untracked state
  for u in work other; do
    printf '[Service]\nExecStart=/bin/sh %%h/claude-setup/%s.sh\n' \
      $u >"$W/units/$u.service"
    printf '[Timer]\n' >"$W/units/$u.timer"
  done
  printf '[Service]\nExecStart=/bin/true\n' >"$W/units/foreign.service"
  : >"$W/units/foreign.timer"
  printf '[Service]\nExecStart=%%h/claude-setup/web\n' \
    >"$W/units/web.service"          # long-running, no timer
  : >"$W/log"; echo "work other foreign" >"$W/active"; : >"$W/running"
  cat >"$W/sysctl" <<'X'
#!/bin/bash
echo "$*" >>"$W/log"
case "$1" in
  is-active) n=${3%.*}; t=${3##*.}
    if [ "$t" = timer ]; then grep -qw "$n" "$W/active"
    else grep -qw "$n" "$W/running"; fi ;;
esac
X
  chmod +x "$W/sysctl"
  export W LIVE=$W/live NEW=$W/new REMOTE=$W/remote.git
  export UNIT_DIR=$W/units SYSTEMCTL=$W/sysctl STAMP=s1
  export TEST_CMD='test -f a.txt'
}
run() { OUT=$("$S" "$@" 2>&1); RC=$?; }

mk; run
chk "dry run: rc 0, nothing moved" '[ $RC = 0 ] && [ ! -e $NEW ] && [ ! -e $W/live.old-s1 ]'
chk "dry run lists timers from live only" 'echo "$OUT" | grep -q "would pause: other work " && ! echo "$OUT" | grep -q foreign'
chk "dry run lists long service" 'echo "$OUT" | grep -q "by hand: web"'
chk "dry run stops nothing" '! grep -q "^stop" $W/log'

mk; ALLOW_DIFF=1 run --apply
chk "apply: rc 0" '[ $RC = 0 ]'
chk "apply: live is a git clone" '[ -d $W/live/.git ]'
chk "apply: untracked file moved over" '[ "$(cat $W/live/board.env)" = secret ]'
chk "apply: old tree kept" '[ -f $W/live.old-s1/board.env ] && [ ! -d $W/live.old-s1/.git ]'
chk "apply: timers stopped then started" '[ "$(grep -c "^stop" $W/log)" = 2 ] && [ "$(grep -c "^start" $W/log)" = 2 ]'
chk "apply: foreign timer untouched" '! grep -q "foreign" $W/log'
chk "apply: stop before start" '[ "$(grep -n "^stop" $W/log | head -1 | cut -d: -f1)" -lt "$(grep -n "^start" $W/log | head -1 | cut -d: -f1)" ]'
chk "apply: lists untracked" 'echo "$OUT" | grep -q "  board.env"'

mk; echo local >"$W/live/a.txt"; run --apply
chk "differing file: refused, live untouched" '[ $RC = 1 ] && echo "$OUT" | grep -q "STOP: live files differ" && [ ! -d $W/live/.git ] && [ ! -e $NEW ] && ! grep -q "^stop" $W/log'

mk; TEST_CMD='false' run --apply
chk "tests fail: refused, nothing paused or moved" '[ $RC = 1 ] && [ ! -d $W/live/.git ] && [ ! -e $NEW ] && ! grep -q "^stop" $W/log'

mk; echo work >"$W/running"; run --apply
chk "service running: refused, nothing paused" '[ $RC = 1 ] && [ ! -d $W/live/.git ] && [ ! -e $NEW ] && ! grep -q "^stop" $W/log'

mk; REMOTE=$W/nope.git run --apply
chk "bad remote: refused, live untouched" '[ $RC = 1 ] && [ -f $W/live/board.env ] && [ ! -e $NEW ]'

mk; mkdir "$NEW"; run --apply
chk "NEW exists: refused" '[ $RC = 1 ] && echo "$OUT" | grep -q exists'

mk; ALLOW_DIFF=1 run --apply; : >"$W/log"; STAMP=s2 run --rollback
chk "rollback: old tree back, no .git" '[ $RC = 0 ] && [ ! -d $W/live/.git ] && [ -f $W/live/board.env ]'
chk "rollback: clone kept, timers cycled" '[ -d $W/live.undone-s2/.git ] && grep -q "^stop" $W/log && grep -q "^start" $W/log'

mk; ALLOW_DIFF=1 run --apply; run --apply
chk "already a clone: refused" '[ $RC = 1 ] && echo "$OUT" | grep -q "already a git clone"'

mk; run --rollback
chk "rollback without old tree: refused" '[ $RC = 1 ]'

echo "passed $P failed $F"; [ $F = 0 ]
