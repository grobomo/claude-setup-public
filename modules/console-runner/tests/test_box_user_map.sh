#!/bin/bash
# Like its siblings in this folder it has no hermetic header: it needs the real podman image store.
# #5387 (part of #1199): which rootless podman user options let the box user
# (uid 1000, USER runner in the Containerfile) write the session folder that
# start-console-session.sh creates as 0700 and owned by console-runner.
# Needs podman and a local image (BOX_TEST_IMAGE, default docker.io/library/debian:12,
# never pulled); else it prints SKIP and exits 0. Page: wiki/plans/console-box-user-map.md
set -u
IMG=${BOX_TEST_IMAGE:-docker.io/library/debian:12}
PODMAN=${PODMAN:-podman}
if ! command -v "$PODMAN" >/dev/null 2>&1; then echo "SKIP no podman"; exit 0; fi
if ! "$PODMAN" image exists "$IMG" >/dev/null 2>&1; then echo "SKIP image $IMG is not local"; exit 0; fi
T=$(mktemp -d); chmod 0700 "$T"
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
bad() { echo "FAIL $1"; fail=$((fail+1)); }
# try LABEL WANT(yes|no) podman-options...: can uid 1000 create a file in the folder?
try() {
  label=$1 want=$2; shift 2
  got=no
  if "$PODMAN" run --rm --pull=never "$@" --volume "$T:/out" "$IMG" \
       sh -c "[ \"\$(id -u)\" = 1000 ] && : > /out/f-x" >/dev/null 2>&1; then got=yes; fi
  if [ "$got" = "$want" ]; then ok "$label: write $got"; else bad "$label: write $got, wanted $want"; fi
}
if ! "$PODMAN" run --rm --pull=never "$IMG" true >/dev/null 2>&1; then echo "SKIP podman cannot run $IMG here"; exit 0; fi
try "--user 1000 (what the image USER gives)" no --user 1000
try "--userns=keep-id --user 1000 (uid 1000 is not the host uid)" no --userns=keep-id --user 1000
try "--userns=host --user 1000" no --userns=host --user 1000
try "--userns=keep-id:uid=1000,gid=1000 (chosen)" yes --userns=keep-id:uid=1000,gid=1000 --user 1000:1000
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
