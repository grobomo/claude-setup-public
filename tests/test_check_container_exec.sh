#!/bin/bash
# Tests tools/check-container-exec with a fake podman (#1926).
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fail=0
cat >"$t/podman" <<'P'
#!/bin/bash
[ "$1" = image ] && exit "${FAKE_IMG_RC:-0}"
if [ "${FAKE_MODE:-ok}" = ok ]; then
  for a; do case $a in *:/probe:ro) d=${a%%:*};; esac; done
  sh "$d/probe"; exit
fi
echo 'exec container process (missing dynamic library?) x' >&2
exit 127
P
chmod 755 "$t/podman"
run() { CHECK_PODMAN="$t/podman" "$here/tools/check-container-exec" img; }
check() { # NAME WANT_RC WANT_TEXT RC OUT
  if [ "$4" = "$2" ] && grep -q -- "$3" <<<"$5"; then
    echo "ok $1"
  else echo "FAIL $1: rc=$4 out=$5"; fail=1; fi
}
out=$(FAKE_MODE=ok run); check "healthy podman" 0 "^ok" $? "$out"
out=$(FAKE_MODE=bad run); check "seeded exec fault" 1 "FAIL" $? "$out"
out=$(FAKE_IMG_RC=1 run); check "missing image" 77 "skip" $? "$out"
out=$(CHECK_PODMAN=/nonexistent "$here/tools/check-container-exec")
check "no podman" 77 "skip" $? "$out"
exit $fail
