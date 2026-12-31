#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4424: tools/run-quickstart-ish-steps runs the iPhone box of step 2 and the
# step 3 to 7 boxes of the quickstart in Alpine (the iSH stand-in) against a
# throwaway sshd container. Skips (exit 0, says so) when rootless podman does
# not work here, or this host cannot run programs in the Alpine image.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$D/tools/run-quickstart-ish-steps
bash -n "$T" || { echo "FAIL syntax"; exit 1; }
if ! podman info >/dev/null 2>&1; then echo "SKIP: rootless podman does not work here"; exit 0; fi
O=$(mktemp); M=$(mktemp)
# The runner's temp HOME gets its own podman store; its files belong to
# sub-uids, so only podman unshare can delete it (else the runner fails).
# shellcheck disable=SC2317  # called by the EXIT trap
end() { rm -f "$O" "$M"
  case $HOME in */rlt-home-*) podman unshare rm -rf "$HOME/.local/share/containers" 2>/dev/null ;; esac; }
trap end EXIT
# shellcheck disable=SC2016  # the sed pattern matches a literal ${
AIMG=$(sed -n 's/^AIMG=\${QS_ISH_IMAGE:-\(.*\)}$/\1/p' "$T")
[ -n "$AIMG" ] || { echo "FAIL: no AIMG line in $T"; exit 1; }
if ! podman run --rm "$AIMG" sh -c '/bin/busybox true' >/dev/null 2>&1; then
  echo "SKIP: this host cannot run programs in the Alpine image (#4424)"; exit 0; fi
fail=0
chk() { if [ "$1" = 0 ]; then echo "ok $2"; else echo "FAIL $2 (rc=$rc)"; fail=1; tail -15 "$O"; fi; }
B=$(podman ps -aq --filter name=qs-ish- | sort)

timeout 400 "$T" >"$O" 2>&1; rc=$?
[ $rc = 0 ] && grep -q '^== step 2: apk add' "$O" && grep -q 'Number of key(s) added: 1' "$O" && grep -q 'PRETTY_NAME=.*AlmaLinux 10' "$O"
chk $? "real guide: exits 0, ran the step 2 iPhone box, key added, AlmaLinux 10"

# A guide copy whose iPhone box installs only openssh-keygen: no ssh-copy-id.
python3 -I - "$D/wiki/howto/customer-quickstart.md" "$M" <<'EOP'
import sys
t=open(sys.argv[1]).read()
o="iPhone (iSH):\n<!-- ci-skip: runs only in iSH on an iPhone -->\n```\napk add openssh-client\n```"
n=t.count(o)
open(sys.argv[2],'w').write(t.replace(o,o.replace("openssh-client","openssh-keygen")))
sys.exit(0 if n==1 else 1)
EOP
rc=$?; chk $rc "the guide copy got an iPhone box with only openssh-keygen"
timeout 400 "$T" "$M" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q '^FAIL step 6' "$O"; chk $? "iPhone box with only openssh-keygen exits 1 with FAIL step 6"

[ "$(podman ps -aq --filter name=qs-ish- | sort)" = "$B" ]; rc=$?; chk $rc "no container left behind"
exit $fail
