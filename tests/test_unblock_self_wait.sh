#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4705: unblock-cards lifts a card that waits on its own open PR.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/s"
cat >"$T/bin/gh" <<XEOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
if [ "\$1 \$2" = "issue edit" ]; then exit 0; fi
if [ "\$1 \$2" = "pr list" ]; then cat "$T/s/prlist"; exit 0; fi
if [ "\$1 \$2" = "issue list" ]; then cat "$T/s/list"; exit 0; fi
f="$T/s/\$1-\$3"; [ -f "\$f" ] || exit 1; cat "\$f"
XEOF
printf '#!/bin/sh\ncat "%s/cards.json"\n' "$T" >"$T/bin/cards"
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
printf '#!/bin/sh\n:\n' >"$T/bin/board"
chmod +x "$T/bin/"*
export BOARD_BIN=$T/bin/board UNBLOCK_AFTER_CACHE=$T/after.json STATE_DIR=$T/st
export GH=$T/bin/gh SECRETARY=$T/bin/secretary CARDS_CMD=$T/bin/cards
export REPO=o/board PUBLIC_REPO=o/code BOARD_CONFIG=$T/none
st() { echo "{\"state\":\"$3\"}" >"$T/s/$1-$2"; }
c() { printf '{"body":"%s"}' "$1"; }
reset() { rm -f "$T"/s/* "$T"/*.log; echo '[{"number":9,"state":"OPEN","labels":["blocked"]}]' >"$T/cards.json"
  echo '[{"number":77,"title":"#9 my work","files":[]},{"number":78,"title":"#5 other","files":[]}]' >"$T/s/prlist"; }
cm() { printf '[{"number":9,"comments":[%s]}]' "$(c "$1")" >"$T/s/list"; }
go() { OUT=$("$D/tools/unblock-cards" 2>&1); RC=$?; }
edits() { grep -c "issue edit 9 -R o/board --remove-label blocked" "$T/gh.log" 2>/dev/null || true; }

reset; cm 'Blocked: Waits on PR 77'; go
t "B1 self PR only -> lifted, note, line" '[ "$(edits)" = 1 ] && grep -q "Unblocked: self-wait (PR 77" "$T/say.log" && [[ $OUT == *"self-wait: #9 PR 77"* ]]'
reset; cm 'Blocked: waits on PR 77 and PR 78'; st pr 78 OPEN; go
t "B2 mixed -> stays blocked on the real ref" '[ "$(edits)" = 0 ] && [ ! -e "$T/say.log" ]'
reset; cm 'Blocked: waits on PR 77 and PR 78'; st pr 78 MERGED; go
t "B3 mixed, real ref done -> lifted, note names only it" '[ "$(edits)" = 1 ] && grep -q "Unblocked: PR 78 closed" "$T/say.log"'
reset; cm 'Blocked: waits on PR 78'; st pr 78 OPEN; go
t "B4 real wait on another card PR untouched" '[ "$(edits)" = 0 ] && [ ! -e "$T/say.log" ]'
reset; cm 'Blocked: waits on #9'; go
t "B5 self #N -> lifted" '[ "$(edits)" = 1 ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
