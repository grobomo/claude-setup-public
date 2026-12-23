#!/bin/sh
# #2174: the audit fails on an unmarked unit, on a needs
# unit without the PATH line, and passes ok with a reason.
set -eu
D=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
W='Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin'
mk() { mkdir -p "$T/modules/x"; printf '%s\n[Service]\n%s\n' "$1" "$2" > "$T/modules/x/u.service"; }
run() { REPO_ROOT=$T sh "$D/test_unit_path_audit.sh" >/dev/null 2>&1; }
fail=0
chk() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mk '' 'ExecStart=/bin/true'; run && r=0 || r=1; chk "unmarked fails" 1 $r
mk '# path-audit: needs' 'ExecStart=/bin/true'; run && r=0 || r=1; chk "needs without PATH fails" 1 $r
mk '# path-audit: needs' "$W"; run && r=0 || r=1; chk "needs with PATH passes" 0 $r
mk '# path-audit: ok runs /bin/true only' 'ExecStart=/bin/true'; run && r=0 || r=1; chk "ok with reason passes" 0 $r
mk '# path-audit: ok' 'ExecStart=/bin/true'; run && r=0 || r=1; chk "ok without reason fails" 1 $r
exit $fail
