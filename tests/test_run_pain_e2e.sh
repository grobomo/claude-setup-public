#!/bin/bash
# Tests tools/run-pain-e2e with fake probes (#2137).
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fail=0
# fake test file: prints the env the wrapper set
printf 'import os\nprint("E2E=%%s CONT=%%s" %% (os.environ.get("PAIN_E2E"), os.environ.get("PAIN_E2E_CONTAINER")))\n' >"$t/t.py"
probe() { printf '#!/bin/bash\nexit %s\n' "$2" >"$t/$1"; chmod 755 "$t/$1"; }
probe ok 0; probe bad 1; probe none 77
run() { CHECK_EXEC="$t/$1" E2E_TEST="$t/t.py" "$here/tools/run-pain-e2e"; }
check() { # NAME WANT_TEXT OUT
  if grep -q -- "$2" <<<"$3"; then echo "ok $1"
  else echo "FAIL $1: $3"; fail=1; fi
}
out=$(run ok); check "probe ok: container" "CONT=1" "$out"
out=$(run bad); check "probe blocked: fallback line" "^container exec blocked (#1926): host-direct run" "$out"
check "probe blocked: host-direct" "E2E=1 CONT=None" "$out"
out=$(run none); check "no podman: host-direct" "CONT=None" "$out"
# real probe with a fake podman that cannot exec (the #1926 failure)
# shellcheck disable=SC2016
printf '#!/bin/bash\n[ "$1" = image ] && exit 0\necho "exec container process (missing dynamic library?)" >&2\nexit 127\n' >"$t/podman"; chmod 755 "$t/podman"
printf '#!/bin/bash\nCHECK_PODMAN=%s exec %s/tools/check-container-exec "$@"\n' "$t/podman" "$here" >"$t/real"; chmod 755 "$t/real"
out=$(run real); check "real probe, bad podman" "blocked (#1926)" "$out"
exit $fail
