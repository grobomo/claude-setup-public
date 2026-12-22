#!/bin/bash
# Runs the deadman webpush crypto tests in a podman container
# with python3-cryptography from the AlmaLinux repo, so the
# host skips become real passes (#2232). No host change.
# No podman or image: prints a skip line, exits 0 (rule 8).
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
img=${WEBPUSH_IMAGE:-docker.io/library/almalinux:10}
pm=${WEBPUSH_PODMAN:-podman}
files=(test_webpush test_subs_copy)
if ! command -v "$pm" >/dev/null; then
  echo "skip webpush container: no podman"; exit 0
fi
if ! "$pm" image exists "$img"; then
  echo "skip webpush container: no image $img"; exit 0
fi
# shellcheck disable=SC2016 # expands inside the container
inner='dnf -q -y install python3-cryptography >/dev/null &&
cp -r /src /w && cd /w/tests/deadman && rc=0 &&
for f; do
python3 -I -m unittest discover -v -s . -p "$f.py" || rc=1
done; exit $rc'
# label=disable: read the clone without relabeling it (no :z).
out=$(timeout 600 "$pm" run --rm \
  --security-opt label=disable -v "$here:/src:ro" "$img" \
  sh -c "$inner" sh "${files[@]}" 2>&1); rc=$?
printf '%s\n' "$out" | grep -E '^(Ran|OK|FAIL|ERROR)|skip'
fail=0
[ "$rc" = 0 ] || { echo "FAIL container rc=$rc"; fail=1; }
if grep -qi 'skip' <<<"$out"; then
  echo "FAIL skipped tests in container"; fail=1
fi
grep -q '^OK$' <<<"$out" || { echo "FAIL no OK line"; fail=1; }
[ $fail = 0 ] && echo "ok webpush tests: 0 skips in podman"
exit $fail
