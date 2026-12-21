#!/bin/bash
# #1848: tools/check-no-long-claude exit codes with a fake ps.
# Usage: bash tests/test_check_no_long_claude.sh
D=$(cd "$(dirname "$0")/.." && pwd)
T=$D/tools/check-no-long-claude
B=$(mktemp -d)
trap 'rm -rf "$B"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
fakeps() { printf '#!/bin/bash\ncat <<X\n%s\nX\n' "$1" > "$B/ps"; chmod +x "$B/ps"; }
is() { if [ "$1" = "$2" ]; then ok "$3"; else no "$3 (got $1)"; fi; }
run() { PATH=$B:$PATH "$T"; }

fakeps "    1  9000 systemd
  100  60 claude
  101  2099 claude
  102  99999 claudette"
out=$(run); rc=$?
is "$rc" 0 "young claude only: exit 0"
is "$out" "" "no output on 0"

fakeps "  100  60 claude
  200  2101 claude
  201  7200 claude --secret-arg"
out=$(run); rc=$?
is "$rc" 1 "old claude: exit 1"
is "$out" "pid=200 age=35m
pid=201 age=120m" "one line per old process"
case $out in *secret*) no "args leaked" ;; *) ok "no args shown" ;; esac

NO_LONG_CLAUDE_MAX_MIN=1 run >/dev/null; is "$?" 1 "limit override"
NO_LONG_CLAUDE_MAX_MIN=x run >/dev/null 2>&1; is "$?" 2 "bad limit: exit 2"
printf '#!/bin/bash\nexit 1\n' > "$B/ps"
run >/dev/null 2>&1; is "$?" 2 "ps fails: exit 2"
exit $fail
