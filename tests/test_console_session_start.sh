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
STUB
chmod +x "$T/runuser" "$T/podman"
export STUBLOG=$T/log PODMAN=$T/podman RUNUSER=$T/runuser
mkdir "$T/root"
CR_ROOT=$T/root sh "$M/install-console-runner.sh" >/dev/null ||
  { echo "FAIL install"; exit 1; }
IMG=$(sed -n 's/^IMAGE=//p' "$T/root/etc/console-runner/image.conf")
CODE=$T/root/usr/local/lib/console-runner

for mode in survey change; do
  : > "$T/log"
  CR_ROOT=$T/root sh "$S" $mode --target t1 >"$T/out" 2>"$T/err"; rc=$?
  line=$(grep -c . "$T/log")
  s=$(sed -n "s/^start-console-session: session dir //p" "$T/out")
  if [ $rc = 0 ] && [ "$line" = 2 ] &&
    grep -qxF "runuser -u console-runner -- $T/podman run --rm --volume $CODE:/code:ro --volume $s:/out --workdir /code $IMG python3 -I run_$mode.py --out /out --target t1" "$T/log" &&
    grep -qxF "podman run --rm --volume $CODE:/code:ro --volume $s:/out --workdir /code $IMG python3 -I run_$mode.py --out /out --target t1" "$T/log"
  then ok "$mode: one runuser around one podman run, code :ro"
  else bad "$mode: one runuser around one podman run, code :ro"; cat "$T/log" "$T/err"; fi
  [ "$(stat -c %a "$s")" = 700 ] && ok "$mode: session dir is 0700" ||
    bad "$mode: session dir is 0700"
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

CR_ROOT=$T/root sh "$S" bogus >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad mode: exit 2" || bad "bad mode: exit 2"
exit $fail
