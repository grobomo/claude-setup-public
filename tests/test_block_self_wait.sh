#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4705: `board block N` refuses a wait on the card's own open PR or on #N.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<XEOF
#!/bin/sh
echo "\$*" >>"$T/gh.log"
if [ "\$1 \$2" = "pr list" ]; then
  echo '[{"number":3905,"title":"#4337 fix a"},{"number":3832,"title":"#4271 fix b"}]'
fi
XEOF
printf '#!/bin/sh\ncat "$4" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
chmod +x "$T/bin/"*
export GH=$T/bin/gh SECRETARY=$T/bin/secretary BOARD_SNAPSHOT=$T/snap
printf "REPO=o/board\nPUBLIC_REPO=o/code\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env
BOARD=${BOARD:-$D/tools/board}
go() { rm -f "$T/gh.log" "$T/say.log"; OUT=$("$BOARD" block "$@" 2>&1); RC=$?; }
labels() { grep -c -- "--add-label blocked" "$T/gh.log" 2>/dev/null || true; }
lab0() { [ -z "$(labels)" ] || [ "$(labels)" = 0 ]; }

go 4337 "Waits on PR 3905"
t "A1 own PR ref refused, nothing posted, no label" '[ $RC = 2 ] && [ ! -e "$T/say.log" ] && lab0 && [[ $OUT == *"already waits on its review"* ]]'
go 4337 "waits on #4337"
t "A2 own #N ref refused" '[ $RC = 2 ] && [ ! -e "$T/say.log" ] && lab0'
go 4337 "Waits on PR 3832"
t "A3 another card's PR accepted" '[ $RC = 0 ] && [ "$(labels)" = 1 ] && grep -q "Blocked: Waits on PR 3832" "$T/say.log"'
go 4337 "waits on #12 and PR 3905"
t "A4 mixed refs with a self ref refused" '[ $RC = 2 ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
