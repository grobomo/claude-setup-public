#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for tools/check-decision-amends (#4703).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
C=${CHECK:-$D/tools/check-decision-amends}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
t() {
  if eval "$2" >/dev/null; then echo "ok   $1"
  else echo "FAIL $1"; fail=1; fi
}
mk() { printf '%s\n' "# $2" "<!-- Index: $2 || $3 -->" \
  "" "$4" >"$T/d/$2-x.md"; }
mkdir -p "$T/d"
mk d 0001 'accepted, amended by 0002, 0003' ''
mk d 0002 accepted 'Amends: 0001'
mk d 0003 accepted 'Amends: 0001'
mk d 0004 accepted ''
t "back-links present pass" '"$C" "$T/d"'
mk d 0005 accepted 'Amends: 0004'
t "missing back-link fails" '! "$C" "$T/d"'
t "names the fix" \
  '"$C" "$T/d" | grep -q "amended by 0005.*0004-x.md"'
rm "$T/d/0005-x.md"
mk d 0006 accepted 'Amends: 0999'
t "unknown target fails" '! "$C" "$T/d"'
rm "$T/d/0006-x.md"
t "real wiki passes" '"$C"'
exit $fail
