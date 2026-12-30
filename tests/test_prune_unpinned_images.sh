#!/bin/bash
# Test tools/prune-unpinned-images with a stub podman (#4151).
. "$(dirname "$0")/lib/hermetic-header.sh"
T=$(cd "$(dirname "$0")/.." && pwd)/tools/prune-unpinned-images
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p "$D/mod"
echo 'IMG=localhost/pinned-thing:latest' >"$D/mod/pin.sh"
cat >"$D/podman" <<'S'
#!/bin/bash
if [ "$1" = images ]; then
  printf '%s\n' localhost/pinned-thing:latest \
    localhost/stray-thing:latest '<none>:<none>'
elif [ "$1" = rmi ]; then echo "$2" >>"$LOG"; fi
S
chmod +x "$D/podman"
export PODMAN="$D/podman" PIN_ROOTS="$D/mod" LOG="$D/log"
f=0
ok() { [ "$1" = 0 ] || { echo "FAIL: $2"; f=1; }; }
out=$("$T"); ok $? "dry run exit"
grep -q 'would remove localhost/stray' <<<"$out"; ok $? dry-says-remove
if [ -e "$D/log" ]; then ok 1 "dry run removed nothing"; fi
out=$("$T" --apply); ok $? "apply exit"
grep -qx 'localhost/stray-thing:latest' "$D/log"; ok $? "unpinned removed"
grep -q pinned-thing "$D/log"; [ $? = 1 ]; ok $? "pinned kept"
grep -q none "$D/log"; [ $? = 1 ]; ok $? "dangling left alone"
"$T" --bogus 2>/dev/null; [ $? = 2 ]; ok $? "bad flag exit 2"
[ $f = 0 ] && echo PASS
exit $f
