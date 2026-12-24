#!/bin/bash
# keep-output: output with no final newline still ends in "exit: N" (#2680)
cd "$(dirname "$0")/.." || exit 1
STATE_DIR=$(mktemp -d); export STATE_DIR; trap 'rm -rf "$STATE_DIR"' EXIT
fail=0
chk() { [ "$2" = "$3" ] || { echo "FAIL $1: got '$2' want '$3'"; fail=1; }; }
P=$(tools/keep-output printf x 2>/dev/null); rc=$?
chk rc0 "$rc" 0
chk last "$(tail -1 "$P")" "exit: 0"
chk body "$(sed -n 2p "$P")" "x"
chk path "$(case $P in "$STATE_DIR"/kept-output/*.txt) echo ok;; esac)" ok
P=$(tools/keep-output bash -c 'printf y; exit 3' 2>/dev/null); rc=$?
chk rc3 "$rc" 3
chk last3 "$(tail -1 "$P")" "exit: 3"
P=$(tools/keep-output echo z 2>/dev/null)
chk nl "$(wc -l <"$P")" 3
[ $fail = 0 ] && echo "PASS" || exit 1
