#!/bin/bash
# Test (#2713, part of #1728): every clock job that starts a
# transient unit (systemd-run without --scope) passes PATH
# (--setenv=PATH) and builds no path with a . or .. part (the
# unit gets the manager's env; systemd refuses such a working
# dir). Arg: a modules/clock dir (default: the real one).
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
D=${1:-$R/modules/clock}
fail=0; n=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
check() { # $1: job dir; prints FAIL lines, returns 1 on one
  local f bad=0
  for f in "$1"/*.d/*; do
    case $f in *.json|*.md) continue;; esac
    [ -f "$f" ] || continue
    grep -q 'systemd-run' "$f" || continue
    grep -q -- '--scope' "$f" && continue
    n=$((n + 1))
    grep -Eq -- '--setenv=PATH([[:space:]]|$)' "$f" \
      || { echo "FAIL: ${f#"$1"/} lacks --setenv=PATH"; bad=1; }
    # a var or option built from a path with a dot part,
    # not normalized by $(cd ... && pwd)
    if grep -E '(^[[:space:]]*[A-Za-z_]+=|--working-directory=)' "$f" \
        | grep -E '/\.\.?(/|"|$|[[:space:]])' | grep -vq '\$(cd '; then
      echo "FAIL: ${f#"$1"/} builds a path with a dot part"; bad=1
    fi
  done
  return $bad
}
check "$D" && ok "$n jobs pass PATH, no dot paths" || no "jobs above"
[ "$n" -gt 0 ] && ok "found transient-unit jobs" || no "no jobs found in $D"
# self-test: fake job dirs with each bug must fail
if [ $# = 0 ]; then
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  mk() { mkdir -p "$T/$1/x.d"; printf '%s\n' "$2" > "$T/$1/x.d/job"; }
  mk nopath 'r=$(cd "$here/../.." && pwd)
systemd-run --unit=a /bin/true'
  mk dotdir 'r=$here/../..
systemd-run --setenv=PATH --working-directory="$r/x" /bin/true'
  mk good 'r=$(cd "$here/../.." && pwd)
systemd-run --setenv=PATH --working-directory="$r/x" /bin/true'
  mk scope 'systemd-run --unit=a --scope /bin/true'
  for c in nopath dotdir; do
    (check "$T/$c" >/dev/null) && no "fake $c passed" || ok "fake $c caught"
  done
  (check "$T/good" >/dev/null) && ok "fake good passes" || no "fake good failed"
  (check "$T/scope" >/dev/null) && ok "--scope job skipped" || no "--scope job checked"
fi
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
