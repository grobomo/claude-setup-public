#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2016,SC1091  # rc is read inside eval strings
# Tests #4271: tools/board add refuses an assign-of-1199 label on a card that
# shows no VPS-setup word, and labels a VPS card. gh is a stub.
# Usage: bash tests/test_pin_refuses_off_topic.sh   (BOARD=path for mutations)
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BOARD=${BOARD:-$ROOT/tools/board}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export GH=$T/gh BOARD_CONFIG=$T/board.env STATE_DIR=$T/sd BOARD_SNAPSHOT=$T/snap BOARD_SEEN=$T/seen.json DUTY_LEDGER_OFF=1
mkdir -p "$T/sd"
printf 'REPO=O/R\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n' >"$T/board.env"
cat >"$T/gh" <<'STUB'
#!/bin/sh
echo "$*" >>"$STATE_DIR/calls"
case "$*" in
 "issue create"*) echo https://x/O/R/issues/9;;
 "project item-add"*) echo '{"id":"I9"}';;
 "project field-list"*) echo '{"fields":[]}';;
 *"Status"*) echo '{"data":{"viewer":{"projectV2":{"id":"P","field":{"id":"F","options":[{"id":"o1","name":"Queued"}]}}}}}';;
 *) echo '[]';;
esac
STUB
chmod +x "$T/gh"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
OUT=$("$BOARD" add Queued "Planner feed: order the cards" "feed text" --label assign-of-1199 2>&1); rc=$?
chk "off-topic card refused, non-zero, clear message" '[ $rc -ne 0 ] && echo "$OUT" | grep -q "assign-of-1199 refused.*topic words"'
chk "off-topic card: no issue created" '! grep -q "^issue create" "$T/sd/calls" 2>/dev/null'
OUT=$("$BOARD" add Queued "Harden sshd on the VPS" --label assign-of-1199 2>&1); rc=$?
chk "VPS card accepted" '[ $rc -eq 0 ]'
chk "VPS card carries the label" 'grep "^issue create" "$T/sd/calls" | grep -q "assign-of-1199"'
# #5116: the customer-deploy track of #1199 is on topic (shapes of the 3 real refusals)
for t in "EC-box-no-backslash: the assisted console run types a backslash" \
         "SI-invite-endpoint: the setup issue page for a customer invite" \
         "AC-line-record: audit line for the console export check page"; do
  rm -f "$T/sd/calls"
  OUT=$("$BOARD" add Queued "$t" "Track 2, provider page" --label assign-of-1199 2>&1); rc=$?
  chk "customer-deploy card accepted: ${t%%:*}" '[ $rc -eq 0 ] && grep "^issue create" "$T/sd/calls" | grep -q assign-of-1199'
done
rm -f "$T/sd/calls"
OUT=$("$BOARD" add Queued "Tidy" "edit wiki/legal/terms-and-risks.md" --label assign-of-1199 2>&1); rc=$?
chk "a body naming a listed plan file is on topic" '[ $rc -eq 0 ]'
rm -f "$T/sd/calls"
OUT=$("$BOARD" add Queued "Planner feed: order the cards" 2>&1); rc=$?
chk "card without the label is untouched" '[ $rc -eq 0 ] && grep -q "^issue create" "$T/sd/calls"'
echo "$P passed, $F failed"; [ "$F" -eq 0 ]
