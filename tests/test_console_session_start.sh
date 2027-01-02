#!/bin/bash
# Tests for start-console-session.sh (#3496). No root, no podman: stubs
# for PODMAN and RUNUSER log their argv. SCRIPT overrides the file
# under test (mutation runs).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
M=$D/modules/console-runner
S=${SCRIPT:-$M/start-console-session.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
cat > "$T/runuser" <<'STUB'
#!/bin/sh
echo "runuser $*" >> "$STUBLOG"
shift 3   # -u USER --
exec "$@"
STUB
cat > "$T/podman" <<'STUB'
#!/bin/sh
echo "podman $*" >> "$STUBLOG"
[ "$1" = ps ] && [ -n "${PSOUT:-}" ] && printf '%s\n' "$PSOUT"
[ "$1" = run ] && exit "${PODMAN_RC:-0}"
exit 0
STUB
chmod +x "$T/runuser" "$T/podman"
export STUBLOG=$T/log PODMAN=$T/podman RUNUSER=$T/runuser
mkdir "$T/root"
CR_ROOT=$T/root sh "$M/install-console-runner.sh" >/dev/null ||
  { echo "FAIL install"; exit 1; }
IMG=$(sed -n 's/^IMAGE=//p' "$T/root/etc/console-runner/image.conf")
CODE=$T/root/usr/local/lib/console-runner
# a real Unix socket stands in for the host /dev/log
mkdir -p "$T/root/dev"
python3 -I -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$T/root/dev/log" ||
  { echo "FAIL make socket"; exit 1; }
DL=$T/root/dev/log

for mode in survey change; do
  : > "$T/log"
  CR_ROOT=$T/root sh "$S" $mode --target t1 >"$T/out" 2>"$T/err"; rc=$?
  line=$(grep -c . "$T/log")
  sfx=$(sed -n 's/^start-console-session: session dir .*session\.//p' "$T/out")
  s=$(sed -n "s/^start-console-session: session dir //p" "$T/out")
  if [ $rc = 0 ] && [ "$line" = 2 ] &&
    grep -qxF "runuser -u console-runner -- $T/podman run --rm --name console-session-$sfx --volume $CODE:/code:ro --volume $s:/out --volume $DL:/dev/log --workdir /code $IMG python3 -I run_$mode.py --out /out --target t1" "$T/log" &&
    grep -qxF "podman run --rm --name console-session-$sfx --volume $CODE:/code:ro --volume $s:/out --volume $DL:/dev/log --workdir /code $IMG python3 -I run_$mode.py --out /out --target t1" "$T/log"
  then ok "$mode: one runuser around one podman run, code :ro, /dev/log mounted"
  else bad "$mode: one runuser around one podman run, code :ro, /dev/log mounted"; cat "$T/log" "$T/err"; fi
  [ "$(stat -c %a "$s")" = 700 ] && ok "$mode: session dir is 0700" ||
    bad "$mode: session dir is 0700"
done

# --credential FILE (#4207): mounted read-only, flag rewritten
CF=$T/cred; echo pw > "$CF"; chmod 600 "$CF"
ln -s "$CF" "$T/credlink"; mkdir "$T/creddir"
for mode in survey change; do
  : > "$T/log"
  CR_ROOT=$T/root sh "$S" $mode --target t1 --credential "$CF" >"$T/out" 2>"$T/err"; rc=$?
  s=$(sed -n "s/^start-console-session: session dir //p" "$T/out")
  if [ $rc = 0 ] && [ "$(grep -c 'podman run' "$T/log")" = 2 ] &&
    grep -q -- "--volume $CF:/run/console-cred:ro " "$T/log" &&
    grep -q -- "python3 -I run_$mode.py --out /out --target t1 --credential /run/console-cred\$" "$T/log" &&
    [ "$(grep -c -- "$CF" "$T/log")" = 2 ] && ! grep -q -- "--credential $CF" "$T/log"
  then ok "$mode --credential: one :ro mount, script gets /run/console-cred"
  else bad "$mode --credential: one :ro mount, script gets /run/console-cred"; cat "$T/log" "$T/err"; fi
  for form in "--credential=$CF" "--credential $T/nofile" "--credential $T/credlink" \
    "--credential $T/creddir" "--credential $CF --credential $CF" "--credential" \
    "--credential rel/path"; do
    : > "$T/log"
    CR_ROOT=$T/root sh "$S" $mode $form >/dev/null 2>"$T/err"; rc=$?
    if [ $rc = 2 ] && [ ! -s "$T/log" ]
    then ok "$mode $form: exit 2, no podman call"
    else bad "$mode $form: exit 2, no podman call"; fi
  done
done

# box exit code and the host credential file (#4572)
for mode in survey change; do
  for code in 1 137; do
    echo pw > "$CF"; : > "$T/log"
    PODMAN_RC=$code CR_ROOT=$T/root sh "$S" $mode --target t1 --credential "$CF" >"$T/out" 2>"$T/err"; rc=$?
    if [ $rc = $code ] && [ ! -e "$CF" ] && grep -q "code $code" "$T/out"
    then ok "$mode --credential, box exit $code: file deleted, same exit, one line"
    else bad "$mode --credential, box exit $code: file deleted, same exit, one line"; cat "$T/out" "$T/err"; fi
  done
  echo pw > "$CF"
  PODMAN_RC=0 CR_ROOT=$T/root sh "$S" $mode --target t1 --credential "$CF" >/dev/null 2>&1; rc=$?
  [ $rc = 0 ] && [ -f "$CF" ] && ok "$mode --credential, box exit 0: file kept" ||
    bad "$mode --credential, box exit 0: file kept"
  # a refusal before the box starts deletes nothing
  rm -rf "$T/nd"; cp -r "$T/root" "$T/nd"; rm -f "$T/nd/dev/log"
  PODMAN_RC=1 CR_ROOT=$T/nd sh "$S" $mode --credential "$CF" >/dev/null 2>&1; rc=$?
  [ $rc = 1 ] && [ -f "$CF" ] && ok "$mode: refusal before the box keeps the file" ||
    bad "$mode: refusal before the box keeps the file"
  # no --credential: a failed box deletes nothing and keeps its exit code
  PODMAN_RC=3 CR_ROOT=$T/root sh "$S" $mode --target t1 >/dev/null 2>&1; rc=$?
  [ $rc = 3 ] && [ -f "$CF" ] && ok "$mode without --credential: exit 3 passed on" ||
    bad "$mode without --credential: exit 3 passed on"
done
echo pw > "$CF"

for kind in missing file; do
  rm -rf "$T/nd"; cp -r "$T/root" "$T/nd"; rm -f "$T/nd/dev/log"
  [ $kind = file ] && echo x > "$T/nd/dev/log"
  : > "$T/log"
  CR_ROOT=$T/nd sh "$S" survey >/dev/null 2>"$T/err"; rc=$?
  if [ $rc = 1 ] && [ ! -s "$T/log" ] && grep -q /dev/log "$T/err"
  then ok "$kind /dev/log: exit 1, names /dev/log, no call"
  else bad "$kind /dev/log: exit 1, names /dev/log, no call"; cat "$T/err"; fi
done

mkdir -p "$T/tag/etc/console-runner" "$T/tag/var/lib/console-runner" "$T/tag/usr/local/lib/console-runner"
echo 'IMAGE=docker.io/almalinux/almalinux:10.3' > "$T/tag/etc/console-runner/image.conf"
: > "$T/log"
CR_ROOT=$T/tag sh "$S" survey >/dev/null 2>"$T/err"; rc=$?
if [ $rc = 1 ] && [ ! -s "$T/log" ] && grep -q digest "$T/err"
then ok "tag image: exit 1, no podman call"; else bad "tag image: exit 1, no podman call"; fi

if [ "$(id -u)" -ne 0 ]; then
  env -u CR_ROOT sh "$S" survey >/dev/null 2>"$T/err"; rc=$?
  [ $rc = 1 ] && grep -q root "$T/err" && ok "no root, no CR_ROOT: exit 1" ||
    bad "no root, no CR_ROOT: exit 1"
else echo "SKIP no-root case (running as root)"; fi

# prune mode (#3549)
PR=$T/pr; mkdir -p "$PR/var/lib/console-runner"
PS=$PR/var/lib/console-runner
mk() { mkdir -p "$PS/$1"; echo x > "$PS/$1/f"; touch -d "$2 days ago" "$PS/$1/f"; }
mkprof() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); d.update(json.loads(sys.argv[3])) if sys.argv[3] != "-" else None; json.dump(d,open(sys.argv[2],"w"))' "$D/wiki/legal/consent-profiles/no-billing.json" "$1" "${2:--}"; }
mkprof "$T/p30.json"
mkprof "$T/p1.json" '{"retention_days": 1}'
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); del d["retention_days"]; json.dump(d,open(sys.argv[2],"w"))' "$T/p30.json" "$T/pnone.json"
mkout() { rm -rf "$PS"; mkdir -p "$PS"; mk session.AAAAAA 31; mk session.BBBBBB 29; mk other.DDDDDD 40
  mkdir -p "$T/outside"; echo keep > "$T/outside/f"; touch -d "90 days ago" "$T/outside/f" "$T/outside"
  ln -s "$T/outside" "$PS/session.CCCCCC"; touch -h -d "90 days ago" "$PS/session.CCCCCC"; }
