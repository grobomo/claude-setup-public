#!/bin/bash
# tools/follow-up: add/list/due, posted flag (#3522)
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T FOLLOWUP_DIR=$T/fu
cat >"$T/keep" <<'S'
#!/bin/bash
f=$(mktemp "$STATE_DIR/kept-XXXX.txt"); "$@" >"$f" 2>&1; rc=$?; echo "exit: $rc" >>"$f"; echo "$f"; exit $rc
S
cat >"$T/post" <<'S'
#!/bin/bash
echo "$1 $2" >>"$STATE_DIR/posts"
S
cat >"$T/item" <<'S'
#!/bin/bash
echo "$1" >>"$STATE_DIR/items"
S
chmod +x "$T"/keep "$T"/post "$T"/item
export FOLLOWUP_KEEP_CMD=$T/keep FOLLOWUP_POST_CMD=$T/post FOLLOWUP_ITEM_CMD=$T/item
fail=0
chk() { [ "$2" = "$3" ] || { echo "FAIL $1: got '$2' want '$3'"; fail=1; }; }
FU=tools/follow-up
$FU add --card 20 --claim "fix works" --check "true" --due 2020-01-01T00:00:00Z >/dev/null
chk one-rec "$(ls "$T"/fu/fu-* | wc -l)" 1
chk list "$($FU list | grep -c 'card=20 .*posted=0')" 1
$FU add --card 21 --claim "later" --check "true" --due 2099-01-01T00:00:00Z >/dev/null
$FU due; $FU due
chk met-once "$(grep -c '^20 \[follow-up\] met: fix works' "$T/posts")" 1
chk cites-kept "$(grep -c "kept-.*\.txt" "$T/posts")" 1
chk total-posts "$(wc -l <"$T/posts")" 1
chk no-item "$([ -f "$T/items" ] && echo y || echo n)" n
chk future-unposted "$($FU list | grep -c 'card=21 .*posted=0')" 1
rm -f "$T"/fu/*; : >"$T/posts"
$FU add --card 22 --claim "bad fix" --check "exit 1" --due 2020-01-01T00:00:00Z >/dev/null
$FU due; $FU due
chk missed-once "$(grep -c '^22 \[follow-up\] missed: bad fix' "$T/posts")" 1
chk item-once "$(wc -l <"$T/items")" 1
$FU add --card x --claim a --check true --due 2020-01-01T00:00:00Z 2>/dev/null; chk bad-card "$?" 2
$FU add --card 1 --claim a --check true --due nonsense 2>/dev/null; chk bad-due "$?" 2
# default post: secretary say, never gh (#3532)
mkdir -p "$T/bin"; printf '#!/bin/bash\necho "$@" >>"%s/gh.log"\n' "$T" >"$T/bin/gh"; chmod +x "$T/bin/gh"
printf '#!/bin/bash\necho "$@" >>"%s/sec.log"\n' "$T" >"$T/sec"; chmod +x "$T/sec"
rm -f "$T"/fu/*
$FU add --card 20 --claim "sec" --check true --due 2020-01-01T00:00:00Z >/dev/null
(unset FOLLOWUP_POST_CMD; PATH=$T/bin:$PATH FOLLOWUP_SECRETARY=$T/sec $FU due)
chk sec-called "$(grep -c "^say --as L4 service #20 \[follow-up\] met: sec" "$T/sec.log")" 1
chk no-gh "$([ -f "$T/gh.log" ] && echo y || echo n)" n
[ $fail = 0 ] && echo PASS || exit 1
