#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4463: tools/run-quickstart-termux-steps runs the Android box of step 2 and
# the step 3 to 7 boxes of the quickstart in the Termux project's image against
# a throwaway sshd container. Skips (exit 0, says so) when rootless podman or
# the pinned image cannot run here.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$D/tools/run-quickstart-termux-steps
bash -n "$T" || { echo "FAIL syntax"; exit 1; }
if ! podman info >/dev/null 2>&1; then echo "SKIP: rootless podman does not work here"; exit 0; fi
O=$(mktemp); M=$(mktemp)
# shellcheck disable=SC2317  # called by the EXIT trap
end() { rm -f "$O" "$M"
  case $HOME in */rlt-home-*) podman unshare rm -rf "$HOME/.local/share/containers" 2>/dev/null ;; esac; }
trap end EXIT
# shellcheck disable=SC2016  # the sed pattern matches a literal ${
AIMG=$(sed -n 's/^AIMG=\${QS_TERMUX_IMAGE:-\(.*\)}$/\1/p' "$T")
[ -n "$AIMG" ] || { echo "FAIL: no AIMG line in $T"; exit 1; }
if ! podman run --rm "$AIMG" sh -c 'true' >/dev/null 2>&1; then
  echo "SKIP: the pinned Termux image cannot be pulled or run here (#4463)"; exit 0; fi
fail=0
chk() { if [ "$1" = 0 ]; then echo "ok $2"; else echo "FAIL $2 (rc=$rc)"; fail=1; tail -15 "$O" | sed "s/^/out: /"; fi; }  # "out:" lines survive the runner's output trim (#4565)
B=$(podman ps -aq --filter name=qs-termux- | sort)

timeout 560 "$T" >"$O" 2>&1; rc=$?
[ $rc = 0 ] && [ "$(grep '^== step 2:' "$O" | head -1)" = '== step 2: pkg upgrade -y' ] && grep -q '^== step 2: pkg install openssh' "$O" && grep -q 'Number of key(s) added: 1' "$O" && grep -q 'PRETTY_NAME=.*AlmaLinux 10' "$O"
chk $? "real guide: exits 0, ran the step 2 upgrade box first, then the install box, key added, AlmaLinux 10"

# A guide copy whose Android box is true: no ssh at all, so step 3 must fail.
python3 -I - "$D/wiki/howto/customer-quickstart.md" "$M" <<'EOP'
import sys
t=open(sys.argv[1]).read()
o="```\npkg install openssh\n```"
n=t.count(o)
open(sys.argv[2],'w').write(t.replace(o,o.replace("pkg install openssh","true")))
sys.exit(0 if n==1 else 1)
EOP
rc=$?; chk $rc "the guide copy got an Android box that is true"
timeout 560 "$T" "$M" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q '^FAIL step 3' "$O"; chk $? "Android box true exits 1 with FAIL step 3"

# A guide copy without the upgrade box (#4565): the old image cannot run ssh-keygen, so it must fail.
python3 -I - "$D/wiki/howto/customer-quickstart.md" "$M" <<'EOP'
import sys
t=open(sys.argv[1]).read()
o="```\npkg upgrade -y\n```\n"
n=t.count(o)
open(sys.argv[2],'w').write(t.replace(o,"",1))
sys.exit(0 if n==1 else 1)
EOP
rc=$?; chk $rc "the guide copy lost the upgrade box"
timeout 560 "$T" "$M" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q '^FAIL step' "$O" && ! grep -q '^== step 2: pkg upgrade' "$O"; chk $? "no upgrade box exits 1 with a FAIL step line"

[ "$(podman ps -aq --filter name=qs-termux- | sort)" = "$B" ]; rc=$?; chk $rc "no container left behind"
exit $fail