mkout; : > "$T/log"
CR_ROOT=$PR sh "$S" prune --profile "$T/p30.json" >"$T/out" 2>"$T/err"; rc=$?
if [ $rc = 0 ] && [ ! -e "$PS/session.AAAAAA" ] && [ -d "$PS/session.BBBBBB" ] &&
  [ "$(grep -c . "$T/out")" = 1 ] && grep -q session.AAAAAA "$T/out"
then ok "prune: removes only the 31-day dir, one line, exit 0"
else bad "prune: removes only the 31-day dir, one line, exit 0"; cat "$T/out" "$T/err"; fi
[ -f "$T/outside/f" ] && [ -L "$PS/session.CCCCCC" ] && ok "prune: symlink not followed, target stays" ||
  bad "prune: symlink not followed, target stays"
[ -d "$PS/other.DDDDDD" ] && ok "prune: 40-day dir not named session.* stays" ||
  bad "prune: 40-day dir not named session.* stays"
[ ! -s "$T/log" ] && ok "prune: no podman or runuser call, no image.conf or /dev/log" ||
  bad "prune: no podman or runuser call, no image.conf or /dev/log"

mkout
CR_ROOT=$PR sh "$S" prune --dry-run --profile "$T/p30.json" >"$T/out" 2>&1; rc=$?
[ $rc = 0 ] && [ -d "$PS/session.AAAAAA" ] && grep -q session.AAAAAA "$T/out" &&
  ok "prune --dry-run: removes nothing, names session.AAAAAA" ||
  bad "prune --dry-run: removes nothing, names session.AAAAAA"

