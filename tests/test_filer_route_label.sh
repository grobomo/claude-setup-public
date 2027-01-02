#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4892: every filer gives a new card p0-of-N during a P0: the
# delegate filer (part of P0, part of a p0-of-P0 card) and p0_step.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board DELEGATE_FIND_ANY=$T/find DELEGATE_CARDS_CMD=$T/cards
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
printf '#!/bin/sh\necho "$*" >> "$STATE_DIR/calls"\necho "Queued: #42 $3"\n' > "$T/board"
printf '#!/bin/sh\nexit 0\n' > "$T/find"
printf '#!/bin/sh\ncat "$STATE_DIR/cards.json"\n' > "$T/cards"
chmod +x "$T/board" "$T/find" "$T/cards"
echo '[{"number":900,"labels":["p0-of-700"],"title":"x"},{"number":901,"labels":[],"title":"y"}]' > "$T/cards.json"
echo '{"card": 700}' > "$T/P0"
F=$R/tools/file-delegate-cards
row() { printf '{"key":"%s","t":1000,"text":"%s"}\n' "$1" "$2" >> "$T/delegate.jsonl"; }
row dl-0000000a "Plan: (part of #700) build A. Steps: 1. a"
row dl-0000000b "Plan: (part of #900) build B. Steps: 1. b"
row dl-0000000c "Plan: (part of #901) build C. Steps: 1. c"
row dl-0000000d "Plan: build D alone. Steps: 1. d"
"$F" --now 2000 >/dev/null
c() { grep -- "--key $1" "$T/calls"; }
c dl-0000000a | grep -q -- "--label p0-of-700" && ok "part of P0 -> p0-of-700" || no "a: $(c dl-0000000a)"
c dl-0000000b | grep -q -- "--label p0-of-700" && ok "part of a p0 card -> p0-of-700" || no "b: $(c dl-0000000b)"
c dl-0000000c | grep -q -- "--label" && no "c labeled: $(c dl-0000000c)" || ok "part of non-P0 card: no label"
c dl-0000000d | grep -q -- "--label" && no "d labeled" || ok "no part-of: no label"
# no P0 file: nothing is labeled
rm "$T/P0"; : > "$T/calls"; : > "$T/delegate.jsonl"
row dl-0000000e "Plan: (part of #700) build E. Steps: 1. e"
"$F" --now 2000 >/dev/null
grep -q -- "--label" "$T/calls" && no "label without P0" || ok "no P0: no label"
# #4960: a user key gets P1 and the open P0's label; a plain row none
echo '{"card": 700}' > "$T/P0"; : > "$T/calls"; : > "$T/delegate.jsonl"
printf '{"key":"dl-0000000f","t":1000,"text":"Plan: user job F. Steps: 1. f","priority":"user"}\n' >> "$T/delegate.jsonl"
row dl-00000010 "Plan: plain job G. Steps: 1. g"
"$F" --now 2000 >/dev/null
u=$(grep -- "--key dl-0000000f" "$T/calls"); p=$(grep -- "--key dl-00000010" "$T/calls")
case "$u" in *"--label P1"*"--label p0-of-700"*) ok "user row: P1 + p0-of-700";; *) no "user: $u";; esac
case "$p" in *--label*) no "plain labeled: $p";; *) ok "plain row: no label";; esac
rm "$T/P0"; : > "$T/calls"; : > "$T/delegate.jsonl"
printf '{"key":"dl-00000011","t":1000,"text":"Plan: user job H. Steps: 1. h","priority":"user"}\n' >> "$T/delegate.jsonl"
"$F" --now 2000 >/dev/null
u=$(grep -- "--key dl-00000011" "$T/calls")
case "$u" in *"--label P1"*) case "$u" in *p0-of*) no "p0 label w/o P0: $u";; *) ok "no P0: P1 only";; esac;; *) no "no-P0 user: $u";; esac
# p0_step filer label
echo '{"card": 700}' > "$T/P0"
l=$(cd "$T" && python3 -I -c "
import sys; sys.path.insert(0,'$R/modules/runner'); import p0_step; print(p0_step.p0_label())")
[ "$l" = p0-of-700 ] && ok "p0_step label" || no "p0_step: $l"
rm "$T/P0"
l=$(python3 -I -c "
import sys; sys.path.insert(0,'$R/modules/runner'); import p0_step; print(p0_step.p0_label())")
[ "$l" = worker-ok ] && ok "p0_step default" || no "p0_step default: $l"
exit $fail