mkout
CR_ROOT=$PR sh "$S" prune --profile "$T/p1.json" >/dev/null 2>&1; rc=$?
[ $rc = 0 ] && [ ! -e "$PS/session.BBBBBB" ] && [ ! -e "$PS/session.AAAAAA" ] &&
  ok "prune: retention_days 1 removes the 29-day dir too" ||
  bad "prune: retention_days 1 removes the 29-day dir too"

mkout
CR_ROOT=$PR sh "$S" prune --profile "$T/pnone.json" >/dev/null 2>"$T/err"; rc=$?
[ $rc = 2 ] && [ -d "$PS/session.AAAAAA" ] && [ -d "$PS/session.BBBBBB" ] &&
  ok "prune: no retention_days exits 2, removes nothing" ||
  bad "prune: no retention_days exits 2, removes nothing"

if [ "$(id -u)" -ne 0 ]; then
  mkout
  env -u CR_ROOT sh "$S" prune --profile "$T/p30.json" >/dev/null 2>&1; rc=$?
  [ $rc = 1 ] && [ -d "$PS/session.AAAAAA" ] && ok "prune: non-root without CR_ROOT exits 1" ||
    bad "prune: non-root without CR_ROOT exits 1"
fi

# stop mode (#3750)
stoprun() { : > "$T/log"; CR_ROOT=$T/root sh "$S" stop "$@" >"$T/out" 2>"$T/err"; rc=$?; }
nostop() { ! grep -q 'podman stop' "$T/log"; }
PSOUT=console-session-Ab12Cd stoprun
if [ $rc = 0 ] && grep -qxF "runuser -u console-runner -- $T/podman stop -t 5 console-session-Ab12Cd" "$T/log"
then ok "stop: one running session, podman stop -t 5 through runuser, exit 0"
else bad "stop: one running session, podman stop -t 5 through runuser, exit 0"; cat "$T/log" "$T/err"; fi
PSOUT='' stoprun
if [ $rc = 1 ] && grep -q 'no running session' "$T/err" && nostop
then ok "stop: none running prints 'no running session', exit 1"
else bad "stop: none running prints 'no running session', exit 1"; fi
PSOUT='console-session-AAAAAA
console-session-BBBBBB' stoprun
if [ $rc = 2 ] && nostop && grep -q console-session-BBBBBB "$T/err"
then ok "stop: two running, no name: stops none, exit 2"
else bad "stop: two running, no name: stops none, exit 2"; fi
PSOUT='' stoprun other-container
if [ $rc = 2 ] && nostop && [ ! -s "$T/log" ]
then ok "stop NAME outside console-session-*: exit 2, no podman call"
else bad "stop NAME outside console-session-*: exit 2, no podman call"; fi
PSOUT='' stoprun console-session-AAAAAA
if [ $rc = 0 ] && grep -q 'podman stop -t 5 console-session-AAAAAA$' "$T/log" && ! grep -q ' ps ' "$T/log"
then ok "stop NAME: stops that one without listing"
else bad "stop NAME: stops that one without listing"; fi
grep -q 'survey|change.*stop' "$S" && ok "usage lists stop" || bad "usage lists stop"

# a caller-supplied --out (any spelling argparse accepts) is refused before any call
for o in "--out /tmp/x" --out=/tmp/x "--ou /tmp/x" "--o=/tmp/x"; do
  : > "$T/log"; n=$(ls "$T/root/var/lib/console-runner" | wc -l)
  CR_ROOT=$T/root sh "$S" survey --target t1 $o >/dev/null 2>"$T/err"; rc=$?
  if [ $rc = 2 ] && [ ! -s "$T/log" ] && grep -q -- --out "$T/err" &&
    [ "$(ls "$T/root/var/lib/console-runner" | wc -l)" = "$n" ]
  then ok "survey $o: exit 2, no call, no session dir"
  else bad "survey $o: exit 2, no call, no session dir"; fi
done

CR_ROOT=$T/root sh "$S" bogus >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad mode: exit 2" || bad "bad mode: exit 2"
exit $fail
